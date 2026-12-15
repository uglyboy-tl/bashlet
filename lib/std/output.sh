#!/usr/bin/env bash

output.write() { # <var> <value> [fmt]
	[[ -n ${1:-} ]] || {
		# shellcheck disable=SC2059
		printf "${3:-%s}" "$2"
		return 0
	}
	printf -v "$1" '%s' "$2"
}
