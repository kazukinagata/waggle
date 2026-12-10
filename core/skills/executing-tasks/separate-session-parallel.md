# Separate Session Parallel Flow

Loaded when the user chooses "Separate session parallel execution" in executing-tasks. Offered only
when this session has a tool that starts another agent session from a prompt — now or at a set
time. Which tool that is does not matter; waggle names no particular one. Use the one this session
has.

Each task runs in its own session, and that session writes its own result to the task (the
provider's On Completion Template in its dispatch prompt).

## Guarantees

Whatever tool starts the sessions, keep these:

- **Only tasks the started session can finish.** Hand a task over only when the started session
  can reach its Working Directory (when one is set) and can write its result to the task store —
  for an MCP-based provider, the same connector; for a script-based one, the same database and
  credentials. When you cannot tell, keep the task out of this method and offer it one at a time
  here, saying why. A claimed task whose worker cannot write back stays In Progress with nothing
  recorded.
- **Each task starts once.** Use only a tool that runs the prompt one time (a one-shot start, or a
  trigger that disables itself after it fires). A tool that can only make a repeating trigger does
  not qualify — a second run of the same prompt would redo a task that is already claimed or done.
- **One task per checkout at a time.** Separate sessions on one filesystem would overwrite each
  other's edits and branch switches, and this session cannot tell when a started session has
  finished. So one run hands over at most one task per checkout (Step 3); the others stay Ready
  for a later run. The exception is a session that works in its own fresh checkout.
- **Claim before start.** A task is In Progress before anything is asked to run it, so no other
  session picks it up too. With a later start time, the lease runs from that start time, and the
  started session checks it still holds the claim before doing anything.
- **The prompt stands on its own.** The started session has none of this conversation and may not
  share this session's filesystem. Everything it needs is in the dispatch prompt (see the
  precondition on resolved paths in the executing-tasks skill).
- **Every task ends with a result on it.** The started session writes Agent Output and the next
  Status, or Error Message and Blocked. A task whose start request failed is handled here (Step 4).

## Step 1: Dispatch Prompt Generation

For each task, use the Dispatch Prompt Template (see `dispatch-prompt.md` in this directory) to build the prompt text.

## Step 2: When to Start

If the tool starts sessions at a given time rather than right away, ask the user when the tasks should start:
> "What time should the tasks start? (e.g. 14:30)"

Convert the answer to an ISO 8601 timestamp with the user's timezone offset for today's date (or
tomorrow if the time has already passed). Example: `2026-04-01T14:30:00+09:00`. All tasks share the
same start time. Skip this step when the tool starts sessions right away.

## Step 3: Claim Tasks

Group the chosen tasks by checkout, as `subagent-parallel.md` does, and keep only the first task of
each group, unless the started sessions each work in their own fresh checkout. Do not claim the
others: they stay Ready, so a later run or another session can pick them up, and the report lists
them as waiting for their checkout.

For each task kept, claim it as in the executing-tasks skill's Claiming a Task: a fresh claim id,
one write of Status, Dispatched At, Claimed By, Lease Until and the carried-forward Quality Verdict,
then a read-back. A task whose read-back shows another claim id stays out of this run.

Ask to start only the tasks whose claim was written. A task whose write failed stays out of this
run (say so in the report): starting it while it is still Ready would let another session pick it
up too.

## Step 4: Start the Sessions

For each claimed task, ask the tool to start one session, once, with the task's dispatch prompt
(and the start time from Step 2, if any). Where the tool takes a name or label, use
`<task-title-slug>-<task-id-4char>` (see Slug Generation Rules below), and `Waggle: <task-title>`
for a description.

If a start request clearly failed (the tool says no session was started or scheduled), keep the
claim and run that task in this session, one at a time, as the main flow's fallback does. If the
user chose a later start time in Step 2, ask first whether to run it now; if not, set it back to
Ready and empty Claimed By and Lease Until. If the outcome is unclear (a timeout, an ambiguous answer), do not run the task here: a session may
already be running it. Leave it In Progress and tell the user which task needs checking.

### Slug Generation Rules

To generate `<task-title-slug>` from the task title:

1. Lowercase the text
2. Replace non-alphanumeric characters with hyphens
3. Collapse consecutive hyphens
4. Trim leading/trailing hyphens
5. Truncate to 30 characters (break at hyphen boundary if possible)

`<task-id-4char>` is the first 4 characters of the task ID (for uniqueness).

Example: "Implement Login API" with ID `b2dc0275...` → `implement-login-api-b2dc`

## Step 5: Session Reference

After a start request succeeds, write to the task's Session Reference whatever the tool returned
that points to the started session (an ID or a URL). If it returned nothing, write the name used
in Step 4.

## Step 6: Report

Report, per task, the session it was handed to, when it starts, and its working directory. List
the tasks left Ready because their checkout was already taken in this run.

The started session is the one that writes the result. If you later learn that a session ended
without writing one (the tool reports it stopped, or the user tells you), read the task back. If its
claim is still held (Status In Progress and `Claimed By` the claim id you gave that session), set it to
"Blocked" with Error Message "The session ended without a report." and empty the claim fields. If not,
someone else holds or changed it: leave it alone.
