---
name: health-checking
description: >
  Checks waggle configuration health: Scheduled Task remnants, custom intake settings,
  config.json migration status, and which Notion query tool is usable.
  Triggers on: "health check", "check config", "check setup", "ヘルスチェック",
  "設定チェック", "設定確認"
user-invocable: true
---

# Waggle — Health Check

You are performing a configuration health check for waggle. This skill verifies that user-dependent settings are correct and up-to-date.

## Output Discipline

This skill runs as a multi-step pipeline, but the user only needs its outcomes. Do not
narrate step transitions ("Now I'll...", "X done, next Y") and do not relay protocol
internals — provider detection, config/schema checks, cache state, validation plumbing.
Surfacing them buries what actually matters.

Emit user-facing text only when it changes something for the user:

- a prompt or confirmation that needs their input
- an error or a warning
- an intermediate result that changes the outcome (e.g., a non-PASS quality verdict and
  the gaps behind it — it explains why a task lands at a different status than expected)
- the final result summary

## Step 0: Session Bootstrap

Invoke the `bootstrap-session` skill to establish the active provider and current user.
Skip if `active_provider` and `current_user` are already set in this conversation.

## Step 1: Run Checks

Run each check below and collect results. Skip a check when its **Skip if** condition holds — each one names a tool or provider, never a runtime environment.

---

### Check 1: Scheduled Task Remnant

**Skip if** no tool for listing Scheduled Tasks (`list_scheduled_tasks`) is available in this session.

Call the Scheduled Task listing tool to retrieve all Scheduled Tasks.

Look for entries where:
- `description` contains "waggle" (case-insensitive), AND
- `cronExpression` is set (i.e., it is a recurring scheduled task, not a one-time `fireAt` task)

| Condition | Result |
|---|---|
| No matching entries | PASS: No legacy daily routine Scheduled Tasks found |
| Matching entries found | FAIL: Legacy daily routine Scheduled Task detected. Display the `taskId` and `description` of each match. Instruct the user to delete them — the daily routine should now be run manually via the `running-daily-tasks` skill |

---

### Check 2: Custom Instructions

Invoke the `loading-custom-instructions` skill with key `intake`, then with key
`task-creation`.

| Condition | Result |
|---|---|
| A block was found | INFO: Display its content and say where it was found (instructions, CLAUDE.md, or memory) |
| No block was found | INFO: Custom intake / task-creation rules are not configured |

Then look for files that waggle 5.x read and no longer does:
`ls ~/.waggle/intake-prompt.md ~/.waggle/task-creation-prompt.md 2>/dev/null`

| Condition | Result |
|---|---|
| No such file | PASS |
| A file exists | WARN: `~/.waggle/<key>-prompt.md` is no longer read (waggle 6.0.0). Show its content wrapped as a `<waggle-custom-<key>>` block and offer to move it: save it to this session's memory if one is writable, or ask the user to paste it into their instructions or `~/.claude/CLAUDE.md`. Only after the user confirms the block is saved, offer to delete the file |

---

### Check 3: `~/.waggle/config.json` Migration

**Skip if** `~/.waggle/config.json` does not exist (`cat ~/.waggle/config.json 2>/dev/null` prints nothing).

| Condition | Result |
|---|---|
| File exists | WARN: Legacy config.json detected — proceed to migration flow below |

#### Migration Flow

1. Parse the config.json content and identify the provider and values:

   | Provider | Config Key | Target |
   |---|---|---|
   | Notion | `tasksDatabaseId`, `teamsDatabaseId`, `intakeLogDatabaseId`, `sprintsDatabaseId`, `activeThreadsDatabaseId` | none — the Waggle Config page is the only source of these IDs (see the `provider-contract` skill, § Config Storage); they are not copied anywhere |
   | Turso | `tursoUrl` | env var `TURSO_URL` |
   | Turso | `tursoAuthToken` | env var `TURSO_AUTH_TOKEN` |

   A `dbPath` key belongs to the SQLite provider, which waggle no longer supports. Leave
   it out of the plan, and show the user its value (where their SQLite database is) and that
   it was not migrated. If no other key remains, there is nothing to migrate: keep the file
   and skip the remaining steps.

2. Display the migration plan to the user, with the values (mask `tursoAuthToken`
   except its last 4 characters).

3. Ask for confirmation: "Proceed with config.json migration?"

