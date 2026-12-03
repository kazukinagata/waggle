#!/usr/bin/env bash
# run-executor-ratio.sh — behavior-pinning tests for the executor ratio in
# scripts/analyze-tasks.sh. Executor is ai / human since waggle 6.0.0; the runtime
# names stored before that (cli / claude-code / claude-desktop / cowork) must count
# as ai, and an unrecognised value must surface as "other". Requires bash + jq.
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
SCRIPT="$HERE/../scripts/analyze-tasks.sh"
PASS=0; FAIL=0
ok(){ echo "PASS: $1"; PASS=$((PASS+1)); }
no(){ echo "FAIL: $1 ($2)"; FAIL=$((FAIL+1)); }

page() { # page <id> <status> <executor-or-empty>
  local ex
  if [ -n "$3" ]; then ex="{\"select\":{\"name\":\"$3\"}}"; else ex='{"select":null}'; fi
  printf '{"id":"%s","url":"u","created_time":"2026-11-01T00:00:00.000Z","properties":{"Title":{"title":[{"plain_text":"%s"}]},"Status":{"select":{"name":"%s"}},"Executor":%s,"Assignee":{"people":[]},"Description":{"rich_text":[]},"Acceptance Criteria":{"rich_text":[]},"Execution Plan":{"rich_text":[]}}}' "$1" "$1" "$2" "$ex"
}

tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
printf '{"results":[%s,%s,%s,%s,%s,%s,%s,%s,%s]}' \
  "$(page a1 Ready ai)" "$(page a2 Done cli)" "$(page a3 Ready claude-code)" \
  "$(page a4 Ready claude-desktop)" "$(page a5 Done cowork)" \
  "$(page h1 Ready human)" "$(page h2 Done human)" \
  "$(page u1 Backlog '')" "$(page o1 Ready robot)" >"$tmp/tasks.json"
echo '{"results":[]}' >"$tmp/blocked.json"

out="$(bash "$SCRIPT" all "" "Everyone" "$tmp/tasks.json" "$tmp/blocked.json" 2>&1)" || { no "script runs" "$out"; echo "---- $PASS passed, $FAIL failed ----"; exit 1; }

# expect <name> <jq-path> <value>
expect() {
  local got; got="$(jq -c "$2" <<<"$out" 2>/dev/null)"
  if [ "$got" = "$3" ]; then ok "$1"; else no "$1" "got=$got expected=$3"; fi
}

expect "all: ai counts ai and every legacy runtime name" '.executor_ratio.all.ai' 5
expect "all: human"                                   '.executor_ratio.all.human' 2
expect "all: unset"                                   '.executor_ratio.all.unset' 1
expect "all: unknown value is other, not dropped"     '.executor_ratio.all.other' 1
expect "done: legacy cli and cowork count as ai"      '.executor_ratio.done.ai' 2
expect "non_done: ai"                                 '.executor_ratio.non_done.ai' 3
expect "no per-runtime keys remain"                   '.executor_ratio.all | keys' '["ai","human","other","unset"]'

echo "---- $PASS passed, $FAIL failed ----"
[ "$FAIL" -eq 0 ]
