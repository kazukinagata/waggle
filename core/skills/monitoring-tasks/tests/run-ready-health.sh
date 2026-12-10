#!/usr/bin/env bash
# run-ready-health.sh — behavior-pinning tests for ready_health in
# scripts/analyze-tasks.sh: which Quality Verdict lines count as a current-format
# PASS on a Ready task. v2 and v3 (with exactly one well-formed rp=) count; the
# four buckets partition ready_total. Requires bash + jq.
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
SCRIPT="$HERE/../scripts/analyze-tasks.sh"
PASS=0; FAIL=0
ok(){ echo "PASS: $1"; PASS=$((PASS+1)); }
no(){ echo "FAIL: $1 ($2)"; FAIL=$((FAIL+1)); }

page() { # page <id> <status> <verdict-line>
  jq -nc --arg id "$1" --arg st "$2" --arg v "$3" '{id:$id,url:"u",created_time:"2026-11-01T00:00:00.000Z",properties:{
    Title:{title:[{plain_text:$id}]}, Status:{select:{name:$st}}, Executor:{select:{name:"ai"}},
    Assignee:{people:[]}, Description:{rich_text:[]}, "Acceptance Criteria":{rich_text:[]}, "Execution Plan":{rich_text:[]},
    "Quality Verdict":{rich_text:(if $v == "" then [] else [{plain_text:$v}] end)}}}'
}

tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
{
  page v2 Ready  "PASS hash=abc12345 @2026-06-10T10:42:00Z v2"
  page v3 Ready  "PASS hash=abc12345 @2026-12-10T10:42:00Z v3 rp=sh-3f9a2c1e"
  page v3s Ready "PASS hash=abc12345 @2026-12-10T10:42:00Z v3 rp=skip"
  page v1 Ready  "PASS hash=abc12345 @2026-06-10T10:42:00Z v1"
  page v3n Ready "PASS hash=abc12345 @2026-12-10T10:42:00Z v3"
  page v3d Ready "PASS hash=abc12345 @2026-12-10T10:42:00Z v3 rp=a rp=b"
  page v3u Ready "PASS hash=abc12345 @2026-12-10T10:42:00Z v3 rp=UP"
  page v4 Ready  "PASS hash=abc12345 @2026-12-10T10:42:00Z v4 rp=a"
  page nr Ready  "NEEDS_REFINEMENT hash=abc12345 @2026-12-10T10:42:00Z v3 rp=a"
  page nl Ready  "PASS hash=abc12345 @2026-12-10T10:42:00Z v3
rp=sh-1"
  page v03 Ready "PASS hash=abc12345 @2026-12-10T10:42:00Z v03"
  page none Ready ""
  page bl Backlog "PASS hash=abc12345 @2026-12-10T10:42:00Z v3 rp=a"
} | jq -s '{results:.}' >"$tmp/tasks.json"
echo '{"results":[]}' >"$tmp/blocked.json"

out="$(bash "$SCRIPT" all "" "Everyone" "$tmp/tasks.json" "$tmp/blocked.json" 2>&1)" || { no "script runs" "$out"; echo "---- $PASS passed, $FAIL failed ----"; exit 1; }

expect() {
  local got; got="$(jq -c "$2" <<<"$out" 2>/dev/null)"
  if [ "$got" = "$3" ]; then ok "$1"; else no "$1" "got=$got expected=$3"; fi
}
expect "ready_total counts Ready only"                        '.ready_health.ready_total' 12
expect "v2 PASS bucket"                                       '.ready_health.ready_v2_pass' 1
expect "v3 PASS bucket counts rp=<id>, rp=skip, and a newline before rp (task not dropped)"            '.ready_health.ready_v3_pass' 3
expect "v1 bucket"                                            '.ready_health.ready_legacy_v1_pass' 1
expect "v3 without / with two / malformed rp, v4, v03, non-PASS, empty are unhealthy" '.ready_health.ready_non_pass_or_missing' 7
expect "buckets partition ready_total" \
  '.ready_health | (.ready_v2_pass + .ready_v3_pass + .ready_legacy_v1_pass + .ready_non_pass_or_missing) == .ready_total' true
expect "malformed rp on v3 counts as malformed (no rp, two rp, upper case)" '.ready_health.ready_malformed_verdict' 3
expect "score counts v2 and v3"                               '.ready_health.score_pct' 33

echo "---- $PASS passed, $FAIL failed ----"
[ "$FAIL" -eq 0 ]
