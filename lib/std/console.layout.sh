#!/usr/bin/env bash

import std/console

# 终端组合渲染层，构建在 console 原语上（见 docs/adr/0001）。

_CONSOLE_LAYOUT_UNDERLINE="===================="
_CONSOLE_LAYOUT_DEPTH=0

# 自上次 section 以来是否输出过条目；初值 1 让未经 section 的 footer 分隔线仍输出
_CONSOLE_LAYOUT_ITEM_SEEN=1

console.layout.section() {
	local w
	console.display_width "$1" w
	console.stdout "$1:"
	console.stdout "=${_CONSOLE_LAYOUT_UNDERLINE:0:w}"
	_CONSOLE_LAYOUT_ITEM_SEEN=0
}

console.layout.footer() {
	((_CONSOLE_LAYOUT_ITEM_SEEN)) && console.stdout "========="
	console.stdout "${*}"
}

console.layout.item.title() {
	console.indent "$1" "${*:2}"
	_CONSOLE_LAYOUT_DEPTH=$(($1 + 1))
	_CONSOLE_LAYOUT_ITEM_SEEN=1
}

console.layout.item.item() {
	console.indent "${_CONSOLE_LAYOUT_DEPTH}" "${*}"
	_CONSOLE_LAYOUT_ITEM_SEEN=1
}

console.layout.item.mid() {
	console.layout.item.item "├─" "${*}"
}

console.layout.item.end() {
	console.layout.item.item "└─" "${*}"
	echo ""
}

# 调用方自行渲染条目时置位；标志是 shell 变量，需与 footer 同 shell
console.layout.item.raw() { _CONSOLE_LAYOUT_ITEM_SEEN=1; }
