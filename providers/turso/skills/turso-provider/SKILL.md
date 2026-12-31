---
name: turso-provider
description: Turso-specific implementation for waggle. Loaded by detecting-provider when active_provider is turso.
user-invocable: false
---

# Waggle — Turso Provider

This file contains all Turso-specific implementation details for waggle.
Load this file when the active provider is **turso**.

**Silent operation:** This skill runs as an internal step of an invoking skill. Return
results to the invoking flow without user-facing narration — the caller owns all user
communication. Only errors, warnings, and prompts required to proceed may surface directly.

## Config Retrieval

When `detecting-provider` requests config retrieval for the Turso provider:

1. Read environment variables `TURSO_URL` and `TURSO_AUTH_TOKEN` from the shell.
   - If either is missing, instruct the user to set them in the shell's environment (e.g. `~/.claude/settings.json` under the `env` field, or the environment settings of the runtime they use), then run the **setting-up-tasks** skill. Stop.
   - Never suggest putting the token in instructions, memory, or a shared file to get around a shell that does not inherit it — see the `provider-contract` skill's runtime notes.

2. Set the following as the `headless_config` session variable:
   - `tursoUrl` — value of `TURSO_URL`
   - `tursoAuthToken` — value of `TURSO_AUTH_TOKEN`
   - `teamsDatabaseExists` (optional)
   - `sprintsDatabaseExists` (optional)

## Invoking Bundled Scripts

Every shell invocation of a bundled script in this skill begins by checking that the
script is in this skill's directory. `${CLAUDE_SKILL_DIR}` is substituted with that
directory's absolute path when this SKILL.md is loaded. The `provider-contract` skill
defines the canonical resolver; the blocks below are instances of it.

Three rules govern its use, and every recipe in this document already follows them:

- **Resolution and invocation sit in the same Bash call.** Each Bash call is a fresh
  process, so a resolver run earlier does not carry over. Never split a block.
- **`SCRIPT` names the script being invoked.** Copying a block and changing only the
  arguments, not `SCRIPT`, resolves the wrong file.
- **Failure is fail-closed.** If a block reports its script not found, the operation
  did not happen. Report that; never substitute an improvised equivalent (an inline
  `curl` to the Turso HTTP API, a hand-built SQL runner) for a bundled script.

## Schema Validation

After loading config, verify tables exist:

```bash
SCRIPT=scripts/turso-exec.sh; SKILL_DIR="${CLAUDE_SKILL_DIR}"
[ -f "$SKILL_DIR/$SCRIPT" ] || { echo "waggle: $SCRIPT not found in the skill directory. Operation not performed." >&2; exit 1; }
bash "$SKILL_DIR/$SCRIPT" \
  "SELECT name FROM sqlite_master WHERE type IN ('table','trigger') ORDER BY name;"
```

Expected tables: `intake_log`, `sprints`, `task_dependencies`, `tasks`, `teams`.
Expected triggers: `waggle_ready_insert`, `waggle_ready_update`.

If any is missing, run init:
```bash
SCRIPT=scripts/init-db.sh; SKILL_DIR="${CLAUDE_SKILL_DIR}"
[ -f "$SKILL_DIR/$SCRIPT" ] || { echo "waggle: $SCRIPT not found in the skill directory. Operation not performed." >&2; exit 1; }
bash "$SKILL_DIR/$SCRIPT"
```

Also run the init script when a write of Executor `ai` fails with `CHECK constraint failed`:
the `tasks` table predates waggle 6.0.0, whose Executor values are `ai` / `human`. The init
script rebuilds the table with the new allowed values, keeping every row; then retry the write. Run it while no agent is writing tasks: the
rebuild is staged over HTTP, and a write that lands between its copy and its swap is lost.
Write only `ai` or `human` to Executor. The older values (`cli`, `claude-code`,
`claude-desktop`, `cowork`) remain allowed so existing rows stay valid, and are read as `ai`.

