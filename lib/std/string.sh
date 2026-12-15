#!/usr/bin/env bash

import std/output

# Base64 编码解码
string.base64.encode() { base64 -w 0 "$1" 2> /dev/null || base64 "$1" 2> /dev/null; }

string.base64.decode() { base64 -d 2> /dev/null || base64 -D 2> /dev/null; }

# 字符串转义
string.escape.regex() {
	local _s="${1:-}" _o="" _c _i
	for ((_i = 0; _i < ${#_s}; _i++)); do
		_c="${_s:_i:1}"
		case "$_c" in
			']' | '.' | '[' | \\ | '^' | '$' | '*' | '+' | '?' | '{' | '}' | '(' | ')' | '|' | '/') _o+="\\$_c" ;;
			*) _o+="$_c" ;;
		esac
	done
	output.write "${2:-}" "$_o"
}

string.escape.sed() {
	local _s="${1:-}" _o="" _c _i
	for ((_i = 0; _i < ${#_s}; _i++)); do
		_c="${_s:_i:1}"
		case "$_c" in
			\\ | '&' | '|') _o+="\\$_c" ;;
			*) _o+="$_c" ;;
		esac
	done
	output.write "${2:-}" "$_o"
}

string.trim() {
	local _s="${1#"${1%%[![:space:]]*}"}"
	output.write "${2:-}" "${_s%"${_s##*[![:space:]]}"}"
}

string.int.check() { [[ $1 =~ ^-?[0-9]+$ ]]; }

string.natural.check() { [[ $1 =~ ^[1-9][0-9]*$ ]]; }

string.float.check() { [[ $1 =~ ^-?[0-9]+\.[0-9]+$ ]]; }
