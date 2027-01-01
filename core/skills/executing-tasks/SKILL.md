---
name: executing-tasks
description: >
  Orchestrates autonomous task execution in the current session, in subagents,
  or in separate agent sessions. Fetches ready tasks, validates working directories,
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

You orchestrate the execution of tasks. Tasks can be executed one at a time in the current session, or in parallel by whichever method this session can use right now (subagents, or separate agent sessions started by a tool this session has). Waggle names no particular tool for running or watching work: it states what must hold, and you pick the means this session offers.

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

## Claiming a Task

Every method claims a task the same way (the `waggle-protocol` skill, § Execution Claim and Lease):

1. Make a fresh claim id for this task in the shell (for example
   `od -An -N8 -tx1 /dev/urandom | tr -d ' \n'`), before building its dispatch prompt — the prompt
   carries it. One id per task per claim; never reuse one.
2. Re-read the task right before writing. Claim it only if it is still claimable: `Ready`, or `In
   Progress` with a `Lease Until` that has passed. Otherwise (someone claimed or renewed it while the user
   was choosing) drop it from this run and say so.
3. Write, in one provider update: Status → "In Progress", Dispatched At → now, Claimed By → the claim id,
   Lease Until → the planned start (now, unless the method starts the work later) + 4 hours, and the
   Quality Verdict carried forward (see Atomic promotion above).
4. Read the task back. If `Claimed By` is not this claim id, another session claimed it: drop the task
   from this run and say so. Do not start it.

**Holding the claim** means the task is still `In Progress` **and** its `Claimed By` is still the claim
id. A task the user moved to another status (Blocked, Cancelled, Backlog) is no longer held, even with a
matching id.

**Before starting the work and before writing a result**, whoever does it (this session, or a separate
session from its dispatch prompt) reads the task back and checks that it still holds the claim. If not,
the task was taken over or changed by someone else: do not start, do not write a status or Agent
Output; report what was done instead.

**Ending the claim.** The write that sets the next status (In Review, Done, Blocked) also empties
`Claimed By` and `Lease Until`, so a task that later re-enters In Progress some other way (a parent
reopened by a subtask, a hand edit) carries no old lease that could look lapsed.

**Renew while working.** If the work is still going and `Lease Until` is less than an hour away, write a
new `Lease Until` (now + 4 hours) — only while holding the claim.

**Without lease fields.** If the provider has no `Claimed By` / `Lease Until` and its repair did not add
them, claim as before 6.2.0: write Status, Dispatched At and the Quality Verdict only, skip the claim id,
the read-back, the renewals and the holding checks, and leave the `## Claim` section out of the dispatch
prompt. Say once that this run's claims carry no lease.

## Before the Work Starts

Whoever does the work (this session, a subagent, or a separate session) is the first to act on the task's text.
Before starting, read the whole task and what it points to, and see whether it tells you what the work is for, what
counts as done, and how to check that.

- **It does** → start. Small open choices (wording, naming, order, which of two equal ways) are yours: decide, and say
  in Agent Output what you assumed. Never stop for them.
- **It cannot be done as written** → a fact, a file or a decision that the result depends on is missing. Look first
  where the task points. If it is not there and a guess could be wrong without anyone noticing, do not guess and do not
  deliver a placeholder:
  - The user is here in this conversation → ask them, and go on with the answer.
  - Nobody can answer now → set the task to "Blocked", with an Error Message that says what is missing and who can
    answer it (the Issuer, unless the task names someone else).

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
2. Query In Progress tasks using the same query path:
   - Filter: Status = "In Progress" AND Executor is an agent executor AND Assignee = `current_user.id`
   - **Lease passed** (`Lease Until` set and earlier than now): the claim lapsed, so the work stopped
     somewhere without a result. List these as "lease expired" and offer `[Take over / Leave it]`. A task
     taken over goes through the same checks and claim as a Ready one (with a new claim id).
   - **Lease running** or **no `Lease Until`**: do not offer them. Display their count to the user as
     context (not a hard block), and list the ones with no `Lease Until` by title. A task with no
     `Lease Until` is never taken over automatically. When the user says that the agent of one of these has stopped,
     the `managing-tasks` skill gives the task back.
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
| Subagent parallel execution | the subagent tool is available | Run several tasks at once as subagents of this session; this session records their results |
| Separate session parallel execution | this session has a tool that starts another agent session from a prompt exactly once (now or at a set time — not a repeating trigger), and the started session can reach the task's folder and write its result to the task store | Hand each task to its own session; each session records its own result |

Whatever the method, these hold:

- **Claim before start.** A task is In Progress before anything runs it.
- **Every task ends with a result on it.** Agent Output and the next Status, or Error Message
  and Blocked — never a task left In Progress with nothing recorded.
- **Watching is the user's call.** If the user asks to watch the work as it runs, choose a means
  this session offers that lets them see it, and say what it is. Do not open windows, terminals
  or other programs on the user's machine that they did not ask for.

### When "One at a time" is selected

1. Let the user choose which task to execute
2. Check that it can be done as written (see Before the Work Starts). Ask the user now, before claiming, for
   anything that is missing
3. Claim it (see Claiming a Task). If something is missing and nobody can answer, set it to "Blocked" under this claim
   and stop here
