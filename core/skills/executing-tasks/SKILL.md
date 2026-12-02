---
name: executing-tasks
description: >
  Orchestrates autonomous task execution via current session, tmux parallel,
  or Scheduled Tasks. Fetches ready tasks, validates working directories,
  and dispatches to the chosen execution mode. Use this skill whenever the
  user wants to do, run, process, start, dispatch, or launch tasks — including
  parallel execution, batch processing, or working on the next ready task.
  Explicit execution requests that name a task ID or title (e.g.
  "execute the X task", "run task ID …") enter through this skill so the
  Ready-state transition runs through the standard quality gate.
  Triggers on: "do the next task", "process tasks", "execute tasks",
  "ready tasks", "run tasks", "start tasks", "dispatch", "launch tasks",
  "work on next task", "parallel execution", "batch process".
user-invocable: true
---

# Waggle — Task Execution

You orchestrate the execution of tasks. Tasks can be executed one at a time in the current session, or in parallel (tmux panes in Terminal CLI / Scheduled Tasks in Claude Desktop and Cowork).

## Output Discipline

This skill runs as a multi-step pipeline, but the user only needs its outcomes. Do not
narrate step transitions ("Now I'll...", "X done, next Y") and do not relay protocol
internals — provider detection, config/schema checks, cache state, validation plumbing,
view-server pushes. Surfacing them buries what actually matters.

Emit user-facing text only when it changes something for the user:

- a prompt or confirmation that needs their input
- an error or a warning
- an intermediate result that changes the outcome (e.g., a non-PASS quality verdict and
  the gaps behind it — it explains why a task lands at a different status than expected)
- the final result summary

## Session Bootstrap

Invoke the `bootstrap-session` skill to establish the active provider and current user.
Skip if `active_provider` and `current_user` are already set in this conversation.

## Schema Validation

After loading the provider SKILL.md and config, verify Core fields exist in the Tasks data source (same check as managing-tasks). Required Core fields (15): `Title`, `Description`, `Acceptance Criteria`, `Status`, `Blocked By`, `Priority`, `Executor`, `Requires Review`, `Execution Plan`, `Working Directory`, `Session Reference`, `Dispatched At`, `Agent Output`, `Error Message`, `Issuer`.

If any Core field is missing, follow the active provider SKILL.md's instructions for handling missing fields (auto-repair or stop, as defined per provider).

Before dispatching, also run the active provider SKILL.md's relation direction check for `Parent Task` and `Blocked By` when it defines one, even if session bootstrap was skipped, and honor its result: when it says writes and dispatch stop (a relation that writes links in both directions, or a check that could not run), do not dispatch. A result already failed earlier in the session holds until the provider's rule clears it.

## Execution Flow

### Subtask Independence

Subtasks are eligible for execution regardless of their parent task's status. The `parentTask` field does not affect dispatch readiness. After a subtask completes and its Status is updated, the status cascading logic (defined in managing-tasks) must be triggered to check whether the parent should auto-transition.

### Phase 1: Fetch & Concurrency Check

1. Query Ready tasks using the active provider's "Querying Tasks" section:
   - **Auto-Acknowledge**: After fetching, for each task where `Acknowledged At` exists in the schema and is null, update it to the current ISO 8601 timestamp (silent, no user prompt).
   - Filter: Status = "Ready" AND Executor in (eligible executor types) AND Assignee = `current_user.id`
     - `execution_environment = "cli"` → Executor in ("cli", "claude-desktop", "cowork")
     - `execution_environment = "claude-desktop"` → Executor in ("cli", "claude-desktop", "cowork")
     - `execution_environment = "cowork"` → Executor = "cowork"
   - CLI and Claude Desktop have full local capabilities, so they can process tasks for any AI executor type. Cowork runs in a constrained VM and can only process its own tasks.
   - Post-process: Blocked By is empty or all Blocked By tasks are Done (cannot be filtered server-side)
2. Count In Progress tasks using the same query path:
   - Filter: Status = "In Progress" AND Executor in (eligible executor types) AND Assignee = `current_user.id`
   - If any In Progress tasks exist, display count to the user as context (not a hard block)
3. Sort by Priority (Urgent > High > Medium > Low), then Due Date ascending

### Phase 2: Validate & Choose Execution Mode

For each fetched task:
- **CLI / Claude Desktop**: Verify Working Directory exists: `test -d "$WORKING_DIR"`
  - If not found: ask "Directory not found at '{path}'. [Enter correct path / Skip this task]"
    - If user provides a new path: update the task and re-validate
    - If user skips: exclude the task from dispatch (do NOT auto-block)
- **Cowork**: Skip filesystem validation (workspace-relative paths cannot be checked with `test -d`). Only verify the field is non-empty.

### Dispatch Readiness Check (hard gate)

