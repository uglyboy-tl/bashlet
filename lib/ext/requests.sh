#!/usr/bin/env bash
# shellcheck disable=SC2016

import std/string
import std/system
import std/array
import core/log
import ext/json

declare -g _REQUESTS_TIMEOUT=30
declare -g _REQUESTS_USER_AGENT="bashlet-requests/1.0"
declare -g _REQUESTS_BASE_URL=""
declare -gA _REQUESTS_HEADERS=()
declare -gA _REQUESTS_AUTH=()
declare -g _REQUESTS_CURL=""

# 请求前先 requests.init 定位 curl/jq 并重置默认头；缺依赖 exit 1，降级场景先用 requests.available。
requests.curl.available() { system.command.exist curl || return 3; }

# curl 与 jq 均就绪（0=齐）；通过后再 init，避免 init 的 exit 伤到降级逻辑。
requests.available() { requests.curl.available && json.available; }

requests.init() {
	declare -ga _REQUESTS_CURL_EXTRA=("$@")

	# 在这里判 jq：json.run 在 $(...) 里的 fail-fast 只杀子 shell，会被静默吞掉
	json.require
	requests.curl.available || {
		log.error "required command not found: curl"
		exit 1
	}
	_REQUESTS_CURL="$(command -v curl)"

	_REQUESTS_HEADERS=(
		["Accept"]="*/*"
		["Accept-Encoding"]="gzip, deflate"
		["Connection"]="keep-alive"
	)
	# 清掉上一轮认证与 base_url，避免同进程复用时串凭证/域名
	_REQUESTS_AUTH=()
	_REQUESTS_BASE_URL=""

	log.debug "requests module initialized: curl=$_REQUESTS_CURL"
	return 0
}

