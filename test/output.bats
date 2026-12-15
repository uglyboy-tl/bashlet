#!/usr/bin/env bats

load 'test_helper/common-setup'

setup() {
	_common_setup
	import std/output
}

@test "output.write - 默认输出到 stdout" {
	run output.write "" "hello"
	[ "$status" -eq 0 ]
	[ "$output" = "hello" ]
}

@test "output.write - 指定格式输出到 stdout" {
	run output.write "" "hello" '%s\n'
	[ "$status" -eq 0 ]
	[ "$output" = "hello" ]
}

@test "output.write - 写入变量不打印" {
	local v=""
	output.write v "hello" > "$BATS_TEST_TMPDIR/out"
	[ ! -s "$BATS_TEST_TMPDIR/out" ]
	[ "$v" = "hello" ]
}

@test "output.write - 非法变量名返回非 0" {
	run output.write "bad-name" "hello"
	[ "$status" -ne 0 ]
}