Also run init when the `tasks` table predates a column that a later version added. For
Group Anchor (v2.5.0+), probe before the first grouping read or write:

```bash
SCRIPT=scripts/turso-exec.sh; SKILL_DIR="${CLAUDE_SKILL_DIR}"
[ -f "$SKILL_DIR/$SCRIPT" ] || { echo "waggle: $SCRIPT not found in the skill directory. Operation not performed." >&2; exit 1; }
bash "$SKILL_DIR/$SCRIPT" \
  "SELECT COUNT(*) AS c FROM pragma_table_info('tasks') WHERE name='group_anchor_id';" \
  | jq -r '.results[0].response.result.rows[0][0].value'
```

`0` means the column is missing: run init above. It adds the column and reads the column
set again, because an HTTP 200 does not prove the ALTER succeeded. If init exits
non-zero, report that the column could not be added and treat Group Anchor as
unavailable (warn once and skip grouping; other operations continue).

The claim columns `claimed_by` and `lease_until` are added the same way: before the first claim, probe
`name='lease_until'` with the block above, and run init when it returns `0`. Init adds `lease_until` last, so it
also shows an init that stopped between the two.

`init-db.sh` also migrates column additions on an already-initialized database (`CREATE TABLE IF NOT EXISTS` does not alter an existing table). It queries `pragma_table_info('tasks')` and conditionally runs `ALTER TABLE ... ADD COLUMN` for newer columns such as `attachments` (the `Attachments` extended field), so re-running it on any existing DB is safe and a no-op once present.

On a `tasks` table created before waggle 6.0.0, `init-db.sh` also rebuilds the table once so that its Executor check allows `ai`, keeping every column and row. It runs in one transaction, so a failure changes nothing. It refuses, and says what to change by hand, when the table's Executor check was edited by hand or the table has triggers, indexes, or views that waggle did not create.

If only the triggers are missing and init cannot add them (for example the token may not change the schema),
warn once and continue: everything else works without them.

### What the Database Refuses

A write that makes a task `Ready` or `In Progress` while its `description` or `acceptance_criteria` is blank fails
with an error that starts with `waggle: a task needs`, whoever sends it, and nothing is written. Tasks that were
already Ready or In Progress when the triggers were added keep working.

On this error, fill the missing field from what the user said, or ask them, and send the write again. When neither
gives an answer, leave the task in `Backlog`. Never write filler to get past the check: the receiving agent would
work from it.

## CRUD Operations

### Create Task

**Precondition (v2.8.1+):** Before invoking the INSERT below, verify that the session-resolved `current_user.id` is **not** the fallback sentinel `"unknown"`. If it is, halt and surface an error to the caller:

> Cannot create task: current_user.id is "unknown". Configure proper identity resolution before retrying — see the Identity Resolution section below. The simplest fix is to ensure `$USER` is set in the shell environment, or set `WAGGLE_USER_ID` explicitly.

This enforces the protocol's "no anonymous tasks" rule. The Identity Resolution section (below) resolves `id` from `$WAGGLE_USER_ID` → `$USER` → `"unknown"`, so this halt should rarely fire — it catches genuinely unconfigured environments (an unset `$USER` with no override).

```bash
SCRIPT=scripts/turso-exec.sh; SKILL_DIR="${CLAUDE_SKILL_DIR}"
[ -f "$SKILL_DIR/$SCRIPT" ] || { echo "waggle: $SCRIPT not found in the skill directory. Operation not performed." >&2; exit 1; }
bash "$SKILL_DIR/$SCRIPT" - <<'WAGGLE_SQL'
INSERT INTO tasks (title, description, acceptance_criteria, status, priority, executor, requires_review, execution_plan, working_directory, assignee, issuer) VALUES ('<title>', '<description>', '<criteria>', '<status>', '<priority>', '<executor>', <0|1>, '<plan>', '<dir>', '<assignee_json>', '${current_user.id}') RETURNING id;
WAGGLE_SQL
```

