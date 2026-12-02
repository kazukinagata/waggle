#!/usr/bin/env bash
# Deterministic Group Anchor health check for monitoring-tasks.
#
# Usage: check-groups.sh <groups_json_file>
#
# Input JSON (provider-neutral; the caller normalizes provider rows into it):
#   tasks    [ {id, title, status, parentTaskId, groupAnchorIds: [string]} ]
#            the tasks in the monitoring scope. groupAnchorIds is the RAW relation
#            (every element), not projected to the first one.
#   anchors  [ {id, lookup: "found"|"missing"|"unavailable", title, status,
#               parentTaskId, groupAnchorIds: [string]} ]
#            every anchor referenced by a task above, fetched by ID. Anchors that
#            are also in `tasks` may be listed here too. Lookup data only: anchors
#            never change the task counts of the report.
#
# Output:
#   { checked: <tasks with a Group Anchor>, issues: [ {taskId, title, anchorId, issue, message} ] }
#   issue is one of: multiple_values, self_reference, grouped_subtask, anchor_missing,
#   anchor_unverified, anchor_cancelled, anchor_is_subtask, chain, cycle.
#   Exit code 0 on success; 1 on unreadable input.

set -euo pipefail

INPUT_FILE="${1:?Usage: check-groups.sh <groups_json_file>}"
if [ ! -f "$INPUT_FILE" ]; then
  echo "Error: File not found: $INPUT_FILE" >&2
  exit 1
fi
if ! command -v jq &>/dev/null; then
  echo "Error: jq is required but not installed." >&2
  exit 1
fi

jq '
  def issue($t; $a; $kind; $msg): {taskId: $t.id, title: ($t.title // ""), anchorId: $a, issue: $kind, message: $msg};

  (.tasks // []) as $tasks |
  # Lookup table: tasks in scope first, then fetched anchors override with their lookup result.
  (reduce $tasks[] as $t ({}; .[$t.id] = ($t + {lookup: "found"}))) as $in_scope |
  (reduce (.anchors // [])[] as $a ($in_scope; .[$a.id] = $a)) as $by_id |
  [ $tasks[] | select(((.groupAnchorIds // []) | length) > 0) ] as $grouped |
  {
    checked: ($grouped | length),
    issues: [
      $grouped[] as $t |
      ($t.groupAnchorIds) as $ids |
      # Cardinality and the shape of the task itself are reported once per task; the anchor
      # checks run for every referenced ID, so a malformed multi-value relation still
      # names each broken link.
      (if ($ids | length) > 1 then issue($t; $ids[0]; "multiple_values"; "Group Anchor holds \($ids | length) tasks; only one is allowed.") else empty end),
      (if ($t.parentTaskId // null) != null then issue($t; $ids[0]; "grouped_subtask"; "A subtask has a Group Anchor.") else empty end),
      ($ids | unique[]) as $aid |
      ($by_id[$aid] // {lookup: "unavailable"}) as $a |
      (if $aid == $t.id then issue($t; $aid; "self_reference"; "The task is its own anchor.")
       elif $a.lookup == "missing" then issue($t; $aid; "anchor_missing"; "The anchor no longer exists (deleted or archived).")
       elif $a.lookup != "found" then issue($t; $aid; "anchor_unverified"; "The anchor could not be fetched; its state is unknown.")
       else
         (if $a.status == "Cancelled" then issue($t; $aid; "anchor_cancelled"; "The anchor is Cancelled.") else empty end),
         (if ($a.parentTaskId // null) != null then issue($t; $aid; "anchor_is_subtask"; "The anchor is a subtask.") else empty end),
         (if (($a.groupAnchorIds // []) | length) > 0 then
            (if ($a.groupAnchorIds | index($t.id)) != null
              then issue($t; $aid; "cycle"; "The task and its anchor point to each other.")
              else issue($t; $aid; "chain"; "The anchor points to another anchor; groups are one level deep.") end)
          else empty end)
       end)
    ]
  }
' "$INPUT_FILE"
