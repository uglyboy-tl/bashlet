#!/usr/bin/env bash

import std/string
import std/fs
import core/log
import core/config

config.persist.update() {
	local _f _s _k _v _sec _sr _pat _repl _h _nx _ky
	(($# % 2 == 1)) && _f="${!#}" && set -- "${@:1:$#-1}" || {
		_config.resolve_path || return 1
		_f="$_CONFIG_PATH_RESOLVED"
	}
	(($# == 2)) && { _v="$2" && [[ $1 == *.* ]] && _s="${1%%.*}" _k="${1#*.}" || _s="" _k="$1" && config.set "$@" || return $?; }
	(($# == 4)) && { _s="$1.$2" _k="$3" _v="$4" && config.array.set "$@" || return $?; }
	[[ ! -f $_f ]] && config.persist.save "$_f" && return 0

	# 值含引号或换行会写坏 TOML，直接失败
	[[ $_v == *'"'* || $_v == *$'\n'* ]] && {
		log.error "config value must not contain quote or newline: $_k"
		return 1
	}

	_sec="${_s:+[$_s]}" _pat="^${_k}[[:space:]]*=" _repl="${_k} = \"${_v}\""
	[[ -n $_sec ]] && {
		string.escape.regex "$_sec" _sr
		fs.find "$_f" "^${_sr}$" "" _h || {
			printf '\n%s\n%s\n' "$_sec" "$_repl" >> "$_f"
			return 0
		}
		fs.find "$_f" '^[[:space:]]*\[' $((_h + 1)) _nx || _nx=0
		fs.find "$_f" "$_pat" $((_h + 1)) _ky && { ((! _nx)) || ((_ky < _nx)); } && {
			fs.replace "$_f" "$_pat" "$_repl" "$_ky"
			return
		}
		fs.insert "$_f" "^${_sr}$" "$_repl"
		return
	}
	fs.find "$_f" '^[[:space:]]*\[' "" _h || _h=0
	fs.find "$_f" "$_pat" "" _ky && { ((! _h)) || ((_ky < _h)); } && {
		fs.replace "$_f" "$_pat" "$_repl" "$_ky"
		return
	}
	((_h)) && {
		local -a _l=()
		mapfile -t _l < "$_f"
		_l=("${_l[@]:0:_h-1}" "$_repl" "${_l[@]:_h-1}")
		printf '%s\n' "${_l[@]}" > "$_f"
		return 0
	}
	printf '\n%s\n' "$_repl" >> "$_f"
}

# 删除整个 [section]（幂等；表头允许尾随空白/行内注释，也认 [[section]]）
config.persist.remove_section() {
	local _s="${1:-}" _f _tmp
	(($# >= 2)) && _f="$2" || {
		_config.resolve_path || return 0
		_f="$_CONFIG_PATH_RESOLVED"
	}
	[[ -n $_s && -f $_f ]] || return 0

	_tmp="$_f.tmp.$$"
	if awk -v s="[$_s]" '
		{ line = $0; sub(/^[ \t]+/, "", line); sub(/[ \t]+$/, "", line) }
		line == s || line == ("[" s "]") { skip = 1; next }
		substr(line, 1, length(s)) == s && substr(line, length(s) + 1, 1) ~ /[ \t#]/ { skip = 1; next }
		skip && line ~ /^\[/ { skip = 0 }
		!skip { print }
	' "$_f" > "$_tmp"; then
		mv "$_tmp" "$_f" && return 0
	fi
	rm -f "$_tmp"
	return 1
}

config.persist.save() {
	local _f="${1:-}" _k _v _s _field _arr _current _last=""
	local -a _top=() _other=() _o=()
	local _has_f_k=0 _has_f_a=0
	[[ -n $_f ]] || {
		_config.resolve_path || return 1
		_f="$_CONFIG_PATH_RESOLVED"
	}

	(($# >= 2)) && [[ -n $2 ]] && local -n _filter_keys="$2" && _has_f_k=1
	(($# >= 3)) && [[ -n $3 ]] && local -n _filter_arrays="$3" && _has_f_a=1

	for _k in "${!_CONFIG_VALUES[@]}"; do
		((_has_f_k)) && _s="${_k%.*}" && ! [[ -v "_CONFIG_ARRAY_REGISTERED[${_s%%.*}]" ]] && [[ " ${_filter_keys[*]} " != *" $_k "* ]] && continue
		[[ $_k =~ \. ]] && _other+=("$_k") || _top+=("$_k")
	done

	# shellcheck disable=SC2207
	IFS=$'\n' _other=($(sort <<< "${_other[*]}")) && unset IFS

	for _k in "${_top[@]}"; do
		[[ -v "_CONFIG_VALUES[$_k]" ]] && _o+=("$_k = \"${_CONFIG_VALUES[$_k]}\"")
	done

	for _k in "${_other[@]}"; do
		_v="${_CONFIG_VALUES[$_k]}"
		_s="${_k%.*}"
		_field="${_k##*.}"
		_arr="${_s%%.*}"

		[[ -v "_CONFIG_ARRAY_REGISTERED[$_arr]" ]] && {
			[[ $_s =~ ^[^.]+\.[^.]+$ ]] || continue
			((_has_f_a)) && {
				[[ -v "_filter_arrays[$_arr]" ]] || continue
				[[ " ${_filter_arrays[$_arr]} " == *" $_field "* ]] || continue
			}
		}

		_current="[$_s]"
		[[ $_current != "$_last" ]] && {
			[[ -n $_last || ${#_o[@]} -gt 0 ]] && _o+=("")
			_o+=("$_current")
			_last="$_current"
		}
		_o+=("$_field = \"$_v\"")
	done

	fs.write "$_f" "${_o[@]}"
}
