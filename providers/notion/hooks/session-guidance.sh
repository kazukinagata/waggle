#!/usr/bin/env bash
# session-guidance.sh — SessionStart hook that injects standing Waggle task-protocol
# guidance into the session as additionalContext.
#
# Invoked by providers/notion/hooks/hooks.json on SessionStart (startup|compact|resume).
# Reads the hook payload on stdin and emits a SessionStart decision on stdout:
#   {hookSpecificOutput: {hookEventName: "SessionStart", additionalContext: "..."}}
#
# The matcher includes `compact` so the guidance is re-injected after context
# compaction (where the original system reminder would otherwise be lost).
#
# This replaced the former PreToolUse hard-deny guard (check-task-write.sh). The guard
# could not tell a Waggle Task page from an unrelated Notion DB without a fetch, so it
# false-positive-denied unrelated writes. Guidance is advisory and never blocks a write,
# so it carries zero false-positive cost.
#
# Fail-open by design: any unexpected error emits `{}` (no context) and exits 0.

set -euo pipefail
fail(){ echo "{}"; exit 0; }
trap fail ERR

# The hook reads no environment variable: the Tasks database is named by the Waggle Config
# page, which only the skills read (the hook has no Notion access).
LOCATOR="the Waggle Tasks Notion database (named on the Waggle Config page)"

GUIDANCE="Waggle task protocol active. Waggle Task pages live in ${LOCATOR}. Do NOT create or modify Waggle Task pages by calling Notion MCP write tools directly (e.g. notion-create-pages / notion-update-page, or any tool that writes a relation or files property) — route every task create / update / status change / delegation / execution through the Waggle skills (managing-tasks, planning-tasks, executing-tasks, delegating-tasks, ingesting-messages, running-daily-tasks). Before moving any task into a Ready+ status (Ready / In Progress / In Review / Done), a live reviewing-quality run must produce a fresh Quality Verdict, and that verdict must be written in the same update as the Status change. Never promote a task to Ready+ with a bare Status-only write — promoting without a fresh review silently skips the quality review (AC/EP rubric + reproducibility check). Direct MCP writes also bypass executor-field invariants, Acknowledged At auto-set, and subtask cascading. Reading via notion-fetch / notion-search is fine."

jq -n --arg e SessionStart --arg c "$GUIDANCE" \
  '{hookSpecificOutput:{hookEventName:$e,additionalContext:$c}}'