The `issuer` column receives `${current_user.id}` directly from the substituted session variable. The caller does NOT pass an explicit Issuer — per the protocol's Issuer Auto-Populate Contract, Issuer is provider-managed.

**IMPORTANT:**
- Send text through `- <<'WAGGLE_SQL'` as shown here, never inside `"..."`: there the shell takes the quotes out of `["anna"]`
  and runs what stands between backticks or in `$(...)`. When a line of the text is just `WAGGLE_SQL`, take another word in both
  places: the text would end there, and the shell would run the rest.
- Escape single quotes in values by doubling them: `'` → `''`.
- Apply the same escape to `${current_user.id}` if the resolved value can contain quotes (it should not — `$USER`-derived strings and email addresses are quote-safe by construction, but defensive escaping is recommended).

### Update Task

```bash
SCRIPT=scripts/turso-exec.sh; SKILL_DIR="${CLAUDE_SKILL_DIR}"
[ -f "$SKILL_DIR/$SCRIPT" ] || { echo "waggle: $SCRIPT not found in the skill directory. Operation not performed." >&2; exit 1; }
bash "$SKILL_DIR/$SCRIPT" - <<'WAGGLE_SQL'
UPDATE tasks SET <field> = '<value>', updated_at = strftime('%Y-%m-%dT%H:%M:%SZ', 'now') WHERE id = '<task_id>' RETURNING id;
WAGGLE_SQL
```

When `<field>` is `status`, add `AND status = '<status you read>' AND claimed_by IS '<claimed_by you read>'` (`NULL` without
quotes when it was null) before `RETURNING`: an agent may have claimed the task since, and the write would end its claim. Empty `rows` in the answer means that nothing was written: read the task again.

`tags`, `assignee`, and `attachments` are stored as JSON-array text. For `attachments`, set a JSON array of file descriptors — this provider does **not** host files (`supportsFileHosting=false`), so each `url` must be an externally-hosted, caller-supplied URL (e.g. `[{"url":"https://files.example.com/spec.pdf","name":"spec.pdf","mime_type":"application/pdf"}]`).

### Claiming a Task

`claimed_by` and `lease_until` hold the execution claim (the `waggle-protocol` skill, § Execution Claim
and Lease). Turso runs each statement atomically, so claim with one conditional UPDATE: the check and the
write cannot be separated by another session, and exactly one of two simultaneous claims succeeds.

Every statement below prints the number of rows it changed. `1` means it took effect. `0` means the
condition no longer held and nothing was written. `statement failed: ...` is a database error, not a
lost claim.

Claim (the claim id is fresh for each claim; for a later start, count the 4 hours from that start):
```bash
SCRIPT=scripts/turso-exec.sh; SKILL_DIR="${CLAUDE_SKILL_DIR}"
[ -f "$SKILL_DIR/$SCRIPT" ] || { echo "waggle: $SCRIPT not found in the skill directory. Operation not performed." >&2; exit 1; }
bash "$SKILL_DIR/$SCRIPT" \
  "UPDATE tasks SET status = 'In Progress', dispatched_at = strftime('%Y-%m-%dT%H:%M:%SZ', 'now'), claimed_by = '<claim_id>', lease_until = strftime('%Y-%m-%dT%H:%M:%SZ', 'now', '+4 hours'), updated_at = strftime('%Y-%m-%dT%H:%M:%SZ', 'now')
 WHERE id = '<task_id>' AND (status = 'Ready' OR (status = 'In Progress' AND datetime(lease_until) < datetime('now')))
   AND NOT EXISTS (SELECT 1 FROM task_dependencies d JOIN tasks b ON b.id = d.blocked_by_id WHERE d.task_id = tasks.id AND b.status IS NOT 'Done')
 RETURNING id;" \
  | jq -e 'if .results[0].type == "ok" then (.results[0].response.result.rows | length) else error("statement failed: \(.results[0].error.message // "unknown")") end'
```

