#!/usr/bin/env bash
# Deterministic Parent Task / Blocked By direction check for monitoring-tasks.
#
# Usage: check-relations.sh <relations_json_file>
#
# Input JSON (provider-neutral; the caller normalizes provider rows into it):
#   tasks  [ {id, title, status, parentTaskIds: [string], blockedByIds: [string]} ]
#          the tasks in the monitoring scope. Both lists are the RAW relations (every element),
#          not projected to the first one.
#          relationsTruncated (optional, boolean): the provider returned only part of either list
#          (Notion API rows carry at most 25 relation items and set has_more).
#
# Output:
#   { checked: <tasks in scope>,
#     truncated: [ {taskId, title} ]  tasks whose relations were cut off: a pair involving a
#                                     missing item cannot be seen, so the check is incomplete for them,
#     issues: [ {field, issue, taskId, title, otherId, otherTitle, status, otherStatus, bothClosed, message} ] }
#   field is "parentTask" or "blockedBy"; issue is one of:
#     mutual          two tasks list each other in the same field (reported once per pair).
#                     Parent Task: each looks like the other's subtask. Blocked By: each waits
#                     for the other, so neither is ever actionable.
#     self_reference  a task lists itself.
#   bothClosed is true when both tasks are Done or Cancelled (the pair no longer gates anything).
#   A pair is seen only when both tasks are in scope; a task outside the scope is not looked up.
#   Exit code 0 on success; 1 on unreadable input.

set -euo pipefail

INPUT_FILE="${1:?Usage: check-relations.sh <relations_json_file>}"
if [ ! -f "$INPUT_FILE" ]; then
  echo "Error: File not found: $INPUT_FILE" >&2
  exit 1
fi
if ! command -v jq &>/dev/null; then
  echo "Error: jq is required but not installed." >&2
  exit 1
fi

jq '
  def closed: . == "Done" or . == "Cancelled";
  (.tasks // []) as $tasks |
  (reduce $tasks[] as $t ({}; .[$t.id] = $t)) as $by_id |
  {
    checked: ($tasks | length),
    truncated: [$tasks[] | select(.relationsTruncated == true) | {taskId: .id, title: (.title // "")}],
    issues: [
      ({key: "parentTask", list: "parentTaskIds"}, {key: "blockedBy", list: "blockedByIds"}) as $f |
      $tasks[] as $t |
      (($t[$f.list] // []) | unique[]) as $oid |
      if $oid == $t.id then
        {field: $f.key, issue: "self_reference", taskId: $t.id, title: ($t.title // ""), otherId: $oid,
         otherTitle: ($t.title // ""), bothClosed: (($t.status // "") | closed),
         message: "The task lists itself."}
      elif ($by_id[$oid] != null) and ((($by_id[$oid][$f.list] // []) | index($t.id)) != null) and ($t.id < $oid) then
        $by_id[$oid] as $o |
        {field: $f.key, issue: "mutual", taskId: $t.id, title: ($t.title // ""), otherId: $oid,
         otherTitle: ($o.title // ""),
         status: ($t.status // ""), otherStatus: ($o.status // ""),
         bothClosed: ((($t.status // "") | closed) and (($o.status // "") | closed)),
         message: (if $f.key == "parentTask"
           then "The two tasks list each other as Parent Task; each looks like the other'"'"'s subtask."
           elif ($t.status // "") == "Done" or ($o.status // "") == "Done"
           then "The two tasks list each other in Blocked By. A Done blocker counts as resolved, so the link is wrong data rather than a stuck task."
           else "The two tasks list each other in Blocked By; each waits for the other, so neither becomes actionable." end)}
      else empty end
    ]
  }
' "$INPUT_FILE"