For each task that passed Working Directory validation, invoke the `validating-fields` skill to check that all required fields are in place for the `In Progress` transition. Pass the task data and target status `"In Progress"` to the skill; it will construct the canonical JSON, run its validator, and return `{valid, errors, warnings}`.

Parse the result:
- If `valid: false`: present each error to the user and ask them to fill the gaps via AskUserQuestion. After filling, update the task and invoke `validating-fields` again.
- If `valid: true` with warnings: present warnings but proceed with dispatch.

Only dispatch when validation passes (`valid: true`).

#### Quality Verdict cache check (v2.8.0+, cache-only)

After the Rubric gate passes, invoke the `reviewing-quality` skill in **cache-only** mode for each task. Dispatch is a hot path — live Reviewer invocation is **forbidden** here per the protocol Quality Spec.

The skill reads the task's `Quality Verdict` cache and returns one of:

- `PASS` → dispatch continues without further prompt.
- `NEEDS_REFINEMENT` or `REJECT` → surface the cached gaps and suggested fixes, then ask the user `[Refine via /planning-tasks] [Dispatch anyway]`. On "Dispatch anyway", proceed; on "Refine", remove the task from this dispatch batch.
- `UNREVIEWED` (cache miss — never reviewed; legacy or Notion-UI-edited task) → the task carries no verdict and the `In Progress` promotion below cannot be written without one. Route the user to `[Refine via /planning-tasks]` (which writes a real verdict) or rely on the `running-daily-tasks` Step 2.6 catch-net; do not offer a verdict-less "Dispatch anyway". (Worthiness:* tagged tasks do **not** return `UNREVIEWED` here — `reviewing-quality` returns a worthiness-skip `PASS` with a `verdict_string`, so they dispatch without a prompt.)

**Atomic promotion (required).** The provider write that sets `Status = In Progress` **must carry the task's existing verdict forward** — include the `Quality Verdict` property set to the `verdict_string` returned by the cache-only check, in the same update_properties payload. A write that promotes the task to `In Progress` (a Ready+ status) without a valid verdict is rejected before it reaches the provider. The verdict already exists on the page from the Ready promotion, so this is a one-line carry-forward, not a re-review.

The override path for verdict *quality* is always available; the dispatch gate is advisory on PASS-vs-NEEDS_REFINEMENT, but the presence of *some* valid verdict is enforced by the provider guard. Catch-net for bypass cases is `running-daily-tasks` Step 2.6 (which DOES invoke live Reviewer) and `monitoring-tasks --deep`.

Display the validated task(s) with a "Ready for dispatch" confirmation:

Display the task list:

```
Executable tasks:
1. [Urgent] Feature Login   → /home/user/project-a
2. [High]   API Tests       → /home/user/project-b  (branch: feature/api)
3. [Medium] Fix Bug #42     → /home/user/project-c
```

Use AskUserQuestion to choose execution method:

**Terminal CLI (`execution_environment = "cli"`):**

| Option | Description |
|--------|-------------|
| One at a time (Recommended) | Select one task and execute in the current session |
| tmux parallel execution | Execute multiple tasks simultaneously in tmux panes |

**Claude Desktop (`execution_environment = "claude-desktop"`):**

| Option | Description |
|--------|-------------|
| One at a time (Recommended) | Select one task and execute in the current session |
| Scheduled Task parallel creation | Register each task as a one-time Scheduled Task (fireAt) for parallel execution |

**Cowork (`execution_environment = "cowork"`):**

| Option | Description |
|--------|-------------|
| One at a time (Recommended) | Select one task and execute in the current session |
| Scheduled Task parallel creation | Register each task as a one-time Scheduled Task (fireAt) for parallel execution |

### When "One at a time" is selected

1. Use AskUserQuestion to let the user choose which task to execute
2. Claim: Status → "In Progress", Dispatched At → now
3. Execute within the current session:
   - `cd <Working Directory>`
   - If Branch is set: `git checkout <branch> || git checkout -b <branch>`
   - Perform work based on the task's Description, Acceptance Criteria, and Execution Plan
   - On completion: record results in Agent Output, update Status to "In Review" or "Done" based on Requires Review
   - On error: record error details in Error Message, update Status to "Blocked"

### When "tmux parallel execution" is selected (Terminal CLI only)

1. Use AskUserQuestion to choose permission mode:
   - plan (Recommended)
   - default
   - acceptEdits
   - bypassPermissions
2. Load `tmux-parallel.md` (this directory) and follow Phases 3–6.

### When "Scheduled Task parallel creation" is selected (Claude Desktop / Cowork)

Load `desktop-parallel.md` (this directory) and follow Steps 1–6.

## Dispatch Prompt Template

See `dispatch-prompt.md` in this directory.

### Dynamic On Completion Block Injection

When generating the dispatch prompt for each task, replace the `<ON_COMPLETION_BLOCK>` placeholder with the active provider's On Completion Template:

1. Read the "On Completion Template" section from the provider SKILL.md (already loaded in conversation context)
2. Replace placeholders in the template with actual values:
   - `<task_id>` → the actual task page ID / row ID
   - `<db_path>` → the actual database path (SQLite/Turso providers)
   - Provider-specific script paths (e.g. Turso's exec helper) are the provider's responsibility: the provider's On Completion Template documents any `${CLAUDE_SKILL_DIR}` substitutions the dispatcher must resolve. To obtain each absolute path, run the **printing** variant of the resolver — the one that ends in `printf '%s\n' "$SKILL_DIR/$SCRIPT"` rather than in an invocation — and capture its stdout. The `provider-contract` skill defines it under § Resolving the Skill Directory. Do not run the ordinary resolver block for this: it ends by executing the script, and its shell variables are gone once that Bash call exits, so there is nothing left to read the path out of. If it exits non-zero, the path is unresolved — do not emit a template.
3. Inject the rendered block into the dispatch prompt, replacing `<ON_COMPLETION_BLOCK>`
4. **All paths MUST be absolute** — no `${CLAUDE_SKILL_DIR}`, no `${CLAUDE_PLUGIN_ROOT}`, and no `$SKILL_DIR` or `$SCRIPT` reference should remain in the final dispatch prompt. `$SKILL_DIR` is a shell variable of the *dispatcher's* resolver block; a dispatched agent runs in its own session where that variable is unset, so leaving it in silently expands to an empty path.
5. **Assert it.** Before dispatching, scan the parts waggle itself generates — the rendered On Completion block and any generated launcher script — for surviving **shell variable references**: `$SKILL_DIR` / `${SKILL_DIR}`, `$SCRIPT` / `${SCRIPT}`, `$CLAUDE_SKILL_DIR` / `${CLAUDE_SKILL_DIR}`, `$CLAUDE_PLUGIN_ROOT` / `${CLAUDE_PLUGIN_ROOT}`. If any survives, the substitution in step 2 was incomplete — fix it rather than dispatching, because a dispatched agent runs in its own session where all of them are unset.

   Match the variable *reference* forms above, not the bare words. `SCRIPT` and `SKILL_DIR` are ordinary identifiers that can legitimately appear in a task's description, acceptance criteria, or quoted code, and a bare-word scan would refuse to dispatch a perfectly valid task. For the same reason, scope the scan to the generated block and launcher rather than the whole prompt — user-authored task content is not waggle's substitution to police.

   **Precondition: a resolved path only travels where the filesystem does.** Substituting the resolved absolute path is correct when the dispatching and receiving agent share a filesystem — a tmux pane, a subagent, or a Claude Desktop Scheduled Task on the same machine. It is **not** correct across Cowork sessions: the resolved path there lives under `/sessions/<session>/mnt/...`, which is scoped to *this* session, so a receiving session cannot open it. Injecting it would produce a completion command that silently fails, leaving the task stuck In Progress with no error recorded.

   So on Cowork, do not dispatch a script-based completion instruction to another session. Either use a provider whose completion path is MCP-based (an MCP tool needs no path and is available to the receiving agent directly), or have the receiving agent invoke the provider skill itself and follow its documented recipe — which resolves the directory in *its own* session, where the answer is valid.

   No current configuration hits this: the only Cowork-supported provider completes through MCP tools with no script path, and both script-using providers are unsupported on Cowork. Stated here so that changing either of those facts does not silently reintroduce the failure.

## Fallback: Sequential Execution

**Terminal CLI:** If tmux is unavailable, fall back to sequential execution via the Agent tool:

For each task:
1. Set Status → "In Progress", Dispatched At → now
2. Spawn the `task-agent` agent using the Agent tool with the assembled dispatch prompt
3. Record any returned session reference in `Session Reference`
4. On success: write result to `Agent Output`, transition Status per `Requires Review`
5. On failure: write error to `Error Message`, set Status → "Blocked"

**Claude Desktop / Cowork:** If Scheduled Task creation fails, fall back to executing one at a time within the current session (same flow as "One at a time").

## Safety

- Default: single task in current session
- Parallel execution is opt-in via AskUserQuestion (tmux in Terminal CLI, Scheduled Tasks in Claude Desktop / Cowork)
- Default permission mode for tmux agents: plan
- Never use `--dangerously-skip-permissions`
- Display In Progress count to the user; parallel execution count is chosen interactively
- Terminal CLI: Order strictly: generate files → claim in data source → launch tmux
- Claude Desktop / Cowork: Order strictly: generate prompts → confirm fireAt time → claim in data source → create Scheduled Tasks
- Write Session Reference only after pane/task creation succeeds (no speculative writes)
- On tmux unavailable (Terminal CLI): error message + fallback to sequential Agent tool execution
- On Scheduled Task creation failure (Claude Desktop / Cowork): fallback to sequential in-session execution