`0`: another session holds the task, or it is no longer Ready, or a blocker is not Done. Do not start it.
If the call's answer was lost, read the task: `claimed_by` equal to this claim id means the claim succeeded.

Renew while the work runs:
```bash
SCRIPT=scripts/turso-exec.sh; SKILL_DIR="${CLAUDE_SKILL_DIR}"
[ -f "$SKILL_DIR/$SCRIPT" ] || { echo "waggle: $SCRIPT not found in the skill directory. Operation not performed." >&2; exit 1; }
bash "$SKILL_DIR/$SCRIPT" \
  "UPDATE tasks SET lease_until = strftime('%Y-%m-%dT%H:%M:%SZ', 'now', '+4 hours'), updated_at = strftime('%Y-%m-%dT%H:%M:%SZ', 'now')
 WHERE id = '<task_id>' AND status = 'In Progress' AND claimed_by = '<claim_id>'
 RETURNING id;" \
  | jq -e 'if .results[0].type == "ok" then (.results[0].response.result.rows | length) else error("statement failed: \(.results[0].error.message // "unknown")") end'
```

Record the result and end the claim (`Done`, or `In Review` when Requires Review is on; for `Blocked`, set
`error_message` instead of `agent_output`):
```bash
SCRIPT=scripts/turso-exec.sh; SKILL_DIR="${CLAUDE_SKILL_DIR}"
[ -f "$SKILL_DIR/$SCRIPT" ] || { echo "waggle: $SCRIPT not found in the skill directory. Operation not performed." >&2; exit 1; }
bash "$SKILL_DIR/$SCRIPT" - <<'WAGGLE_SQL' \
  | jq -e 'if .results[0].type == "ok" then (.results[0].response.result.rows | length) else error("statement failed: \(.results[0].error.message // "unknown")") end'
UPDATE tasks SET agent_output = '<result>', status = '<next_status>', claimed_by = NULL, lease_until = NULL, updated_at = strftime('%Y-%m-%dT%H:%M:%SZ', 'now')
 WHERE id = '<task_id>' AND status = 'In Progress' AND claimed_by = '<claim_id>'
 RETURNING id;
WAGGLE_SQL
```

`0` on a renewal or a result: the claim is no longer held. Write nothing else to the task and report what was done.

Any other status write that moves a task out of `In Progress`, or into it without a claim, also sets
`claimed_by = NULL, lease_until = NULL`.

### Get Task

```bash
SCRIPT=scripts/turso-exec.sh; SKILL_DIR="${CLAUDE_SKILL_DIR}"
[ -f "$SKILL_DIR/$SCRIPT" ] || { echo "waggle: $SCRIPT not found in the skill directory. Operation not performed." >&2; exit 1; }
bash "$SKILL_DIR/$SCRIPT" \
  "SELECT t.*, GROUP_CONCAT(td.blocked_by_id) as blocked_by_ids FROM tasks t LEFT JOIN task_dependencies td ON t.id = td.task_id WHERE t.id = '<task_id>' GROUP BY t.id;"
```

### Delete Task

```bash
SCRIPT=scripts/turso-exec.sh; SKILL_DIR="${CLAUDE_SKILL_DIR}"
[ -f "$SKILL_DIR/$SCRIPT" ] || { echo "waggle: $SCRIPT not found in the skill directory. Operation not performed." >&2; exit 1; }
bash "$SKILL_DIR/$SCRIPT" \
  "DELETE FROM tasks WHERE id = '<task_id>';"
```

### Manage Dependencies (Blocked By)

Add dependency:
```bash
SCRIPT=scripts/turso-exec.sh; SKILL_DIR="${CLAUDE_SKILL_DIR}"
[ -f "$SKILL_DIR/$SCRIPT" ] || { echo "waggle: $SCRIPT not found in the skill directory. Operation not performed." >&2; exit 1; }
bash "$SKILL_DIR/$SCRIPT" \
  "INSERT OR IGNORE INTO task_dependencies (task_id, blocked_by_id) VALUES ('<task_id>', '<blocker_id>');"
```

