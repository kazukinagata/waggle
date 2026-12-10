---
name: executing-tasks
description: >
  Orchestrates autonomous task execution via current session, tmux parallel,
  Scheduled Tasks, or subagents. Fetches ready tasks, validates working directories,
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

You orchestrate the execution of tasks. Tasks can be executed one at a time in the current session, or in parallel by whichever method this session can use right now (tmux panes, Scheduled Tasks, or subagents).

This skill never asks which runtime it is in. Which tasks it picks up and which parallel methods it offers are decided by checking, right before each step, whether the folder or tool that step needs is available (see the `provider-contract` skill, § Choosing by Capability, Not by Environment).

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
   - Filter: Status = "Ready" AND Executor is an agent executor AND Assignee = `current_user.id`.
     An agent executor is `ai`, or one of the runtime names stored before waggle 6.0.0
     (`cli`, `claude-code`, `claude-desktop`, `cowork`), which are read as `ai`. Use the
     provider's query for agent tasks, which matches all five values.
   - Post-process: Blocked By is empty or all Blocked By tasks are Done (cannot be filtered server-side)
2. Count In Progress tasks using the same query path:
   - Filter: Status = "In Progress" AND Executor is an agent executor AND Assignee = `current_user.id`
   - If any In Progress tasks exist, display count to the user as context (not a hard block)
3. Sort by Priority (Urgent > High > Medium > Low), then Due Date ascending

### Phase 2: Keep the Tasks This Session Can Reach

Executor says only that an agent may do the task. Whether *this* session can do it depends on
its Working Directory, checked now:

- **Empty Working Directory** → the task needs no particular folder. Keep it.
- **Working Directory set** → check it from the shell: `test -d "<Working Directory>"`.
  - Exists → keep it.
  - Missing → this session cannot reach that folder (it may be on another computer, or not
    connected to this session). Do not offer the task for dispatch here and do not change it.
    List these tasks separately in the task display as "not reachable from here: <path>",
    and offer: "[Enter a path that exists here / Leave it]". If the user gives a new path,
    update the task and check again.

Never mark an unreachable task Blocked: another session that can reach the folder may pick it up.

**Auto-Acknowledge** (only the tasks kept above): for each kept task where `Acknowledged At`
exists in the schema and is null, update it to the current ISO 8601 timestamp (silent, no user
prompt). Unreachable tasks are not touched.

### Dispatch Readiness Check (hard gate)

For each task that passed Working Directory validation, invoke the `validating-fields` skill to check that all required fields are in place for the `In Progress` transition. Pass the task data and target status `"In Progress"` to the skill; it will construct the canonical JSON, run its validator, and return `{valid, errors, warnings}`.

Parse the result:
- If `valid: false`: present each error to the user and ask them to fill the gaps. After filling, update the task and invoke `validating-fields` again.
- If `valid: true` with warnings: present warnings but proceed with dispatch.

Only dispatch when validation passes (`valid: true`).

#### Quality Verdict cache check (v2.8.0+, cache-only)

After the Rubric gate passes, invoke the `reviewing-quality` skill in **cache-only** mode for each task. Dispatch is a hot path — live Reviewer invocation is **forbidden** here per the protocol Quality Spec.

The skill reads the task's `Quality Verdict` cache and returns one of:

- `PASS` → dispatch continues without further prompt. When it comes back with `perspective_current: false`, it is a PASS produced under a previous review perspective with the spec unchanged: dispatch it, and mark it "PASS (previous review perspective)" in the task list. Do not re-review it here.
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

Ask the user to choose an execution method. Offer "One at a time" always, and each parallel
method only when its check passes right now:

| Option | Offer when | Description |
|--------|------------|-------------|
| One at a time (Recommended) | always | Select one task and execute in the current session |
| tmux parallel execution | `command -v tmux` and `command -v claude` succeed **and** the shell is inside a tmux session (`$TMUX` set) or attached to the user's own terminal (`$TERM_PROGRAM` set) | Execute multiple tasks simultaneously in tmux panes the user can watch |
| Scheduled Task parallel creation | a scheduled-task creation tool (`create_scheduled_task`) is available | Register each task as a one-time Scheduled Task (fireAt) for parallel execution |
| Subagent parallel execution | the subagent tool is available | Run several tasks at once as subagents of this session; this session records their results |

