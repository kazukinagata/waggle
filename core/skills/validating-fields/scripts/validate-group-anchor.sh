#!/usr/bin/env bash
# Deterministic validation of the Group Anchor / Parent Task shape of ONE task,
# evaluated on the state the task will have AFTER the intended write.
#
# Usage: validate-group-anchor.sh <relation_json_file>
#
# Input JSON (all keys describe the state after the write; see SKILL.md
# "Group Anchor Validation" for how the caller builds it):
#   taskId                 string|null   ID of the task (null when it is not created yet)
#   parentTaskId           string|null   the task's Parent Task after the write
#   groupAnchorIds         [string]      the task's Group Anchor after the write, RAW
#                                        (every element the relation will hold; do not
#                                        project to the first element)
#   currentGroupAnchorId   string|null   the task's Group Anchor before the write
#   hasMembers             true|false|"unknown"
#                                        whether any other task points to this task as
#                                        its anchor ("unknown" if the lookup failed or
#                                        was incomplete)
#   anchor                 object|null   the chosen anchor, fetched by the caller:
#     lookup               "found"|"missing"|"unavailable" (anything else is unverified)
#     groupAnchorIds       [string]      the anchor's own Group Anchor (raw)
#     parentTaskId         string|null
#     status               string
#                          When lookup is "found", all three fields above must be
#                          present (groupAnchorIds an array, status a string), or the
#                          link is rejected as unverified.
#
# Output:
#   JSON: { valid: bool, errors: [...], warnings: [] }
#   Exit code: always 0 (check .valid in output)

set -euo pipefail

INPUT_FILE="${1:?Usage: validate-group-anchor.sh <relation_json_file>}"

if [ ! -f "$INPUT_FILE" ]; then
  echo "{\"valid\":false,\"errors\":[{\"field\":\"input\",\"rule\":\"file_exists\",\"message\":\"Input file not found: ${INPUT_FILE}\"}],\"warnings\":[]}"
  exit 0
fi

if ! command -v jq &>/dev/null; then
  echo "Error: jq is required but not installed." >&2
  exit 1
fi

jq '
  def err($rule; $msg): {"field":"Group Anchor","rule":$rule,"message":$msg};

  (.taskId // null) as $task_id |
  (.parentTaskId // null) as $parent |
  (.groupAnchorIds // []) as $ids |
  (.currentGroupAnchorId // null) as $current |
  (if has("hasMembers") then .hasMembers else "unknown" end) as $members |
  (.anchor // null) as $anchor |
  ($ids | length) as $count |
  (if $count == 1 then $ids[0] else null end) as $anchor_id |

  [
    # --- cardinality ---------------------------------------------------------
    (if $count > 1 then err("single_value"; "Group Anchor holds \($count) tasks; it may point to at most one anchor.") else empty end),

    # --- the task as a member (it points to an anchor) -----------------------
    (if $count == 1 then
      (if $task_id != null and $anchor_id == $task_id
        then err("no_self_reference"; "A task cannot be its own anchor.") else empty end),
      (if $parent != null
        then err("no_grouped_subtask"; "A subtask (Parent Task is set) cannot be grouped.") else empty end),
      (if $members == true
        then err("anchor_cannot_point"; "This task is the anchor of a group; an anchor cannot point to another anchor.")
       elif $members != false
        then err("members_unverified"; "Could not confirm whether other tasks point to this task; the write is not safe to perform.")
       else empty end),
      (if $anchor == null or ($anchor.lookup // "unavailable") == "unavailable"
        then err("anchor_unverified"; "The chosen anchor could not be fetched; the write is not safe to perform.")
       elif ($anchor.lookup | IN("found", "missing")) | not
        then err("anchor_unverified"; "The anchor lookup result is not recognized; the write is not safe to perform.")
       elif $anchor.lookup == "found" and ((($anchor.groupAnchorIds | type) != "array") or ($anchor | has("parentTaskId") | not) or (($anchor.status | type) != "string"))
        then err("anchor_unverified"; "The anchor record is incomplete (Group Anchor, Parent Task or Status missing); the write is not safe to perform.")
       elif $anchor.lookup == "missing"
        then err("anchor_not_found"; "The chosen anchor does not exist (deleted or archived).")
       else
        (if (($anchor.groupAnchorIds // []) | length) > 0
          then err("no_chain"; "The chosen anchor already points to another anchor; groups are one level deep.") else empty end),
        (if ($anchor.parentTaskId // null) != null
          then err("anchor_not_subtask"; "The chosen anchor is a subtask; only top-level tasks can be anchors.") else empty end),
        (if ($anchor.status // "") == "Cancelled" and $anchor_id != $current
          then err("no_cancelled_anchor"; "The chosen anchor is Cancelled; choose an active or Done task.") else empty end)
       end)
     else empty end),

    # --- the task as an anchor (others point to it) and also a subtask -------
    (if $count == 0 and $parent != null then
      (if $members == true
        then err("anchor_not_subtask"; "This task is the anchor of a group; it cannot become a subtask.")
       elif $members != false
        then err("members_unverified"; "Could not confirm whether other tasks point to this task; the write is not safe to perform.")
       else empty end)
     else empty end)
  ] as $errors |
  {valid: ($errors | length == 0), errors: $errors, warnings: []}
' "$INPUT_FILE"
