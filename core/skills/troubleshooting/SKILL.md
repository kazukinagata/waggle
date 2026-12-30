---
name: troubleshooting
description: >
  Diagnoses common Waggle issues: schema mismatches, missing fields,
  broken ingestion, and version incompatibilities.
  Use when something isn't working as expected — errors, missing data,
  unexpected behavior, or after upgrading Waggle.
  Triggers on: "troubleshoot", "debug", "not working", "error",
  "something is wrong", "broken", "help me fix".
user-invocable: true
---

# Waggle — Troubleshooting

Goal: find the cause of what the user sees, show how you know it, and repair it with their agreement. A plausible
guess is not a diagnosis: look at the data that would prove or disprove it before you name it.

## Output Discipline

This skill runs as a multi-step pipeline, but the user only needs its outcomes. Do not
narrate step transitions ("Now I'll...", "X done, next Y") and do not relay protocol
internals — provider detection, config/schema checks, cache state, validation plumbing.
Surfacing them buries what actually matters.

Emit user-facing text only when it changes something for the user:

- a prompt or confirmation that needs their input
- an error or a warning
- an intermediate result that changes the recommended resolution path
- the final result summary

Diagnostic findings (provider, schema, config state) are this skill's outcome — report
them in the diagnosis, not as step-by-step narration while checking.

## Limits

- Reading needs no permission. **Every change to the schema, the settings or a task needs the user's yes first**,
  even one that waggle repairs by itself elsewhere: other people use the same board.
- Never propose a fix that loses data without saying so. A field under an old name still holds its values, so
  rename it; do not add an empty one beside it, and do not drop it.
- Say what you could not check.

## Find the Cause

Start from the symptom, not from a full inspection. When the user names none, ask for it, or check the schema.

Invoke the `bootstrap-session` skill, unless `active_provider` and `current_user` are already set in this
conversation. When that already fails, its error is the finding: explain it, and point to the `setting-up-tasks`
skill when nothing is configured.

These are the places where the cause usually is:

| Symptom | Look at |
|---|---|
| Anything that began with an update | `${CLAUDE_PLUGIN_ROOT}/CHANGELOG.md` (Read it): entries between the old version and the one in `${CLAUDE_PLUGIN_ROOT}/.claude-plugin/plugin.json`, above all renamed fields and migration steps. Then the schema |
| Errors on a read or write, missing values | The schema of the Tasks database, read with the active provider's own means, against the fields the provider skill expects: missing Core and Extended fields, old names (`Assignees` is now `Assignee`), missing options of Status or Executor |
| Tasks that do not show up for a person | Whether `Assignee` exists under that name, is filled, and holds the same user ID as `current_user.id` |
| A task that will not change its status | The errors and warnings of the `validating-fields` skill for the target status |
| Messages that do not become tasks | Whether a messaging tool is available; whether the message already has an Intake Log entry; whether it is older than the lookback period; Active Threads that are `active` but were last checked over 7 days ago |
| Settings, leftovers of older versions, slow or capped queries | The `health-checking` skill |

## Repair

Show the cause, the evidence and the fix, and ask. Use the provider skill's own repair statement or migration guide
where it has one. After the yes, make the change and **look again at what the user complained about**: the repair is
done when that works, not when the write succeeded.

## Report

Lead with the cause in one sentence. For each issue, say whether it is fixed, waits for the user, or is not
solved, and name the changelog entry when a version change caused it.
