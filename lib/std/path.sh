#!/usr/bin/env bash
# path.sh - 提供脚本专用的各类路径

import std/output

: "${XDG_CONFIG_HOME:=$HOME/.config}"
: "${XDG_DATA_HOME:=$HOME/.local/share}"
: "${XDG_STATE_HOME:=$HOME/.local/state}"
: "${XDG_CACHE_HOME:=$HOME/.cache}"
: "${SCRIPT_NAME:=}"

path.script_name() {
	output.write "${1:-}" "${SCRIPT_NAME,,}" '%s\n'
}

path.config_dir() {
	: "${SCRIPT_CONFIG_DIR:=$XDG_CONFIG_HOME/${SCRIPT_NAME,,}}"
	output.write "${1:-}" "$SCRIPT_CONFIG_DIR" '%s\n'
}

path.data_dir() {
	: "${SCRIPT_DATA_DIR:=$XDG_DATA_HOME/${SCRIPT_NAME,,}}"
	output.write "${1:-}" "$SCRIPT_DATA_DIR" '%s\n'
}

path.state_dir() {
	: "${SCRIPT_STATE_DIR:=$XDG_STATE_HOME/${SCRIPT_NAME,,}}"
	output.write "${1:-}" "$SCRIPT_STATE_DIR" '%s\n'
}

path.cache_dir() {
	: "${SCRIPT_CACHE_DIR:=$XDG_CACHE_HOME/${SCRIPT_NAME,,}}"
	output.write "${1:-}" "$SCRIPT_CACHE_DIR" '%s\n'
}

path.log_dir() {
	: "${SCRIPT_STATE_DIR:=$XDG_STATE_HOME/${SCRIPT_NAME,,}}"
	: "${SCRIPT_LOG_DIR:=$SCRIPT_STATE_DIR/logs}"
	output.write "${1:-}" "$SCRIPT_LOG_DIR" '%s\n'
}
