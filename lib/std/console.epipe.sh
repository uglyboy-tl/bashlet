#!/usr/bin/env bash

import std/path

# 非交互输出安全：忽略 SIGPIPE；stdout 非 tty 时重定向到日志（显式文件重定向/KEEP_STDOUT 除外）。
console.epipe.init() {
	trap '' PIPE
	[[ -t 1 ]] && return 0
	[[ -n ${CONSOLE_EPIPE_KEEP_STDOUT:-} ]] && return 0
	[[ -f /dev/stdout ]] && return 0
	local log="${1:-}"
	[[ -n $log ]] || {
		path.log_dir log
		log="$log/${0##*/}.log"
	}
	[[ $log == */* && ! -d ${log%/*} ]] && mkdir -p "${log%/*}"
	exec >> "$log" 2>&1
}
