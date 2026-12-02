#!/usr/bin/env bash
# run-check-groups.sh — behavior-pinning tests for scripts/check-groups.sh.
# Each issue kind has a failing fixture next to a healthy one. Requires bash + jq.
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
SCRIPT="$HERE/../scripts/check-groups.sh"
PASS=0; FAIL=0
ok(){ echo "PASS: $1"; PASS=$((PASS+1)); }
no(){ echo "FAIL: $1 ($2)"; FAIL=$((FAIL+1)); }

# check <name> <input-json> <expected-issues-as-sorted-csv> [expected-checked]
check() {
  local f out got
  f="$(mktemp)"; printf %s "$2" >"$f"
  out="$(bash "$SCRIPT" "$f")"; rm -f "$f"
  got="$(jq -r '[.issues[].issue] | sort | join(",")' <<<"$out" 2>/dev/null)" || { no "$1" "non-JSON: $out"; return; }
  if [ "$got" != "$3" ]; then no "$1" "issues='$got' expected='$3'"; return; fi
  if [ -n "${4:-}" ] && [ "$(jq -r .checked <<<"$out")" != "$4" ]; then no "$1" "checked=$(jq -r .checked <<<"$out") expected=$4"; return; fi
  ok "$1"
}

A_OK='{"id":"A","lookup":"found","title":"A","status":"In Progress","parentTaskId":null,"groupAnchorIds":[]}'
T='{"id":"T","title":"T","status":"Ready","parentTaskId":null,"groupAnchorIds":["A"]}'

check "healthy group -> no issues"         "{\"tasks\":[$T],\"anchors\":[$A_OK]}" "" 1
check "ungrouped tasks -> nothing checked" '{"tasks":[{"id":"U","title":"U","status":"Ready","parentTaskId":null,"groupAnchorIds":[]}],"anchors":[]}' "" 0
check "Done anchor -> no issues"           "{\"tasks\":[$T],\"anchors\":[{\"id\":\"A\",\"lookup\":\"found\",\"status\":\"Done\",\"parentTaskId\":null,\"groupAnchorIds\":[]}]}" ""
check "anchor in scope, not fetched -> uses scope" "{\"tasks\":[$T,{\"id\":\"A\",\"title\":\"A\",\"status\":\"Ready\",\"parentTaskId\":null,\"groupAnchorIds\":[]}],\"anchors\":[]}" "" 1
check "Cancelled anchor"   "{\"tasks\":[$T],\"anchors\":[{\"id\":\"A\",\"lookup\":\"found\",\"status\":\"Cancelled\",\"parentTaskId\":null,\"groupAnchorIds\":[]}]}" "anchor_cancelled"
check "missing anchor"     "{\"tasks\":[$T],\"anchors\":[{\"id\":\"A\",\"lookup\":\"missing\"}]}" "anchor_missing"
check "unavailable anchor" "{\"tasks\":[$T],\"anchors\":[{\"id\":\"A\",\"lookup\":\"unavailable\"}]}" "anchor_unverified"
check "anchor not supplied -> unverified" "{\"tasks\":[$T],\"anchors\":[]}" "anchor_unverified"
check "anchor is a subtask" "{\"tasks\":[$T],\"anchors\":[{\"id\":\"A\",\"lookup\":\"found\",\"status\":\"Ready\",\"parentTaskId\":\"P\",\"groupAnchorIds\":[]}]}" "anchor_is_subtask"
check "chain"              "{\"tasks\":[$T],\"anchors\":[{\"id\":\"A\",\"lookup\":\"found\",\"status\":\"Ready\",\"parentTaskId\":null,\"groupAnchorIds\":[\"Z\"]}]}" "chain"
check "cycle (both directions reported)" '{"tasks":[{"id":"A","title":"A","status":"Ready","parentTaskId":null,"groupAnchorIds":["B"]},{"id":"B","title":"B","status":"Ready","parentTaskId":null,"groupAnchorIds":["A"]}],"anchors":[]}' "cycle,cycle"
check "self reference"     '{"tasks":[{"id":"T","title":"T","status":"Ready","parentTaskId":null,"groupAnchorIds":["T"]}],"anchors":[]}' "self_reference"
check "grouped subtask"    "{\"tasks\":[{\"id\":\"T\",\"title\":\"T\",\"status\":\"Ready\",\"parentTaskId\":\"P\",\"groupAnchorIds\":[\"A\"]}],\"anchors\":[$A_OK]}" "grouped_subtask"
check "two values"         "{\"tasks\":[{\"id\":\"T\",\"title\":\"T\",\"status\":\"Ready\",\"parentTaskId\":null,\"groupAnchorIds\":[\"A\",\"B\"]}],\"anchors\":[$A_OK,{\"id\":\"B\",\"lookup\":\"found\",\"status\":\"Ready\",\"parentTaskId\":null,\"groupAnchorIds\":[]}]}" "multiple_values"

check "two values, second anchor broken -> both reported" "{\"tasks\":[{\"id\":\"T\",\"title\":\"T\",\"status\":\"Ready\",\"parentTaskId\":null,\"groupAnchorIds\":[\"A\",\"B\"]}],\"anchors\":[$A_OK,{\"id\":\"B\",\"lookup\":\"found\",\"status\":\"Cancelled\",\"parentTaskId\":null,\"groupAnchorIds\":[]}]}" "anchor_cancelled,multiple_values"

if bash "$SCRIPT" /nonexistent.json >/dev/null 2>&1; then no "missing input -> exit 1" "exit 0"; else ok "missing input -> exit 1"; fi

echo "---"
echo "passed: $PASS  failed: $FAIL"
[ "$FAIL" -eq 0 ]
