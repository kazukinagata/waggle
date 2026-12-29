---
name: running-daily-tasks
description: >
  Unified daily routine: ingests messages into tasks, then guides user through
  task refinement and dispatch.
  Use this skill whenever the user wants to start their day, run a morning
  routine, or process their daily task workflow — even if they just ask
  "what should I do today?".
  Triggers on: "daily tasks", "daily routine", "run daily tasks",
  "morning routine", "start my day", "what should I do today", "daily run".
user-invocable: true
---

# Waggle — Daily Routine

The user runs this once a day to end up with a board they can trust: new messages have become tasks,
everything that can move has moved, and what needs a person has been put in front of them. The steps run
in the order below because each one feeds the next (a message becomes a Backlog task, a refined task
becomes Ready, a Ready task is dispatched).

What holds for every step:

- **The user decides.** Show what you found with a proposed action, and wait for the answer before
  changing a task. A step is skipped, not failed, when there is nothing to do in it or its tools are not
  available; go on to the next one and say so in the summary.
- **Acknowledge silently.** For every fetched task whose `Assignee` includes `current_user` and whose
  `Acknowledged At` exists in the schema and is empty, write the current ISO 8601 timestamp.
- **Task changes go through the skill that owns them**, so that validation, the quality verdict and
  cascading are applied: status and field changes through `managing-tasks`, planning through
  `planning-tasks`, handing over through `delegating-tasks`.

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

---

## Step 1: Message Intake

Invoke the `ingesting-messages` skill. If the user named a lookback period ("past 3 days", "48 hours"),
pass it on as its `lookback_period`.

---

## Step 2: Task Refinement (Backlog → Ready)

Goal: the user's Backlog tasks (Status = Backlog, Assignee includes `current_user`) become ready to
execute, with as much or as little of the user's attention as they want to give.

List them all, however many there are, and let the user choose:

- **Auto-plan all** — invoke the `planning-tasks` skill in pipeline mode with the task IDs, then report
  how many were planned and how many need more context from the user.
- **Review one by one** — invoke the `planning-tasks` skill for each task, working it out with the user.
- **Skip** — leave them for the next run.

A task whose planning succeeded moves to Ready if it passes validation for Ready.

---

## Step 2.5: Blocked Task Review

Goal: no task stays Blocked after its blocker is resolved, and blocks that drag on get noticed.

Query with the provider's filter recipe for **Blocked tasks owned by user** (assigned to the user, or
issued by the user with no assignee), and look up the tasks in each `Blocked By`.

**No `Blocked By` — the work stopped on a question or an error.** Show what the Error Message says is missing and who
can answer it, and ask whether the user can answer now, wants to pass it on, or skips. An answer goes into the task
(Context, or the field it corrects) before the task moves to Ready through the usual checks.

**All blockers Done — these can move.** The blocker's Agent Output holds what the task was waiting for:
a person's answer or an execution result. Tell the user what it says and what it means for this task.
When the task's Acceptance Criteria still start with `[DRAFT` or do not reflect that result, they must be
replaced before the task moves: propose the new text, built from the result. Then ask whether to move it
to Ready with it, edit it first, or skip, and whether the work is now something an AI can do.

**Some blocker still open — these only need to be seen.** Show them in one table (title, blocked by, days
blocked, blocker's assignee), without a question per task, and include any Error Message. If some have
been blocked for more than 7 days, offer once, for all of those together: ping (a comment on each blocker
task that says it is holding up work), escalate (set the blockers' Priority to Urgent), or skip.

---

## Step 2.6: Ready Quality Health Check (v2.8.0+)

Goal: catch tasks that reached Ready or beyond without a review of the spec they have now, such as tasks
edited by hand in the provider UI or created before the quality gates existed.

Take **all** Ready / In Progress / In Review tasks owned by the user, except those tagged
`worthiness:calendar-like` or `worthiness:info-only`, and hand the whole set to the `reviewing-quality`
skill in **live, cache-aware** mode (batch). It writes the new verdicts itself.

- **Do not narrow the query by verdict.** Selecting only tasks with an empty or non-PASS
  `Quality Verdict` hides the two cases this sweep exists for: a task whose spec was edited while it kept
  its PASS, and a task holding a legacy `v1` PASS. Neither shows in a query, because telling them apart
  takes the content hash. Passing everything is cheap: a current PASS returns from cache without an LLM
  call.
- **Do not compute the hash here.** `reviewing-quality` has the only implementation. A second one would
  drift, and a drifted hash does not fail; it reports fresh tasks as stale and stale tasks as fresh.
- **A PASS from a previous review perspective stays as it is.** It comes back as a cache hit with
  `perspective_current: false`. Reviewing it again could overwrite the only verdict a Ready+ task has and
  stop it. Report how many there are and that they are reviewed again when their spec changes or they are
  promoted again.

If some tasks did not pass, show the 5 oldest (more is too much to choose from) with status, verdict and
the axes that failed, and the total. Offer to refine them in a batch through the `planning-tasks` skill, or
to leave them: the verdict is advisory at dispatch, so they still run.

---

## Step 3: Task Dispatch

Invoke the `executing-tasks` skill (normal mode). It checks that the tasks are complete, asks the user to
fill gaps, and lets them choose how to run.

---

## Step 3.5: Ready Human Task Prompt

Goal: tasks that only a person can do don't sit in Ready unseen.

Query with the provider's filter recipe for **Ready human tasks owned by user** (same ownership rule as
Step 2.5). Show the oldest first, five at most, and count the rest ("and N more"). For each give priority,
title and age, mark it as stagnating from 3 days on, and point out missing Acceptance Criteria or Execution
Plan (invoke the `validating-fields` skill to find them).

Offer per task, with the one you recommend first; a task with missing fields needs those first:

- **Start now** — move to In Progress, if validation passes
- **Fix AC/Plan** — through the `planning-tasks` skill
- **Reassign to AI** — judge from title and description whether an AI can do it. For work that is not code,
  say what it can contribute (research, drafting, planning); the choice is the user's
- **Delegate** — through the `delegating-tasks` skill
- **Defer to Backlog**

---

## Step 4: Summary

Close with this report, one short result per line: what changed and what was left, or `skipped` with the
reason. For the quality check, include the number of tasks with a PASS from a previous perspective when it
is not zero.

```
[Daily Tasks Complete]
Message Intake:           skipped (no messaging tool)
Task Refinement:          3 auto-planned, 2 reviewed, 1 deferred
Blocked Task Review:      2 unblocked → Ready, 3 still blocked (1 escalated)
Ready Quality Check:      ...
Task Dispatch:            ...
Ready Human Tasks:        ...
```

Always respond in the user's language.
