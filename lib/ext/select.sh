#!/usr/bin/env bash

import std/system

# 选择器：fzf / rofi / native 三后端，按 SELECT_UI 或自动探测回退。
# 约定：候选换行分隔（-d 或 stdin）；取消/无候选返回 1 且不输出。

: "${SELECT_UI:=}"

select.ui() {
	case "${SELECT_UI:-tui}" in
		native) echo native ;;
		gui) select.gui.supported && echo gui || { system.command.exist fzf && echo tui || echo native; } ;;
		*) system.command.exist fzf && echo tui || { select.gui.supported && echo gui || echo native; } ;;
	esac
}

select.gui.supported() {
	system.command.exist rofi && system.gui_supported
}

select._row_of() {
	local needle="$1" data="$2" i=0 line
	[[ -n $needle ]] || {
		printf '%s\n' -1
		return 0
	}
	while IFS= read -r line; do
		[[ $line == "$needle" ]] && {
			printf '%s\n' "$i"
			return 0
		}
		i=$((i + 1))
	done <<< "$data"
	printf '%s\n' -1
}

select._read_stdin() { [[ -t 0 ]] || cat; }

select.one() {
	local prompt="选择" data="" selected="" header="" height="40%" image="" preview="right:60%" theme=""
	while (($#)); do
		case "$1" in
			-p | --prompt) prompt="${2:-}"; shift 2 ;;
			-d | --data) data="${2:-}"; shift 2 ;;
			-s | --selected) selected="${2:-}"; shift 2 ;;
			-h | --header) header="${2:-}"; shift 2 ;;
			-H | --height) height="${2:-40%}"; shift 2 ;;
			-i | --image-cmd) image="${2:-}"; shift 2 ;;
			-W | --preview-window) preview="${2:-right:60%}"; shift 2 ;;
			-t | --theme) theme="${2:-}"; shift 2 ;;
			*) shift ;;
		esac
	done
	[[ -n $data ]] || data="$(select._read_stdin)"
	[[ -n $data ]] || return 1
	case "$(select.ui)" in
		gui) select._rofi "$prompt" "$data" "$selected" "$image" "$theme" "" ;;
		tui) select._fzf "$prompt" "$data" "$selected" "$header" "$height" "$image" "$preview" "" ;;
		*) select._native "$prompt" "$data" "$selected" "" ;;
	esac
}

select.many() {
	local prompt="选择" data="" selected="" header="" height="40%"
	while (($#)); do
		case "$1" in
			-p | --prompt) prompt="${2:-}"; shift 2 ;;
			-d | --data) data="${2:-}"; shift 2 ;;
			-s | --selected) selected="${2:-}"; shift 2 ;;
			-h | --header) header="${2:-}"; shift 2 ;;
			-H | --height) height="${2:-40%}"; shift 2 ;;
			*) shift ;;
		esac
	done
	[[ -n $data ]] || data="$(select._read_stdin)"
	[[ -n $data ]] || return 1
	case "$(select.ui)" in
		gui) select._rofi "$prompt" "$data" "$selected" "" "" "multi" ;;
		tui) select._fzf "$prompt" "$data" "$selected" "$header" "$height" "" "" "multi" ;;
		*) select._native "$prompt" "$data" "$selected" "multi" ;;
	esac
}

select._fzf() {
	local prompt="$1" data="$2" selected="${3:-}" header="${4:-}" height="${5:-40%}"
	local image="${6:-}" preview="${7:-right:60%}" multi="${8:-}"
	local -a args=(--prompt "$prompt" --height "$height" --border --bind 'left:abort,right:accept')
	[[ -n $header ]] && args+=(--header "$header")
	[[ -n $image ]] && args+=(--preview "$image" --preview-window "$preview")
	[[ -n $multi ]] && args+=(-m --bind 'space:toggle' --bind 'ctrl-a:select-all')
	local row
	row="$(select._row_of "$selected" "$data")"
	((row >= 0)) && args+=(--bind "load:pos:$((row + 1))")
	local result
	result="$(printf '%s\n' "$data" | fzf "${args[@]}" 2> /dev/null)" || return 1
	[[ -n $result ]] && printf '%s\n' "$result" || return 1
}

select._rofi() {
	local prompt="$1" data="$2" selected="${3:-}" image="${4:-}" theme="${5:-}" multi="${6:-}"
	# Left/Right 让位给"取消/接受"（rofi 默认把它们绑给移动光标）
	local -a args=(-dmenu -p "$prompt"
		-kb-move-char-back Control+b -kb-move-char-forward Control+f
		-kb-accept-entry 'Control+j,Control+m,Return,KP_Enter,Right'
		-kb-cancel 'Escape,Control+g,Control+bracketleft,Left')
	[[ -n $theme ]] && args+=(-theme "$theme")
	[[ -n $multi ]] && args+=(-multi-select)
	local row
	row="$(select._row_of "$selected" "$data")"
	((row >= 0)) && args+=(-selected-row "$row")

	local result
	if [[ -n $image ]]; then
		# 每行附加 \0icon\x1f<路径>；{} 换成 $1，候选行作位置参数避免 eval 注入
		local icon_cmd="${image//\{\}/__SELECT_ARG__}"
		icon_cmd="${icon_cmd//__SELECT_ARG__/\$1}"
		result="$({
			local line icon
			while IFS= read -r line; do
				icon="$(bash -c "$icon_cmd" _ "$line" 2> /dev/null || true)"
				if [[ -n $icon && -f $icon ]]; then
					printf '%s\0icon\x1f%s\n' "$line" "$icon"
				else
					printf '%s\n' "$line"
				fi
			done <<< "$data"
		} | rofi "${args[@]}")" || return 1
	else
		result="$(printf '%s\n' "$data" | rofi "${args[@]}")" || return 1
	fi
	[[ -n $result ]] && printf '%s\n' "$result" || return 1
}

select._native() {
	local prompt="$1" data="$2" selected="${3:-}" multi="${4:-}"
	local -a opts=()
	mapfile -t opts <<< "$data"
	local i=0 opt
	printf '%s\n' "$prompt" >&2
	for opt in "${opts[@]}"; do
		printf '  [%d] %s\n' "$i" "$opt" >&2
		i=$((i + 1))
	done
	local answer
	if [[ -n $multi ]]; then
		printf 'Enter numbers (space-separated, 0-%d): ' "$((i - 1))" >&2
		read -r answer || return 1
		local -a picked=()
		local n
		for n in $answer; do
			[[ $n =~ ^-?[0-9]+$ ]] && ((n >= 0 && n < i)) && picked+=("${opts[$n]}")
		done
		((${#picked[@]})) || return 1
		printf '%s\n' "${picked[@]}"
	else
		printf 'Enter number (0-%d): ' "$((i - 1))" >&2
		read -r answer || return 1
		[[ $answer =~ ^-?[0-9]+$ ]] && ((answer >= 0 && answer < i)) && printf '%s\n' "${opts[$answer]}" || return 1
	fi
}

# deprecated：select.single/multi，新代码用 select.one/many
select.single() {
	local prompt="$1"
	shift
	(($#)) || return 1
	select.one -p "$prompt" -d "$(printf '%s\n' "$@")"
}

select.multi() {
	local prompt="$1" out
	shift
	(($#)) || return 1
	out="$(select.many -p "$prompt" -d "$(printf '%s\n' "$@")")" || return 1
	printf '%s\n' "${out//$'\n'/ }"
}
