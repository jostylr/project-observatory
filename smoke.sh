#!/bin/bash
set -eu
cd "$(dirname "$0")"
cli=.build/debug/observe
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
"$cli" "$tmp" add todo Test --id task >/dev/null
"$cli" "$tmp" claim task 1 --actor First > "$tmp/first" 2>/dev/null &
first=$!
"$cli" "$tmp" claim task 1 --actor Second > "$tmp/second" 2>/dev/null &
second=$!
wins=0
if wait "$first"; then wins=$((wins+1)); fi
if wait "$second"; then wins=$((wins+1)); fi
test "$wins" = 1
"$cli" "$tmp" complete task 2 >/dev/null
"$cli" "$tmp" mcp >"$tmp/replies" <<'JSON'
{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18"}}
{"jsonrpc":"2.0","method":"notifications/initialized"}
{"jsonrpc":"2.0","id":2,"method":"tools/list"}
{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"record","arguments":{"args":["log","Handoff","--actor","Test"]}}}
{"jsonrpc":"2.0","id":4,"method":"tools/call","params":{"name":"query","arguments":{"args":["activity"]}}}
{"jsonrpc":"2.0","id":5,"method":"tools/call","params":{"name":"query","arguments":{"args":["add","todo","Wrong"]}}}
JSON
test "$(wc -l < "$tmp/replies")" -eq 5
test "$(grep -c Handoff "$tmp/replies")" -eq 2
grep -q -- '-32602' "$tmp/replies"
test "$("$cli" "$tmp" next)" = '[]'
echo "Concurrent claims, MCP and CLI passed"