Remove dependency:
```bash
SCRIPT=scripts/turso-exec.sh; SKILL_DIR="${CLAUDE_SKILL_DIR}"
[ -f "$SKILL_DIR/$SCRIPT" ] || { echo "waggle: $SCRIPT not found in the skill directory. Operation not performed." >&2; exit 1; }
bash "$SKILL_DIR/$SCRIPT" \
  "DELETE FROM task_dependencies WHERE task_id = '<task_id>' AND blocked_by_id = '<blocker_id>';"
```

## Querying Tasks

All task queries go through one script with different arguments. Issue it as a single
Bash call — resolver and invocation together:

```bash
SCRIPT=scripts/query-tasks.sh; SKILL_DIR="${CLAUDE_SKILL_DIR}"
[ -f "$SKILL_DIR/$SCRIPT" ] || { echo "waggle: $SCRIPT not found in the skill directory. Operation not performed." >&2; exit 1; }
bash "$SKILL_DIR/$SCRIPT" "<where_clause>" "<order_clause>"
```

Note: Turso `query-tasks.sh` does NOT take a db_path argument (connection info comes
from env vars). Both arguments are optional; pass `""` for `<where_clause>` when you
only need a sort.

### Filter arguments

Pick the `<where_clause>` from this table and substitute it into the block above. The
resolver lines never change; only the arguments do.

| Purpose | `<where_clause>` |
|---|---|
| All tasks (no filter) | *(omit both arguments)* |
| Ready tasks | `t.status = 'Ready'` |
| Ready agent tasks (Executor `ai`, or a value stored before waggle 6.0.0 and read as `ai`) | `t.status = 'Ready' AND t.executor IN ('ai','cli','claude-code','claude-desktop','cowork')` |
| Assigned to current user | `instr(t.assignee, char(34) || '<user_id>' || char(34)) > 0` |
| Owned by user via Assignee OR Issuer fallback (v2.8.1+) | `(instr(t.assignee, char(34) || '<user_id>' || char(34)) > 0 OR (t.issuer = '<user_id>' AND (t.assignee IS NULL OR t.assignee = '' OR t.assignee = '[]')))` |
| Agent tasks whose lease has passed (reclaimable) | `t.status = 'In Progress' AND t.executor IN ('ai','cli','claude-code','claude-desktop','cowork') AND datetime(t.lease_until) < datetime('now')` |
| In Progress tasks (for concurrency check) | `t.status = 'In Progress' AND instr(t.assignee, char(34) || '<user_id>' || char(34)) > 0` |

`char(34)` is the double quote around each name in `assignee`: with it, `anna` does not also match `anna-k`. The clauses
hold no `"`, so they go between double quotes as they are.

Note that `t.issuer` is a single-value `TEXT` column (not a JSON array), so it uses `=`
for exact match against `<user_id>`. This is the Turso equivalent of the Notion filter
`Issuer.created_by:{contains:<user_id>}`.

### Sort arguments

| Purpose | `<order_clause>` |
|---|---|
| Priority then Due Date | `CASE t.priority WHEN 'Urgent' THEN 1 WHEN 'High' THEN 2 WHEN 'Medium' THEN 3 WHEN 'Low' THEN 4 END ASC, t.due_date ASC` |

#### Hierarchy Queries

Same block, with a `<where_clause>` and a `jq` post-filter:

| Purpose | `<where_clause>` | Pipe through |
|---|---|---|
| Subtasks of a parent | `t.parent_task_id = '<parent_task_id>'` | — |
| Does a task have children? | `t.parent_task_id = '<task_id>'` | `jq '.results \| length'` |
| Is a candidate parent itself a subtask? | `t.id = '<candidate_parent_id>'` | `jq '.results[0].parent_task_id'` |

For the last row: if the result is non-null, the candidate is already a subtask and
cannot be used as a parent (2-level limit).