requests.curl.configure() {
	local array_name="$1"
	local timeout="${2:-}"
	local include_auth="${3:-true}"

	[[ -n $timeout ]] && array.append "$array_name" "--max-time" "$timeout"
	array.append "$array_name" "-A" "$_REQUESTS_USER_AGENT"

	local key
	for key in "${!_REQUESTS_HEADERS[@]}"; do
		array.append "$array_name" "-H" "${key}: ${_REQUESTS_HEADERS[$key]}"
	done

	if [[ $include_auth == "true" && ${#_REQUESTS_AUTH[@]} -gt 0 ]]; then
		local auth_key
		for auth_key in "${!_REQUESTS_AUTH[@]}"; do
			array.append "$array_name" "-H" "${auth_key}: ${_REQUESTS_AUTH[$auth_key]}"
		done
	fi
}

requests.request.build() {
	local -n cmd_ref="$1"
	local -r method="$2"
	local -r url="$3"
	local -r body="$4"
	local -r content_type="${5:-$(requests.content_type.detect "$4")}"

	# -L 跟随 3xx；带 body 的 POST 不传 -X，否则 301/302/303 不会按规范降级为 GET
	cmd_ref=("$_REQUESTS_CURL" "-s" "-L" "--compressed")
	if [[ $method != POST || -z $body ]]; then
		cmd_ref+=("-X" "$method")
	fi
	cmd_ref+=("${_REQUESTS_CURL_EXTRA[@]}")

	requests.curl.configure cmd_ref "$_REQUESTS_TIMEOUT"

	if [[ -n $body ]]; then
		cmd_ref+=("-d" "$body")
		[[ -n $content_type ]] && cmd_ref+=("-H" "Content-Type: $content_type")
	fi

	local full_url="$url"
	[[ -n $_REQUESTS_BASE_URL ]] && full_url="${_REQUESTS_BASE_URL}${url}"
	cmd_ref+=("$full_url")
}

# 解析 curl -D 头文件，-L 多响应块只取最后一个（避免存错 ETag/Last-Modified）
requests._headers_json() {
	json.run -Rs '[splits("\r?\n\r?\n")] | map(select(length > 0)) | last // "" | split("\n") | map(select(length > 0 and test(":"))) | map(split(": ") | {(.[0]): .[1] | rtrimstr("\r")}) | add // {}' "$1"
}

requests.request() {
	local -r method="$1"
	local -r url="$2"
	local -r body="$3"
	local -r content_type="$4"

	local curl_cmd
	requests.request.build curl_cmd "$method" "$url" "$body" "$content_type" || return 1

	local temp_body
	temp_body="$(mktemp 2> /dev/null)" || {
		log.error "failed to create temp file"
		return 1
	}
	local temp_headers
	temp_headers="$(mktemp 2> /dev/null)" || {
		rm -f "$temp_body"
		log.error "failed to create temp file"
		return 1
	}

	# 用 || 抑制 errexit 保住 curl 退出码：传输失败即使 2xx 也不算成功
	local status_code curl_exit=0
	status_code=$("${curl_cmd[@]}" -w "%{http_code}" -D "$temp_headers" -o "$temp_body" 2> /dev/null) || curl_exit=$?

	# 不用 local x="$(...)"：local 恒返回 0 会吞掉失败
	local body_base64 headers_json
	body_base64="$(string.base64.encode "$temp_body")" || {
		rm -f "$temp_body" "$temp_headers"
		return 1
	}
	headers_json="$(requests._headers_json "$temp_headers")" || {
		rm -f "$temp_body" "$temp_headers"
		return 1
	}

	local success="false"
	[[ $status_code =~ ^2[0-9][0-9]$ && $curl_exit -eq 0 ]] && success="true"

	rm -f "$temp_body" "$temp_headers"
	echo "{\"status_code\":$status_code,\"curl_exit\":$curl_exit,\"headers\":$headers_json,\"body\":\"$body_base64\",\"success\":$success}"
}

# 从响应头取完整资源大小，非 HTTP 返回空（调用方跳过校验）
requests._download_expected_size() {
	local headers="$1" total
	total=$(grep -i '^content-range:' "$headers" 2> /dev/null | tail -1 | sed -E 's#.*/([0-9]+).*#\1#')
	if [[ ! $total =~ ^[0-9]+$ ]]; then
		total=$(grep -i '^content-length:' "$headers" 2> /dev/null | tail -1 | sed -E 's#.*: *([0-9]+).*#\1#')
	fi
	[[ $total =~ ^[0-9]+$ ]] && echo "$total"
	return 0
}

# 先写 .part 校验总大小再原子替换 target；不能直接对 target -C -（重试会拼出坏文件）
requests.download() {
	local url="$1" target="$2" show_progress="${3:-true}" allow_resume="${4:-true}"
	local part="${target}.part" headers="${target}.headers"
	local curl_cmd=("$_REQUESTS_CURL" "-L" "--globoff" "--fail" "-D" "$headers" "-o" "$part")

	# 不附加认证头；需要时用 URL 参数或 requests.request()
	requests.curl.configure curl_cmd "" false

	[[ $show_progress == "true" ]] && curl_cmd+=("--progress-bar")
	[[ $allow_resume == "true" ]] && curl_cmd+=("-C" "-")

	rm -f "$headers"
	"${curl_cmd[@]}" "$url" || {
		# 416 也带 Content-Range；.part 超出资源大小时续传永远失败，只能丢弃
		local failed_expected failed_actual
		failed_expected=$(requests._download_expected_size "$headers")
		rm -f "$headers"
		if [[ -n $failed_expected ]]; then
			failed_actual=$(stat -c%s "$part" 2> /dev/null) || failed_actual=0
			if ((failed_actual > failed_expected)); then
				rm -f "$part"
				log.warn "partial download ($failed_actual) exceeds expected resource ($failed_expected), discarded: $target"
			fi
		fi
		return 1
	}

	local expected actual
	expected=$(requests._download_expected_size "$headers")
	rm -f "$headers"
	actual=$(stat -c%s "$part" 2> /dev/null) || return 1

	if [[ -n $expected && $actual != "$expected" ]]; then
		if ((actual > expected)); then
			rm -f "$part"
		fi
		log.error "download size mismatch: actual $actual, expected $expected ($url)"
		return 1
	fi

	mv -f "$part" "$target"
}

requests._urlencode() {
	json.run -nr --arg str "$1" '$str | @uri'
}

requests.content_type.detect() {
	[[ $1 =~ ^\{.*\}$ ]] && echo "application/json" && return 0
	[[ $1 =~ ^\[.*\]$ ]] && echo "application/json" && return 0
	[[ $1 =~ ^[a-zA-Z0-9_-]+=[^\&]+(\&[a-zA-Z0-9_-]+=[^\&]+)*$ ]] && echo "application/x-www-form-urlencoded" && return 0
	echo ""
}

requests.body.build() {
	local -n ref="$1"
	local first=true
	if [[ ${2:-form} == "json" ]]; then
		printf "{"
		for key in "${!ref[@]}"; do
			$first || printf ","
			printf '"%s":"%s"' "$key" "${ref[$key]}"
			first=false
		done
		printf "}\n"
	else
		for key in "${!ref[@]}"; do
			$first || printf "&"
			printf '%s=%s' "$(requests._urlencode "$key")" "$(requests._urlencode "${ref[$key]}")"
			first=false
		done
		printf "\n"
	fi
}

requests.query.build() {
	local query="" first=true
	for param in "$@"; do
		local key="${param%%=*}" value="${param#*=}"
		if $first; then
			query="?$(requests._urlencode "$key")=$(requests._urlencode "$value")"
			first=false
		else
			query="${query}&$(requests._urlencode "$key")=$(requests._urlencode "$value")"
		fi
	done
	echo "$query"
}

requests.get() { requests.request "GET" "$1$(requests.query.build "${@:2}")" "" ""; }

requests.post() { requests.request "POST" "$1" "$2" "${3:-}"; }

requests.put() { requests.request "PUT" "$1" "$2" "${3:-}"; }

requests.delete() { requests.request "DELETE" "$1" "" ""; }

requests.patch() { requests.request "PATCH" "$1" "$2" "${3:-}"; }

requests.head() { requests.request "HEAD" "$1" "" ""; }

requests.options() { requests.request "OPTIONS" "$1" "" ""; }

requests.status_code() { json.run -r '.status_code' <<< "$1"; }

requests.exit_code() { json.run -r '.curl_exit' <<< "$1"; }

requests.headers() { [[ -n ${2:-} ]] && json.run -r --arg name "$2" '.headers[$name] // empty' <<< "$1" || json.run -r '.headers' <<< "$1"; }

requests.text() { json.run -r '.body' <<< "$1" | string.base64.decode; }

requests.json() {
	local -r body_text="$(requests.text "$1")"
	[[ -n ${2:-} ]] && json.get "$body_text" "$2" || echo "$body_text"
}

requests.success() { json.run -r '.success' <<< "$1"; }

requests.raise_for_status() { [[ "$(requests.success "${1:-}")" == "true" ]] || { log.error "HTTP error: status $(requests.status_code "${1:-}") curl_exit $(requests.exit_code "${1:-}")" && return 1; }; }

requests.timeout() { string.natural.check "$1" && _REQUESTS_TIMEOUT="$1" || { log.error "timeout must be a positive integer" && return 1; }; }

requests.headers.append() {
	local key="${1:-}"
	shift

	while [[ -n $key ]]; do
		local value="$1"
		shift
		_REQUESTS_HEADERS["$key"]="$value"
		log.debug "default header set: $key" # 不记值，避免密钥进日志

		key="${1:-}"
		shift || true
	done
}

requests.base_url() { _REQUESTS_BASE_URL="$1"; }

requests.headers.clear() { _REQUESTS_HEADERS=(); }

requests.auth() { _REQUESTS_AUTH["Authorization"]="Basic $(json.run -nr --arg c "$1:$2" '$c | @base64')"; }

requests.auth_bearer() { _REQUESTS_AUTH["Authorization"]="Bearer $1"; }
