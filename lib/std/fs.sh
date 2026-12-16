#!/usr/bin/env bash

import std/string
import std/output

fs.file.exists() { [[ -f $1 ]]; }

fs.dir.exists() { [[ -d $1 ]]; }

fs.write() {
	local _f="$1" _d
	[[ $_f == */* ]] && {
		_d="${_f%/*}"
		[[ -n $_d ]] || _d="/"
		[[ -d $_d ]] || mkdir -p "$_d"
	}
	shift
	(($#)) && {
		printf "%s\n" "$@" > "$_f"
		return
	}
	: > "$_f"
}

fs.find() {
	local _f="$1" _p="$2" _s="${3:-1}" _l _i=0 _r=""
	[[ -f $_f ]] || return 1
	[[ $_s =~ ^[0-9]+$ ]] && ((_s > 1)) || _s=1
	while IFS= read -r _l || [[ -n $_l ]]; do
		((++_i < _s)) && continue
		[[ $_l =~ $_p ]] || continue
		_r=$_i
		break
	done < "$_f"
	[[ $_r ]] || return 1
	output.write "${4:-}" "$_r" '%s\n'
}

fs.replace() {
	local _r
	string.escape.sed "$3" _r || return 1
	[[ -n ${4:-} ]] || {
		sed -i "/$2/{s|.*|$_r|}" "$1"
		return
	}
	sed -i "${4},\$ { /$2/{s|.*|$_r|; :a; n; ba } }" "$1"
}

fs.insert() { sed -i "/$2/a\\$3" "$1" 2> /dev/null; }

# shellcheck disable=SC2012
fs.cleanup() { ls -t "${1}"* 2> /dev/null | tail -n +$((${2:-3} + 1)) | xargs -r rm -f; } # 保留最新的 n 个文件 (默认 3 个)

fs.mktemp() { mktemp "$@" 2> /dev/null || {
	echo "fs.mktemp: failed to create temp file" >&2
	return 1
}; }

fs.file.extract() {
	local path=$(realpath "$1") base=$(basename "$1")

	# 在子 shell 内切换目录，避免改变调用方的 cwd
	(
		builtin cd "$2" > /dev/null || return 1

		case "${base,,}" in
			*.zip | *.war | *.jar | *.ear | *.sublime-package | *.ipa | *.ipsw | *.xpi | *.apk | *.aar | *.whl | *.vsix | *.crx | *.pk3 | *.pk4) unzip -q "$path" ;;
			*.tar.gz | *.tgz) tar -zxf "$path" ;;
			*.tar.bz2 | *.tbz | *.tbz2 | *.tar.bz) tar -jxf "$path" ;;
			*.tar.xz | *.txz) tar -xJf "$path" ;;
			*.tar) tar -xf "$path" ;;
			*.gz) gzip -dc "$path" > "${base%.gz}" ;;
			*.bz2) bzip2 -dc "$path" > "${base%.bz2}" ;;
			*.xz) xz -dc "$path" > "${base%.xz}" ;;
			*)
				chmod +x "$path"
				cp "$path" "${base%%.*}"
				;;
		esac
	)
}