4. Execute within the current session:
   - If Working Directory is set: `cd <Working Directory>`
   - If Branch is set: `git checkout <branch> || git checkout -b <branch>`
   - Perform work based on the task's Description, Acceptance Criteria, and Execution Plan
   - Renew the lease while the work runs (see Claiming a Task)
   - On completion: read the task back (see Claiming a Task), then record results in Agent Output, update Status to "In Review" or "Done" based on Requires Review
   - On error: read the task back, then record error details in Error Message, update Status to "Blocked"

### When "Subagent parallel execution" is selected

Load `subagent-parallel.md` (this directory) and follow Steps 1–6.

### When "Separate session parallel execution" is selected

Load `separate-session-parallel.md` (this directory) and follow Steps 1–6.

## Dispatch Prompt Template

See `dispatch-prompt.md` in this directory.

### Dynamic On Completion Block Injection

When generating the dispatch prompt for each task, replace the `<ON_COMPLETION_BLOCK>` placeholder with the active provider's On Completion Template:

1. Read the "On Completion Template" section from the provider SKILL.md (already loaded in conversation context)
2. Replace placeholders in the template with actual values:
   - `<task_id>` → the actual task page ID / row ID
   - `<db_path>` → the actual database path (SQL-based providers such as Turso)
   - Provider-specific script paths (e.g. Turso's exec helper) are the provider's responsibility: the provider's On Completion Template documents any `${CLAUDE_SKILL_DIR}` substitutions the dispatcher must resolve. To obtain each absolute path, run the **printing** variant of the resolver — the one that ends in `printf '%s\n' "$SKILL_DIR/$SCRIPT"` rather than in an invocation — and capture its stdout. The `provider-contract` skill defines it under § Resolving the Skill Directory. Do not run the ordinary resolver block for this: it ends by executing the script, and its shell variables are gone once that Bash call exits, so there is nothing left to read the path out of. If it exits non-zero, the path is unresolved — do not emit a template.
3. Inject the rendered block into the dispatch prompt, replacing `<ON_COMPLETION_BLOCK>`
4. **All paths MUST be absolute** — no `${CLAUDE_SKILL_DIR}`, no `${CLAUDE_PLUGIN_ROOT}`, and no `$SKILL_DIR` or `$SCRIPT` reference should remain in the final dispatch prompt. `$SKILL_DIR` is a shell variable of the *dispatcher's* resolver block; a dispatched agent runs in its own session where that variable is unset, so leaving it in silently expands to an empty path.
5. **Assert it.** Before dispatching, scan the part waggle itself generates — the rendered On Completion block — for surviving **shell variable references**: `$SKILL_DIR` / `${SKILL_DIR}`, `$SCRIPT` / `${SCRIPT}`, `$CLAUDE_SKILL_DIR` / `${CLAUDE_SKILL_DIR}`, `$CLAUDE_PLUGIN_ROOT` / `${CLAUDE_PLUGIN_ROOT}`. If any survives, the substitution in step 2 was incomplete — fix it rather than dispatching, because a dispatched agent runs in its own session where all of them are unset.

   Match the variable *reference* forms above, not the bare words. `SCRIPT` and `SKILL_DIR` are ordinary identifiers that can legitimately appear in a task's description, acceptance criteria, or quoted code, and a bare-word scan would refuse to dispatch a perfectly valid task. For the same reason, scope the scan to the generated block rather than the whole prompt — user-authored task content is not waggle's substitution to police.

   **Precondition: a resolved path only travels where the filesystem does.** Substituting the resolved absolute path is correct when the dispatching and receiving agent share a filesystem — a subagent, or another session that runs on the same machine. It is **not** correct when the receiving agent runs in another session with its own filesystem (a session started in another container, for one: the resolved path is scoped to *this* session). Unless you know the receiving session shares this filesystem, treat it as not sharing it. Injecting it there would produce a completion command that silently fails, leaving the task stuck In Progress with no error recorded.

   So when the receiving agent may not share this session's filesystem, do not dispatch a script-based completion instruction. Either use a provider whose completion path is MCP-based (an MCP tool needs no path and is available to the receiving agent directly), or have the receiving agent invoke the provider skill itself and follow its documented recipe — which resolves the directory in *its own* session, where the answer is valid. Subagent dispatch sidesteps this entirely: subagents never write to the data source (see `subagent-parallel.md`).

## Fallback: Sequential Execution

If launching a subagent fails, or a separate session clearly failed to start (the tool says no session was started or scheduled), keep the claim and execute that task one at a time within the current session (same flow as "One at a time"). If the session was to start at a later time the user chose, ask before running it now; if they decline, set it back to Ready and empty `Claimed By` and `Lease Until`. If the outcome of a session start is unclear (a timeout, an ambiguous answer), do not run the task here — a session may already be running it. Leave it In Progress and tell the user which task needs checking.

## Safety

- Default: single task in current session
- Parallel execution is opt-in, and only methods whose check passes are offered
- Never start an agent with its permission checks turned off
- Display In Progress count to the user; parallel execution count is chosen interactively
- Subagents: Order strictly: generate prompts → claim in data source → launch subagents
- Separate sessions: Order strictly: generate prompts → confirm the start time (if the tool takes one) → claim in data source → ask the tool to start the sessions
- Write Session Reference only after the subagent or session start succeeds (no speculative writes)
- A task whose Working Directory this session cannot reach is never dispatched from here and never marked Blocked for that reason