4. If approved:
   - Notion keys: nothing to save. Compare each ID with the Waggle Config page and show
     any that is missing there or differs, so the user knows the file pointed elsewhere.
     If the page cannot be read, keep the file and report WARN.
   - Turso keys: add each env var to the `env` field of `~/.claude/settings.json`
     (create the file if missing; preserve existing keys). Credentials never go to memory
     or instructions.
   - Delete `~/.waggle/config.json` only once every Turso value is written to
     `settings.json` and every Notion ID was compared (a missing or differing one only after
     the user approves the deletion). Delete via Bash: `rm ~/.waggle/config.json`
   - Report: PASS: Migration complete once the file is deleted; otherwise WARN: config.json
     kept, with the reason (page unreadable, or the user kept it over a differing ID)

5. If declined:
   - Report: WARN: Migration skipped. Manual migration recommended.

---

### Check 4: Notion Query Tool (Notion provider only)

**Skip if** `active_provider` is not `"notion"`. If `NOTION_TOKEN` is set in the shell (`[ -n "$NOTION_TOKEN" ]`), report PASS: queries go through the bundled script, which has no shared quota — then still list any uncapped query tool for information, without probing it.

Waggle queries Notion databases with an **uncapped query tool**: a tool whose unqualified name is exactly
`notion-query`, taking Notion API `filter` / `sorts` and paging with `page_size` / `start_cursor`. It is
provided by the Notion Desktop Extension or by a remote MCP connector the organization runs; the server part
of its full name differs per environment (it can be an opaque id such as a UUID), so look for the unqualified
name, not a prefix. Do not count the official Notion connector's `notion-query-data-sources` — it shares one
query quota across the workspace on some plans, which is why waggle uses it only as a last resort.

List every uncapped query tool in the session, then probe each one (see below):

| Condition | Result |
|---|---|
| At least one uncapped query tool passes the probe | PASS: Uncapped Notion query tool available — name each passing tool by the server part of its full name |
| A tool answers the probe but the response has no `has_more` | WARN: This query tool ignores `page_size` — a Notion Desktop Extension older than v0.4.0, or a connector without pagination (name the tool by the server part of its name). Update the Desktop Extension, or use a query connector that paginates, so `ingesting-messages` and large-database queries can paginate. Without this, the Intake Log query can overflow the MCP token cap and stall the run for many minutes. |
| A tool returns an access error — HTTP 403 or a message that the user lacks permission to use it, or HTTP 401 or a message that the login could not be verified or the user should reconnect (judge by meaning; the wording is the connector's own, often in the user's language) | WARN: The Notion query connector declined this user — quote the error verbatim. Ask whoever runs that connector for access (or reconnect it), or install the Notion Desktop Extension. Until then, queries fall back to the official Notion connector and its shared quota. |
| No uncapped query tool is available | WARN: No uncapped Notion query tool. Install the Notion Desktop Extension (v0.4.0+) or connect a remote Notion query connector for paginated, filtered queries. Until then, queries fall back to the official Notion connector and its shared quota (if it is connected). |

Report one row per tool when several are present (e.g. the Desktop Extension and a remote connector); the
check as a whole is PASS when any tool passes.

**Pagination probe**: call each uncapped query tool with `database_id: <intakeLogDatabaseId from the Waggle Config page>` and `page_size: 1`. The Intake Log is guaranteed to exist after the first `ingesting-messages` run and is always small (bounded by Step 4's TTL cleanup), so it is the safest probe target. If `intakeLogDatabaseId` is not yet set in config (first-ever waggle session, before `ingesting-messages` has created the DB), fall back to any other small config-referenced DB you already have an ID for. **Do not probe `tasksDatabaseId`** — on a v0.3.x host the probe itself will fetch the entire Tasks DB and trigger the very overflow this check is meant to detect.

Inspect the response:

- Response object contains a `has_more` key → the tool honors `page_size`. PASS.
- Response object does not contain `has_more` (only `results`) → the tool ignored `page_size` and aggregated everything → a Desktop Extension older than v0.4.0, or a connector without pagination. WARN.
- The call returns an access error → WARN as in the table above.

---

## Step 2: Report

Output a markdown report summarizing all check results:

```
## Waggle Health Check Report

| Check | Result | Details |
|---|---|---|
| Scheduled Task Remnant | PASS/FAIL | ... |
| Custom Instructions | INFO/PASS/WARN | ... |
| config.json Migration | PASS/WARN | ... |
| Notion Query Tool | PASS/WARN | ... |
```

If any checks resulted in FAIL or WARN, summarize the required actions at the end of the report.
