# Subagent Parallel Flow

Loaded when the user chooses "Subagent parallel execution" in executing-tasks. Offered only when
the subagent tool is available in the session.

Parallelism stays inside the current session, as one subagent per task. It needs no tool
beyond the subagent tool itself. The orchestrator — this session — owns every write to the data
store; the subagents only do the work and report back. Every task here passed the Working
Directory check in this session, and subagents share this session's filesystem, so the same
folders are reachable to them.

## Step 1: Choose How Many

Ask the user how many of the listed tasks to run at once (default: all of them, at most 5).
Keep the rest for a later run.

Subagents share this session's filesystem, so two tasks that work in the same checkout would
overwrite each other's edits and branch switches. Before launching, group the chosen tasks by
checkout in one Bash call. A task's folder is its Working Directory, or this session's current
folder (`pwd`) when it has none; its checkout is
`git -C "<folder>" rev-parse --show-toplevel 2>/dev/null`, or the folder itself when that
prints nothing. Run at most one task per checkout at a time: launch the first task of each
group now, and the next task of a group only after the previous one in that group has returned.

## Step 2: Dispatch Prompt Generation

For each chosen task, build the prompt from the Dispatch Prompt Template (see `dispatch-prompt.md`
in this directory), with two changes: leave out its `## Claim` section (this session holds the claim
and renews it), and replace `<ON_COMPLETION_BLOCK>` with the following text instead of the provider's
On Completion Template.

```
Do not write to the task data store. When you finish, end with a short report:
- RESULT: DONE or BLOCKED
- What you changed (files, commits) and how each acceptance criterion was checked
- If BLOCKED: what stopped you or is missing, and who can answer it
The orchestrator records this report on the task.
```

The subagent does not need the provider's tools or its script paths, so nothing session-specific
travels in the prompt.

## Step 3: Claim Tasks

Claim each task right before its own launch, not all of them up front: a task queued behind another in
its checkout group is claimed when its slot opens. Claim it as in the executing-tasks skill's Claiming a
Task (re-read, one write, read-back). A task that is no longer claimable, or whose read-back shows another
claim id, stays out of this run.

Launch only the tasks whose claim was written. A task whose write failed stays out of this run
(say so in the report): running it while it is still Ready would let another session pick it up too.

## Step 4: Launch Subagents

This session holds every claim while its subagents work, but it cannot write while it waits for them.
So renew at the moments it can act: each time a subagent returns, renew the lease of every task whose
subagent is still running (Claiming a Task in the executing-tasks skill). Known limit: a subagent that
runs past its lease with no other subagent returning in between lets the lease lapse, and another
session may then offer to take the task over.

Launch one subagent per checkout group (Step 1) in the same turn, so that the
groups run concurrently, each with its task's dispatch prompt. Launch a group's next task when
its previous one returns.

Use a subagent type that can edit files and run commands without asking for approval first
(the general-purpose one), not `task-agent`: `task-agent` waits for a plan approval
that this flow has no step for. The task's Execution Plan was approved when it became
Ready, and the dispatch prompt carries it. After a launch succeeds, write
`subagent:<task-title-slug>` to the task's Session Reference (slug rules as in
`separate-session-parallel.md`). If a launch fails, keep the claim and run that task in this session after the
other groups' running subagents have returned, as the main flow's sequential fallback does. It
stays the current item of its checkout group: launch that group's next task once it finishes.

## Step 5: Record Results

As each subagent returns, read its task back and check that this run still holds the claim (Status In
Progress and `Claimed By` this run's claim id — Claiming a Task in the executing-tasks skill). If not, the
task was taken over or someone changed its status: write nothing to it and put the report in the Step 6
summary. Otherwise record the report on its task:
- `RESULT: DONE` → write the report to Agent Output, then Status → "In Review" when
  Requires Review is on, otherwise "Done".
- `RESULT: BLOCKED`, an error, or a report with no RESULT line → write the report (or the error)
  to Error Message, then Status → "Blocked".

Each of these status writes also empties `Claimed By` and `Lease Until`.

Every status write goes through the same gates as in the "One at a time" flow (the
`validating-fields` skill for the target status, and the provider's write rules).

## Step 6: Report

Summarize per task: title, final Status, and one line from its report. Tasks this run still holds
at this point have no recorded result — say so, and set them to "Blocked" with Error Message
"The subagent ended without a report." Leave alone any task this run no longer holds.
