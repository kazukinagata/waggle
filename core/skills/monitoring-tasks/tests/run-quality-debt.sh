#!/usr/bin/env bash
# run-quality-debt.sh — behavior-pinning tests for the quality-debt lists and the
# missing-field list in scripts/analyze-tasks.sh. Requires bash + jq.
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
SCRIPT="$HERE/../scripts/analyze-tasks.sh"
PASS=0; FAIL=0
ok(){ echo "PASS: $1"; PASS=$((PASS+1)); }
no(){ echo "FAIL: $1 ($2)"; FAIL=$((FAIL+1)); }

OLD="2026-01-01T00:00:00.000Z"
NEW="$(date -u +%Y-%m-%dT%H:%M:%S.000Z)"

page() { # page <title> <status> <created> <ac> <ep> <tag-or-empty> [description]
  jq -cn --arg t "$1" --arg s "$2" --arg c "$3" --arg ac "$4" --arg ep "$5" --arg tag "$6" --arg d "${7-short}" '
    def rt: {rich_text: (if . == "" then [] else [{plain_text: .}] end)};
    {id: $t, url: "u", created_time: $c, properties: {
      Title: {title: [{plain_text: $t}]}, Status: {select: {name: $s}}, Executor: {select: {name: "ai"}},
      Priority: {select: {name: "High"}}, Assignee: {people: [{id: "p1"}]}, Issuer: {created_by: {id: "p1"}},
      Tags: {multi_select: (if $tag == "" then [] else [{name: $tag}] end)},
      Description: ($d | rt), "Acceptance Criteria": ($ac | rt), "Execution Plan": ($ep | rt)}}'
}

tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
LONG="$(printf 'x%.0s' $(seq 1 120))"
{
  page "review-empty"     "In Review" "$OLD" ""  ""  ""
  page "review-full"      "In Review" "$OLD" ac  ep  ""
  page "stub-old"         "Backlog"   "$OLD" ""  ""  "ingesting-messages"
  page "stub-import-old"  "Backlog"   "$OLD" ""  ""  "stub-import"
  page "stub-new"         "Backlog"   "$NEW" ""  ""  "ingesting-messages"
  page "stub-ready"       "Ready"     "$OLD" ac  ep  "ingesting-messages"
  page "週次定例"          "Backlog"   "$OLD" ""  ""  ""
  page "Team Meeting"     "Ready"     "$OLD" ""  ""  ""
  page "Prepare meeting"  "Backlog"   "$OLD" ac  ""  ""
  page "Long meeting"     "Backlog"   "$OLD" ""  ""  "" "$LONG"
  page "Past meeting"     "Done"      "$OLD" ""  ""  ""
} | jq -s '{results: .}' >"$tmp/tasks.json"
echo '{"results":[]}' >"$tmp/blocked.json"

out="$(bash "$SCRIPT" all "" "Everyone" "$tmp/tasks.json" "$tmp/blocked.json" 2>&1)" || { no "script runs" "$out"; echo "---- $PASS passed, $FAIL failed ----"; exit 1; }

expect() { # expect <name> <jq-path> <value>
  local got; got="$(jq -c "$2" <<<"$out" 2>/dev/null)"
  if [ "$got" = "$3" ]; then ok "$1"; else no "$1" "got=$got expected=$3"; fi
}

expect "In Review without AC and plan is listed with both fields" \
  '[.quality.missing_fields[] | select(.status == "In Review")]' \
  '[{"title":"review-empty","status":"In Review","missing":["Acceptance Criteria","Execution Plan"]}]'
expect "imported stubs: Backlog, 3+ days, either tag" \
  '[.quality_debt.stub_ingest_aged.tasks[].title] | sort' '["stub-import-old","stub-old"]'
expect "stub count matches" '.quality_debt.stub_ingest_aged.count' 2
expect "likely non-tasks: calendar-like title, short text, no AC or plan, still open" \
  '[.quality_debt.likely_non_tasks.tasks[].title] | sort' '["Team Meeting","週次定例"]'
expect "a task without Tags does not break the report" '.total_tasks' 11

echo "---- $PASS passed, $FAIL failed ----"
[ "$FAIL" -eq 0 ]
