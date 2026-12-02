#!/usr/bin/env bash
# run-check-relations.sh — behavior-pinning tests for scripts/check-relations.sh.
# Each issue kind has a failing fixture next to a healthy one. Requires bash + jq.
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
SCRIPT="$HERE/../scripts/check-relations.sh"
PASS=0; FAIL=0
ok(){ echo "PASS: $1"; PASS=$((PASS+1)); }
no(){ echo "FAIL: $1 ($2)"; FAIL=$((FAIL+1)); }

# check <name> <input-json> <expected "field:issue:taskId:otherId[:closed]" sorted, comma-joined> [expected-checked]
check() {
  local f out got
  f="$(mktemp)"; printf %s "$2" >"$f"
  out="$(bash "$SCRIPT" "$f")"; rm -f "$f"
  got="$(jq -r '[.issues[] | "\(.field):\(.issue):\(.taskId):\(.otherId)" + (if .bothClosed then ":closed" else "" end)] | sort | join(",")' <<<"$out" 2>/dev/null)" || { no "$1" "non-JSON: $out"; return; }
  if [ "$got" != "$3" ]; then no "$1" "issues='$got' expected='$3'"; return; fi
  if [ -n "${4:-}" ] && [ "$(jq -r .checked <<<"$out")" != "$4" ]; then no "$1" "checked=$(jq -r .checked <<<"$out") expected=$4"; return; fi
  ok "$1"
}

t(){ printf '{"id":"%s","title":"%s","status":"%s","parentTaskIds":%s,"blockedByIds":%s}' "$1" "$1" "$2" "$3" "$4"; }

check "one-way parent and dependency -> no issues" \
  "{\"tasks\":[$(t A Ready '["P"]' '["B"]'),$(t B Ready '[]' '[]'),$(t P 'In Progress' '[]' '[]')]}" "" 3
check "no tasks -> nothing checked" '{"tasks":[]}' "" 0
check "mutual Blocked By (both Ready) -> one issue for the pair" \
  "{\"tasks\":[$(t A Ready '[]' '["B"]'),$(t B Ready '[]' '["A"]')]}" "blockedBy:mutual:A:B"
check "mutual Parent Task -> one issue for the pair" \
  "{\"tasks\":[$(t C Ready '["P"]' '[]'),$(t P Ready '["C"]' '[]')]}" "parentTask:mutual:C:P"
check "mutual pair among other links is still found" \
  "{\"tasks\":[$(t A Ready '[]' '["X","B"]'),$(t B Ready '[]' '["Y","A"]'),$(t X Done '[]' '[]'),$(t Y Done '[]' '[]')]}" "blockedBy:mutual:A:B"
check "both closed -> reported with bothClosed" \
  "{\"tasks\":[$(t A Done '[]' '["B"]'),$(t B Cancelled '[]' '["A"]')]}" "blockedBy:mutual:A:B:closed"
check "one closed -> not bothClosed" \
  "{\"tasks\":[$(t A Done '[]' '["B"]'),$(t B Ready '[]' '["A"]')]}" "blockedBy:mutual:A:B"
check "self reference in Blocked By" \
  "{\"tasks\":[$(t A Ready '[]' '["A"]')]}" "blockedBy:self_reference:A:A"
check "self reference in Parent Task" \
  "{\"tasks\":[$(t A Ready '["A"]' '[]')]}" "parentTask:self_reference:A:A"
check "partner outside the scope -> not reported" \
  "{\"tasks\":[$(t A Ready '[]' '["B"]')]}" ""
check "mutual in both fields -> one issue per field" \
  "{\"tasks\":[$(t A Ready '["B"]' '["B"]'),$(t B Ready '["A"]' '["A"]')]}" "blockedBy:mutual:A:B,parentTask:mutual:A:B"
check "duplicate IDs in a relation -> reported once" \
  "{\"tasks\":[$(t A Ready '[]' '["B","B"]'),$(t B Ready '[]' '["A"]')]}" "blockedBy:mutual:A:B"

# the message follows the endpoint statuses: a Done blocker is resolved, a Cancelled one is not
msg(){ local f; f="$(mktemp)"; printf %s "$1" >"$f"; bash "$SCRIPT" "$f" | jq -r '.issues[0] | "\(.status)/\(.otherStatus)|\(.message)"'; rm -f "$f"; }
m="$(msg "{\"tasks\":[$(t A Ready '[]' '["B"]'),$(t B Done '[]' '["A"]')]}")"
case "$m" in "Ready/Done|"*"resolved"*) ok "Ready/Done pair -> statuses kept, message says resolved";; *) no "Ready/Done pair -> statuses kept, message says resolved" "$m";; esac
m="$(msg "{\"tasks\":[$(t A Ready '[]' '["B"]'),$(t B Cancelled '[]' '["A"]')]}")"
case "$m" in "Ready/Cancelled|"*"neither becomes actionable"*) ok "Ready/Cancelled pair -> still stuck";; *) no "Ready/Cancelled pair -> still stuck" "$m";; esac

# truncated relations are listed so the report can say the check is incomplete for them
f="$(mktemp)"; printf %s '{"tasks":[{"id":"A","title":"A","status":"Ready","parentTaskIds":[],"blockedByIds":[],"relationsTruncated":true},{"id":"B","title":"B","status":"Ready","parentTaskIds":[],"blockedByIds":[]},{"id":"C","title":"C","status":"Ready","parentTaskIds":[],"blockedByIds":[],"relationsTruncated":false}]}' >"$f"
out="$(bash "$SCRIPT" "$f")"; rm -f "$f"
[ "$(jq -c '[.truncated[].taskId]' <<<"$out")" = '["A"]' ] && ok "relationsTruncated -> listed in truncated (only true)" || no "relationsTruncated -> listed in truncated (only true)" "$out"
f="$(mktemp)"; printf %s '{"tasks":[{"id":"A","title":"A","status":"Ready","parentTaskIds":[],"blockedByIds":[]}]}' >"$f"
out="$(bash "$SCRIPT" "$f")"; rm -f "$f"
[ "$(jq -c '.truncated' <<<"$out")" = '[]' ] && ok "no truncation -> truncated is empty" || no "no truncation -> truncated is empty" "$out"

if bash "$SCRIPT" /nonexistent.json >/dev/null 2>&1; then no "missing input -> exit 1" "exit 0"; else ok "missing input -> exit 1"; fi

echo "---"
echo "passed: $PASS  failed: $FAIL"
[ "$FAIL" -eq 0 ]