Run the shell checks in one Bash call, for example
`command -v tmux >/dev/null && command -v claude >/dev/null && { [ -n "${TMUX:-}" ] || [ -n "${TERM_PROGRAM:-}" ]; } && echo tmux-ok`.
tmux merely being installed is not enough: in a sandbox or a remote container the panes
would be invisible to the user (see the `provider-contract` skill's runtime notes).

### When "One at a time" is selected

1. Let the user choose which task to execute
2. Claim: Status → "In Progress", Dispatched At → now
3. Execute within the current session:
   - If Working Directory is set: `cd <Working Directory>`
   - If Branch is set: `git checkout <branch> || git checkout -b <branch>`
   - Perform work based on the task's Description, Acceptance Criteria, and Execution Plan
   - On completion: record results in Agent Output, update Status to "In Review" or "Done" based on Requires Review
   - On error: record error details in Error Message, update Status to "Blocked"

### When "tmux parallel execution" is selected

1. Ask the user to choose a permission mode:
   - plan (Recommended)
   - default
   - acceptEdits
   - bypassPermissions
2. Load `tmux-parallel.md` (this directory) and follow Phases 3–6.

### When "Scheduled Task parallel creation" is selected

Load `desktop-parallel.md` (this directory) and follow Steps 1–6.

### When "Subagent parallel execution" is selected

Load `subagent-parallel.md` (this directory) and follow Steps 1–6.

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

   **Precondition: a resolved path only travels where the filesystem does.** Substituting the resolved absolute path is correct when the dispatching and receiving agent share a filesystem — a tmux pane, a subagent, or a Scheduled Task that runs on the same machine. It is **not** correct when the receiving agent runs in another session with its own filesystem (a Cowork Scheduled Task is one: the resolved path lives under `/sessions/<session>/mnt/...`, scoped to *this* session). Injecting it there would produce a completion command that silently fails, leaving the task stuck In Progress with no error recorded.

   So when the receiving agent may not share this session's filesystem, do not dispatch a script-based completion instruction. Either use a provider whose completion path is MCP-based (an MCP tool needs no path and is available to the receiving agent directly), or have the receiving agent invoke the provider skill itself and follow its documented recipe — which resolves the directory in *its own* session, where the answer is valid. Subagent dispatch sidesteps this entirely: subagents never write to the data source (see `subagent-parallel.md`).

## Fallback: Sequential Execution

**tmux:** If launching tmux panes fails, fall back to sequential execution via the subagent tool when it is available, otherwise one at a time in the current session:

For each task:
1. Set Status → "In Progress", Dispatched At → now
2. Spawn the `task-agent` agent using the subagent tool with the assembled dispatch prompt
3. Record any returned session reference in `Session Reference`
4. On success: write result to `Agent Output`, transition Status per `Requires Review`
5. On failure: write error to `Error Message`, set Status → "Blocked"

**Scheduled Tasks / subagents:** If creating a Scheduled Task or launching a subagent fails, fall back to executing one at a time within the current session (same flow as "One at a time").

## Safety

- Default: single task in current session
- Parallel execution is opt-in, and only methods whose check passes are offered
- Default permission mode for tmux agents: plan
- Never use `--dangerously-skip-permissions`
- Display In Progress count to the user; parallel execution count is chosen interactively
- tmux: Order strictly: generate files → claim in data source → launch tmux
- Scheduled Tasks: Order strictly: generate prompts → confirm fireAt time → claim in data source → create Scheduled Tasks
- Subagents: Order strictly: generate prompts → claim in data source → launch subagents
- Write Session Reference only after pane/task/subagent creation succeeds (no speculative writes)
- A task whose Working Directory this session cannot reach is never dispatched from here and never marked Blocked for that reason
