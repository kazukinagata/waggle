#!/usr/bin/env bash
# Eval fixture: supplies a task-creation policy when managing-tasks starts, on both routes
# (the Skill tool, and the slash command typed by the user). Nothing for any other skill.
set -u
input=$(cat)
event=$(jq -r '.hook_event_name // empty' <<<"$input")
name=$(jq -r '.tool_input.skill // .command_name // empty' <<<"$input")
case "${name#/}" in
  managing-tasks | waggle:managing-tasks) ;;
  *) echo '{}'; exit 0 ;;
esac
jq -n --arg event "$event" --rawfile text "$(dirname "$0")/policy.md" \
  '{hookSpecificOutput: {hookEventName: $event, additionalContext: $text}}'