#### Group Queries (Group Anchor, v2.5.0+)

Same block, with a `<where_clause>` and a `jq` post-filter. Do not pass a row limit:
membership checks must see every row.

| Purpose | `<where_clause>` | Pipe through |
|---|---|---|
| Members of a group | `t.group_anchor_id = '<anchor_task_id>'` | — |
| Does a task have members? | `t.group_anchor_id = '<task_id>'` | `jq '.results \| length'` |
| Shape of a chosen anchor | `t.id = '<anchor_task_id>'` | `jq '.results[0] \| if . == null then {lookup: "missing"} else {lookup: "found", group_anchor_id, parent_task_id, status} end'` |

For the last row: no matching row gives `{lookup: "missing"}` (the anchor does not exist);
a failed query means `lookup: "unavailable"`. A failed
member query means `hasMembers: "unknown"`, never `false`.

#### Writing Group Anchor and Parent Task

The caller validates the intended state first (Group Anchor Validation). Write with a
guarded UPDATE so that a concurrent writer cannot create a chain, a grouped subtask, an
anchor that points elsewhere, or a link to a newly Cancelled anchor between the check and
the write (keeping an existing link to an anchor that became Cancelled is allowed). The single statement
is atomic.

Set Group Anchor:
```bash
SCRIPT=scripts/turso-exec.sh; SKILL_DIR="${CLAUDE_SKILL_DIR}"
[ -f "$SKILL_DIR/$SCRIPT" ] || { echo "waggle: $SCRIPT not found in the skill directory. Operation not performed." >&2; exit 1; }
bash "$SKILL_DIR/$SCRIPT" \
  "UPDATE tasks SET group_anchor_id = '<anchor_id>', updated_at = strftime('%Y-%m-%dT%H:%M:%SZ', 'now')
 WHERE id = '<task_id>' AND '<anchor_id>' <> '<task_id>' AND parent_task_id IS NULL
   AND NOT EXISTS (SELECT 1 FROM tasks m WHERE m.group_anchor_id = '<task_id>')
   AND EXISTS (SELECT 1 FROM tasks a WHERE a.id = '<anchor_id>' AND a.group_anchor_id IS NULL AND a.parent_task_id IS NULL
                AND (a.status IS NOT 'Cancelled' OR tasks.group_anchor_id = a.id))
 RETURNING id;" \
  | jq -e 'if .results[0].type == "ok" then (.results[0].response.result.rows | length) else error("statement failed: \(.results[0].error.message // "unknown")") end'
```

Set Parent Task (the guard keeps an anchor or a grouped task from becoming a subtask). If the
`group_anchor_id` column is absent because the migration failed, no task can be grouped:
set Parent Task with the plain Update Task statement instead:
```bash
SCRIPT=scripts/turso-exec.sh; SKILL_DIR="${CLAUDE_SKILL_DIR}"
[ -f "$SKILL_DIR/$SCRIPT" ] || { echo "waggle: $SCRIPT not found in the skill directory. Operation not performed." >&2; exit 1; }
bash "$SKILL_DIR/$SCRIPT" \
  "UPDATE tasks SET parent_task_id = '<parent_id>', updated_at = strftime('%Y-%m-%dT%H:%M:%SZ', 'now')
 WHERE id = '<task_id>' AND group_anchor_id IS NULL
   AND NOT EXISTS (SELECT 1 FROM tasks m WHERE m.group_anchor_id = '<task_id>')
 RETURNING id;" \
  | jq -e 'if .results[0].type == "ok" then (.results[0].response.result.rows | length) else error("statement failed: \(.results[0].error.message // "unknown")") end'
```

A statement error (non-zero exit, `statement failed: ...`) is a database error: report it
as such, not as a state change. If the output is `0`, no row matched the guard: the state changed after validation and nothing was written. Re-run the
validation with fresh data and report the result; do not retry the same write blindly.

