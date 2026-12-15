#!/usr/bin/env bash

markdown.header() {
	local lvl="${1:-1}"
	shift
	local h
	printf -v h "%*s" "$lvl" ""
	printf "%s %s\n" "${h// /#}" "$*"
}


markdown.list() { for arg in "$@"; do printf -- "- %s\n" "$arg"; done; }

markdown.numbered() {
	local n=1
	for arg in "$@"; do
		printf "%d. %s\n" "$n" "$arg"
		((n += 1))
	done
}

markdown.todo() { printf -- "- [ ] %s\n" "${1}"; }

markdown.table.header() {
	local count=0 header v i
	for header in "$@"; do
		v="${header//|/\\|}"
		printf "| %s" "$v"
		((count += 1))
	done
	printf "|\n"
	for ((i = 0; i < count; i++)); do
		printf "|---"
	done
	printf "|\n"
}

markdown.table.row() {
	local value v
	for value in "$@"; do
		v="${value:--}"
		printf "| %s " "${v//|/\\|}"
	done
	printf "|\n"
}

markdown.code() {
	(($# == 2)) && printf "\`\`\`%s\n%s\n\`\`\`\n" "$1" "$2" || printf "\`\`\`\n%s\n\`\`\`\n" "$1"
}

markdown.line() { printf -- "---\n"; }

markdown.link() { printf "[%s](%s)\n" "${1}" "${2}"; }

markdown.quote() { printf "> %s\n" "${1}"; }

markdown.front_matter() {
	local now
	printf -v now '%(%Y-%m-%d %H:%M:%S)T' -1
	printf -- "---\ntitle: %s\ndate: %s\nauthor: %s\n---\n" "$1" "$now" "${SCRIPT_NAME:-bot}"
}
