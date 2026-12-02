#!/usr/bin/env bash
# Tell whether the Tasks DB's Parent Task and Blocked By relations are synced to themselves.
#
# Usage: check-relation-sync.sh <input_json_file>
#
# Input JSON:
#   state   the JSON inside <data-source-state> of the Tasks data source as `notion-fetch` returns it,
#           copied verbatim (its `schema` maps property name -> {type, propertyUrl?, ...}).
#           Blocked By is a Core field, so a state whose schema lacks it is rejected: that is a sign
#           the wrong object was passed, and passing it would report ok without checking anything.
#   row     one page object from a Notion API query of the Tasks DB (`notion-query` or
#           `query-tasks.sh`), copied verbatim. Its `properties` give each property's own ID.
#           May be null when no such query tool is available.
#
# Output:
#   { ok: <false when any field is self_synced or cross_synced>,
#     fields: [ {name, state, reverse, message} ] }  for each of Parent Task / Blocked By that exists.
#   reverse is the name of the synced property when the row identifies it, else null.
#   state is one of:
#     one_way      no synced property (the setup before waggle-notion 3.11.0)
#     two_way      synced to a separate property waggle does not use (Sub-tasks / Blocking, or any
#                  other name, or one the row does not list)
#     self_synced  synced to itself: every link is written on both pages, so every pair is mutual
#     cross_synced synced to another property waggle reads (Parent Task, Blocked By, Group Anchor):
#                  a link written in one is written back into the other
#     unknown      two-way, but the row did not give the property's own ID to compare with
#   Exit code 0 on success; non-zero on unreadable input, a missing state.schema, or no Blocked By.
#
# Why the row: `notion-fetch` shows a relation's synced property only as
# `collectionProperty://<data source>/<base64 of the synced property's ID>` and never shows a property's
# own ID. A query row does (percent-encoded). The relation is self-synced when the two are the same ID.

set -euo pipefail

INPUT_FILE="${1:?Usage: check-relation-sync.sh <input_json_file>}"
if [ ! -f "$INPUT_FILE" ]; then
  echo "Error: File not found: $INPUT_FILE" >&2
  exit 1
fi
if ! command -v jq &>/dev/null; then
  echo "Error: jq is required but not installed." >&2
  exit 1
fi

jq '
  def hexval: ascii_downcase | explode | map(if . >= 97 then . - 87 else . - 48 end) | .[0] * 16 + .[1];
  def urldecode: gsub("%(?<h>[0-9A-Fa-f]{2})"; [.h | hexval] | implode);
  # Compare base64 forms without padding and in the standard alphabet.
  def b64norm: gsub("="; "") | gsub("-"; "+") | gsub("_"; "/");

  (.state.schema // error("state.schema missing: pass the <data-source-state> JSON verbatim as state")) as $schema |
  (if $schema["Blocked By"] == null then error("Blocked By not in state.schema: pass the Tasks <data-source-state> JSON verbatim as state") else . end) |
  (.row.properties // {}) as $props |
  def enc: urldecode | @base64 | b64norm;
  ["Parent Task", "Blocked By", "Group Anchor"] as $waggle |
  [ ("Parent Task", "Blocked By") as $name |
    select($schema[$name] != null) |
    $schema[$name] as $p |
    ($p.propertyUrl // "") as $url |
    if $url == "" then
      {name: $name, state: "one_way", reverse: null, message: "\($name) is a one-way relation."}
    else
      ($url | sub("^collectionProperty://[^/]*/"; "") | b64norm) as $synced |
      ($props[$name].id // null) as $id |
      ([$props | to_entries[] | select((.value.id // null) != null and (.value.id | enc) == $synced) | .key] | first // null) as $rev |
      if $id == null then
        {name: $name, state: "unknown", reverse: null, message: "\($name) is two-way; its own property ID was not available, so a sync to itself or to another waggle field could not be ruled out."}
      elif ($id | enc) == $synced then
        {name: $name, state: "self_synced", reverse: $name, message: "\($name) is synced to itself: a link written on one task is written back on the other, so every pair points both ways."}
      elif $rev != null and ($waggle | index($rev)) != null then
        {name: $name, state: "cross_synced", reverse: $rev, message: "\($name) is synced to \($rev), which waggle also reads: a link written in one is written back into the other."}
      else
        {name: $name, state: "two_way", reverse: $rev, message: "\($name) is two-way with a separate reverse property\(if $rev then " (" + $rev + ")" else "" end)."}
      end
    end
  ] as $fields |
  {ok: ([$fields[] | select(.state == "self_synced" or .state == "cross_synced")] | length == 0), fields: $fields}
' "$INPUT_FILE"