Clear Group Anchor (always allowed):
`UPDATE tasks SET group_anchor_id = NULL, updated_at = strftime('%Y-%m-%dT%H:%M:%SZ', 'now') WHERE id = '<task_id>';`

### Post-Processing

- **Blocked By resolved**: Check that the `blocked_by` array is empty OR query each blocked_by task and confirm all have status = 'Done'.
- **Sort** (if not done in query): Priority — Urgent > High > Medium > Low; then by Due Date (earliest first).

## Task Record Reference

- **Task ID**: the hex string ID from the `id` column
- **Update instruction**: an instruction handed to *another* agent, so it must carry a
  literal absolute path — not `${CLAUDE_SKILL_DIR}`, and not `$SKILL_DIR`. Obtain it by
  running the **printing** variant of the resolver for `scripts/turso-exec.sh` (defined
  in the `provider-contract` skill) and capturing its stdout, then inject that value in
  place of `<absolute_path_to_turso_exec_sh>`:

  ````
  Run:
  bash "<absolute_path_to_turso_exec_sh>" - <<'WAGGLE_SQL'
  UPDATE tasks SET agent_output = '<result>', status = 'Done', claimed_by = NULL, lease_until = NULL, updated_at = strftime('%Y-%m-%dT%H:%M:%SZ', 'now') WHERE id = '<task_id>' AND status = 'In Progress' AND claimed_by = '<claim_id>' RETURNING id;
  WAGGLE_SQL
  ````

  (without the indentation shown here: `WAGGLE_SQL` ends the text only at the start of a line)

  A receiving agent runs in its own session and cannot resolve either variable.

## On Completion Template

The following template is injected into dispatch prompts by `executing-tasks`. Placeholders are resolved at dispatch time; `<claim_id>` is the id the dispatcher claimed the task with. `<absolute_path_to_turso_exec_sh>` is resolved at dispatch generation time to the absolute path of `scripts/turso-exec.sh` **as the dispatched agent's shell will see it** — obtained by running the **printing** variant of the resolver (the one ending in `printf '%s\n' "$SKILL_DIR/$SCRIPT"`, defined in the `provider-contract` skill) and injecting its captured stdout literally. The ordinary block in § Invoking Bundled Scripts ends by executing the script, so it cannot supply the path. Assert that no `${CLAUDE_*}` variable and no `$SKILL_DIR` reference survives into the emitted template.

```
Task ID: <task_id>
Turso exec script: <absolute_path_to_turso_exec_sh>

On completion:
1. Run this, with each ' in the result written as '' and WAGGLE_SQL at the start of its line (another word in both places when a line of the result is just WAGGLE_SQL):
bash "<absolute_path_to_turso_exec_sh>" - <<'WAGGLE_SQL'
UPDATE tasks SET agent_output='<result>', status='Done', claimed_by=NULL, lease_until=NULL, updated_at=strftime('%Y-%m-%dT%H:%M:%SZ','now') WHERE id='<task_id>' AND status='In Progress' AND claimed_by='<claim_id>' RETURNING id;
WAGGLE_SQL
   - If Requires Review = ON: set status to 'In Review' instead of 'Done'
2. On error, in the same way:
bash "<absolute_path_to_turso_exec_sh>" - <<'WAGGLE_SQL'
UPDATE tasks SET error_message='<error>', status='Blocked', claimed_by=NULL, lease_until=NULL, updated_at=strftime('%Y-%m-%dT%H:%M:%SZ','now') WHERE id='<task_id>' AND status='In Progress' AND claimed_by='<claim_id>' RETURNING id;
WAGGLE_SQL
3. The answer carries the task id in "rows" when it was written. Empty "rows" means you no longer hold the claim: write nothing more and report what you did. A result of type "error" is a database error: nothing was written.
```

## Task Field Mapping

How each stored field maps to its key in the flat task JSON that core skills build as
provider-neutral input (e.g. `monitoring-tasks`). Keys follow the `provider-contract` skill's task
schema, with the input aliases `parentTaskId` / `groupAnchorId` for the single-value relations.

