#!/usr/bin/env bash
# run-group-anchor.sh — behavior-pinning tests for validate-group-anchor.sh.
#
# Every rule in SKILL.md "Group Anchor Validation" has at least one failing
# fixture here, next to a passing one that differs only in the field under test.
# Any change to the script or that table must update this file in the same commit.
#
# Requires bash + jq. Exit 0 only if every case passes.
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
SCRIPT="$HERE/../scripts/validate-group-anchor.sh"

PASS=0; FAIL=0
ok(){ echo "PASS: $1"; PASS=$((PASS+1)); }
no(){ echo "FAIL: $1 ($2)"; FAIL=$((FAIL+1)); }

# Baseline: existing top-level task T joins the group of top-level anchor A.
BASE='{
  "taskId": "T",
  "parentTaskId": null,
  "groupAnchorIds": ["A"],
  "currentGroupAnchorId": null,
  "hasMembers": false,
  "anchor": {"lookup": "found", "groupAnchorIds": [], "parentTaskId": null, "status": "In Progress"}
}'

# run <name> <json-override> <expect-valid:true|false> [expect-rule]
# The override is merged shallowly at the top level and deeply into "anchor".
run() {
  local name="$1" override="$2" expect="$3" rule="${4:-}"
  local f out valid
  f="$(mktemp)"
  jq -nc --argjson base "$BASE" --argjson o "$override" '$base * $o' >"$f"
  out="$(bash "$SCRIPT" "$f")"; rm -f "$f"
  if ! jq -e . <<<"$out" >/dev/null 2>&1; then no "$name" "non-JSON: $out"; return; fi
  valid="$(jq -r '.valid' <<<"$out")"
  if [ "$valid" != "$expect" ]; then no "$name" "valid=$valid expected=$expect; $out"; return; fi
  if [ -n "$rule" ] && ! jq -e --arg r "$rule" '.errors[]|select(.rule==$r)' <<<"$out" >/dev/null; then
    no "$name" "missing error rule '$rule'; $out"; return
  fi
  if [ "$expect" = "true" ] && [ "$(jq '.errors|length' <<<"$out")" != "0" ]; then
    no "$name" "valid but errors present; $out"; return
  fi
  ok "$name"
}

# --- passing shapes -------------------------------------------------------------
run "join a group -> valid" '{}' true
run "new task (no id yet) joins a group -> valid" '{"taskId":null}' true
run "clear Group Anchor -> valid" '{"groupAnchorIds":[],"currentGroupAnchorId":"A","anchor":null}' true
run "ungrouped task with no change -> valid" '{"groupAnchorIds":[],"anchor":null}' true
run "Done anchor -> valid" '{"anchor":{"status":"Done"}}' true
run "unchanged link to an anchor that became Cancelled -> valid" '{"currentGroupAnchorId":"A","anchor":{"status":"Cancelled"}}' true
run "anchor task gains no parent -> valid" '{"groupAnchorIds":[],"anchor":null,"hasMembers":true}' true
run "subtask that is not grouped and has no members -> valid" '{"groupAnchorIds":[],"anchor":null,"parentTaskId":"P"}' true

# --- cardinality ----------------------------------------------------------------
run "two anchors -> invalid" '{"groupAnchorIds":["A","B"]}' false single_value

# --- the task as a member -------------------------------------------------------
run "self reference -> invalid" '{"groupAnchorIds":["T"]}' false no_self_reference
run "grouped subtask -> invalid" '{"parentTaskId":"P"}' false no_grouped_subtask
run "anchor pointing elsewhere -> invalid" '{"hasMembers":true}' false anchor_cannot_point
run "members unknown -> invalid (fail closed)" '{"hasMembers":"unknown"}' false members_unverified
run "members key absent -> invalid (fail closed)" '{"hasMembers":null}' false members_unverified

# --- the chosen anchor ----------------------------------------------------------
run "anchor not fetched -> invalid (fail closed)" '{"anchor":null}' false anchor_unverified
run "anchor lookup unavailable -> invalid" '{"anchor":{"lookup":"unavailable"}}' false anchor_unverified
run "anchor missing -> invalid" '{"anchor":{"lookup":"missing"}}' false anchor_not_found
run "chain (anchor points elsewhere) -> invalid" '{"anchor":{"groupAnchorIds":["Z"]}}' false no_chain
run "anchor is a subtask -> invalid" '{"anchor":{"parentTaskId":"P"}}' false anchor_not_subtask
run "newly chosen Cancelled anchor -> invalid" '{"anchor":{"status":"Cancelled"}}' false no_cancelled_anchor
run "switch to a Cancelled anchor -> invalid" '{"currentGroupAnchorId":"B","anchor":{"status":"Cancelled"}}' false no_cancelled_anchor

# Incomplete "found" records: the key is removed from the baseline anchor.
for key in groupAnchorIds parentTaskId status; do
  f="$(mktemp)"; jq -nc --argjson base "$BASE" --arg k "$key" '$base | del(.anchor[$k])' >"$f"
  out="$(bash "$SCRIPT" "$f")"; rm -f "$f"
  if [ "$(jq -r .valid <<<"$out")" = "false" ] && jq -e '.errors[]|select(.rule=="anchor_unverified")' <<<"$out" >/dev/null; then
    ok "found anchor without $key -> invalid (fail closed)"
  else
    no "found anchor without $key -> invalid (fail closed)" "$out"
  fi
done
run "unrecognized anchor lookup -> invalid" '{"anchor":{"lookup":"ok"}}' false anchor_unverified

# --- reverse path: giving a Parent Task to an anchor ----------------------------
run "anchor becomes a subtask -> invalid" '{"groupAnchorIds":[],"anchor":null,"parentTaskId":"P","hasMembers":true}' false anchor_not_subtask
run "parent set, members unknown -> invalid (fail closed)" '{"groupAnchorIds":[],"anchor":null,"parentTaskId":"P","hasMembers":"unknown"}' false members_unverified

# --- input file -----------------------------------------------------------------
out="$(bash "$SCRIPT" /nonexistent/file.json)"
if [ "$(jq -r '.valid' <<<"$out")" = "false" ] && jq -e '.errors[]|select(.rule=="file_exists")' <<<"$out" >/dev/null; then
  ok "missing input file -> invalid"
else
  no "missing input file -> invalid" "$out"
fi

echo "---"
echo "passed: $PASS  failed: $FAIL"
[ "$FAIL" -eq 0 ]
