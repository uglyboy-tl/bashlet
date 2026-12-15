#!/usr/bin/env bash

import std/output

console.stdout() { printf "%s\n" "$*"; }

console.stderr() { printf "%s\n" "$*" >&2; }

console.repeat() {
	local char="$1" repeat=${2:-0}
	((repeat <= 0)) && return
	if [[ ${#char} -eq 1 ]]; then
		local _pad
		printf -v _pad '%*s' "$repeat" ''
		printf '%s' "${_pad// /$char}"
	else
		local result="" i
		for ((i = 0; i < repeat; i++)); do
			result+="$char"
		done
		printf "%s" "$result"
	fi
}

_console.ansi_width() {
	local width=0 i=0 len=${#1} flag=0 char
	while ((i < len)); do
		char="${1:$((i++)):1}"
		((flag)) && {
			[[ $char =~ [a-zA-Z] ]] && flag=0
			continue
		}
		[[ $char == $'\x1b' ]] && flag=1 && continue
		((width += 1))
	done
	_CONSOLE_WIDTH=$width
}

_console.mixed_width() {
	local LC_ALL=C
	local width=0 flag=0 i=0 num s="$1" len=${#1}
	while ((i < len)); do
		printf -v num '%d' "'${s:i++:1}"
		((flag)) && {
			(((num >= 0x41 && num <= 0x5A) || (num >= 0x61 && num <= 0x7A))) && flag=0
			continue
		}
		((num == 0x1b)) && {
			flag=1
			continue
		}
		((num <= 0x7F)) && {
			((width += 1))
			continue
		}
		((num >= 0xC2 && num <= 0xDF)) && {
			((width += 1))
			i=$((i + 1))
			continue
		}
		((num >= 0xE0 && num <= 0xEF)) && {
			((width += 2))
			i=$((i + 2))
			continue
		}
		((num >= 0xF0 && num <= 0xF7)) && {
			((width += 2))
			i=$((i + 3))
		}
	done
	_CONSOLE_WIDTH=$width
}

_console.display_width() {
	local s="${1:-}"
	[[ $s ]] || {
		_CONSOLE_WIDTH=0
		return 0
	}
	[[ $s == *[![:ascii:]]* ]] && {
		_console.mixed_width "$s"
		return 0
	}
	[[ $s == *$'\x1b'* ]] && _console.ansi_width "$s" || _CONSOLE_WIDTH=${#s}
}

console.display_width() {
	_console.display_width "${1:-}"
	output.write "${2:-}" "$_CONSOLE_WIDTH" '%s\n'
}

console.align() {
	_console.display_width "$2"
	local padding=$(($1 - _CONSOLE_WIDTH))
	((padding > 0)) && printf "%s%${padding}s%s\n" "$2" "" "${*:3}" || printf "%s%s\n" "$2" "${*:3}"
}

console.indent() { console.align $(($1 * 2)) "" "${*:2}"; }