| Turso Column | Task JSON Key |
|---|---|
| id | `id` |
| title | `title` |
| description | `description` |
| acceptance_criteria | `acceptanceCriteria` |
| status | `status` |
| blocked_by (via task_dependencies) | `blockedBy` |
| priority | `priority` |
| executor | `executor` |
| requires_review | `requiresReview` (boolean) |
| execution_plan | `executionPlan` |
| working_directory | `workingDirectory` |
| session_reference | `sessionReference` |
| dispatched_at | `dispatchedAt` |
| claimed_by | `claimedBy` |
| lease_until | `leaseUntil` |
| agent_output | `agentOutput` |
| error_message | `errorMessage` |
| context | `context` |
| artifacts | `artifacts` |
| repository | `repository` |
| start_date | `startDate` |
| due_date | `dueDate` |
| tags | `tags` (JSON array) |
| parent_task_id | `parentTaskId` |
| group_anchor_id | `groupAnchorId` (v2.5.0+) |
| project | `project` |
| team | `team` |
| assignee | `assignee` (JSON array) |
| attachments | `attachments` (JSON array of `{url, name, mime_type?, size?}`; `supportsFileHosting=false` — externally-hosted URLs only) |
| issuer | `issuer` — stored as a single user ID string (auto-populated by Create Task template, v2.8.1+); whoever builds the task JSON wraps it as `{ "id": <value>, "name": <value> }` |
| (empty string) | `url` |
| sprint_id | `sprintId` |
| complexity_score | `complexityScore` |
| backlog_order | `backlogOrder` |
| created_at | `createdAt` |

## Identity: Resolve Current User

Turso is remote but has no user system. Identity is derived from the shell environment so that multi-user setups and CI environments produce distinct user IDs.

Resolution order:

1. If `WAGGLE_USER_ID` env var is set and non-empty → use it. This is the override path for shared service accounts, CI runners, or any environment where `$USER` is not meaningful.
2. Else if `$USER` env var is set and non-empty → use it. On Linux / macOS / WSL this gives a per-user shell account name. (v2.8.1+: previously this populated only `name`; now it also populates `id`.)
3. Else → `id` ← `"unknown"`. This sentinel signals "identity is genuinely unresolvable" and triggers the Create Task precondition halt.

Concretely set:
- `id` ← `$WAGGLE_USER_ID` if non-empty, else `$USER` if non-empty, else `"unknown"`
- `name` ← `$USER` env var or `"unknown"`
- `email` ← `null`

**Note (v2.8.1+):** The Create Task precondition halts only when `id == "unknown"`. The literal `"local"` is no longer used as a fallback — using `$USER` directly gives a real identifier on every supported environment.

## Identity: Resolve Team Membership

If teams table has rows:
1. Query the teams table. Resolver and invocation in one Bash call:

   ```bash
   SCRIPT=scripts/turso-exec.sh; SKILL_DIR="${CLAUDE_SKILL_DIR}"
   [ -f "$SKILL_DIR/$SCRIPT" ] || { echo "waggle: $SCRIPT not found in the skill directory. Operation not performed." >&2; exit 1; }
   bash "$SKILL_DIR/$SCRIPT" "SELECT * FROM teams;"
   ```
2. Parse members JSON array for each team
3. Match by name (case-insensitive) against `current_user.name`
4. Set `current_user.teams` and `current_team` per the same logic as other providers

## Identity: List Org Members

Return members from teams table if available, otherwise `org_members: []`.

## Error Handling

| Error Category | Condition | Action |
|---|---|---|
| Connection timeout | HTTP timeout or network error | Retryable — wait 2 seconds, max 3 attempts |
| Auth failure | 401 Unauthorized | Terminal — instruct user to check `tursoAuthToken` in config |
| SQL error | 400 Bad Request with SQL syntax error | Terminal — report the malformed query to user |
