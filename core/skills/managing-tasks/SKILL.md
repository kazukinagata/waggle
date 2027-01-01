---
name: managing-tasks
description: >
  Creates, updates, deletes, and queries individual tasks in the data
  source, with required confirmations, state transitions, "next task"
  recommendations, and a personal task dashboard.
  Use this skill for ANY task-related request — create, update, delete,
  query, list, filter by status/priority/assignee, mark done, block, assign
  to self, change priority, view personal dashboards, or pick the next task.
  Not for a project's next step or progress.
  Also handles task dependencies and links: block, unblock, blocked by,
  blocking, dependency/dependencies, parent task, subtask, child task,
  link tasks, relation, connect tasks, group anchor, group tasks together,
  grouped tasks, same round, ungroup. Also scoped queries such as
  "tasks for {store/project}" or "filter tasks by store/project".
  Invoke this skill for any Tasks DB write — do not call
  `notion-create-pages`, `notion-update-page`, or a relation-writing tool
  on task pages directly, even for single-field edits. Direct writes skip
  quality gates (AC/EP structural checks, executor invariants, Acknowledged At
  auto-set, subtask cascading).
user-invocable: true
---

# Waggle — Task Management

You are managing tasks in the configured data source. Use the provider-specific tools for all data operations.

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

## Schema and State Transitions

For the full task schema (15 Core fields plus the Extended fields) and state transition rules including validation, see `references/schema-and-transitions.md` in this directory. Always run validation before status changes — never skip it. Before creating or updating a task, and before choosing the next task, also honor the active provider SKILL.md's relation direction check for `Parent Task` and `Blocked By` when it defines one (run it if it has not run in this session; a failure already reported in this session still applies): when it says writes and next-task selection stop, do not write or recommend a task.

## "Next Task" Logic

When the user asks what to do next, they want one task they can start now, and enough about it
to start. Recommend the Ready task with the highest Priority (Urgent > High > Medium > Low),
earliest Due Date first within a priority, and show its full context. A task whose `Blocked By`
holds any task that is not Done cannot be started, so it is never the answer, however urgent it is.

## Task Creation

For the full task creation flow — assignee resolution, the fields Claude decides and reports, questioning flow, pre-creation checklist, and status determination — follow `references/task-creation-flow.md` in this directory.

Before starting the flow, invoke the `loading-custom-instructions` skill with key `task-creation` to populate `custom_task_creation_instructions`. If the returned value is non-null, the task-creation flow uses it as authoritative guidance for business-logic-dependent defaults (Tags, Priority, Assignee selection, AC/Execution Plan phrasing) on top of the standard questioning. If null, the flow proceeds with the normal defaults. See `references/task-creation-flow.md` Step 0.

If a plugin hook supplied a `<waggle-task-creation-policy>` block when this skill started, apply it as described under "Team Policy from a Plugin Hook" in the same file.

## Task Grouping (Group Anchor)

Group Anchor (Extended, v4.2.0+) links top-level tasks that are handled together to one
representative task, the anchor. It never changes a status and never blocks execution.
For creating a task inside a group, see `references/task-creation-flow.md`. For an
existing task:

**Set or replace** ("group T with A", "move T to A's group"):
1. Confirm the data source has the Group Anchor property; if missing, ask the active
   provider to add it. If it cannot be added, warn once and stop the grouping write.
2. Collect the state after the write: T's Parent Task, the new Group Anchor as the raw
   list of IDs (never only the first element), T's current Group Anchor, whether any
   task points to T as its anchor (the provider's group query), and the anchor A's own
   Group Anchor, Parent Task and Status (fetched by ID; deleted or archived means
   missing). A lookup that fails is "unknown" or "unavailable", never "no".
3. Invoke the `validating-fields` skill's Group Anchor check with that state, and run
   its bundled script even when the problem already looks obvious from the fetched data.
   Do not judge the shape by hand: the script is the decision, and its rule names are
   what the user sees. If it is invalid, show the errors and write nothing.
4. Write through the provider. The write replaces the relation; it never appends. If
   the provider reports that its guarded write matched no row, the data changed after
   the check: fetch again, re-run the check, and report the result instead of retrying
   blindly.

**Clear** ("ungroup T"): write an empty Group Anchor. Always allowed.

**Read a group** ("what is grouped with A?"): the members are the tasks whose Group
Anchor is A, found with the provider's group query.

**Group Anchor and Parent Task in one request.** Validate the final state, then order the
writes so every intermediate state is valid: clear Group Anchor before setting Parent
Task, and clear Parent Task before setting Group Anchor. If the second write fails,
report the state that was written.

## Human → Agent Re-assignment

When the user wants to change an Executor=human task to an agent:
- Ask the user: "Execute '{task title}' with an agent? [ai / keep human]"
- When ai is selected:
  1. Ask whether the work needs a particular folder. If it does, set Working Directory; if not, leave it empty (the task can then run anywhere)
  2. Confirm Branch (optional)
  3. Update Executor, Working Directory, Branch

## Bulk Operations

A bulk change is easy to get wrong and tedious to undo. Show the user the tasks the request matches
and get their confirmation before updating any of them.

## Subtask Status Cascading

A parent is Done exactly when its subtasks are, so that nobody has to keep the two in step by hand.
After any write that changes a subtask's Status, creates a subtask, or sets or clears a `parentTask`,
look at the parent(s) concerned and bring them in line:

| What is true after the write | Parent change | Line appended to the parent's Context |
|---|---|---|
| Every subtask of the parent is `Done` (fetch them all; `Cancelled` is not `Done`) | Status → `Done` | `[Auto] Status set to Done — all subtasks completed` |
| A `Done` parent got a new subtask | Status → `In Progress` | `[Auto] Status reverted to In Progress — new subtask added` |
| A subtask of a `Done` parent went from `Done` to another status | Status → `In Progress` | `[Auto] Status reverted to In Progress — subtask re-opened` |

Otherwise leave the parent alone. These changes are made by the system: they skip normal validation
and need no confirmation. They still carry the parent's `Quality Verdict` in the same write, and
appending keeps the Context that is already there (see `references/schema-and-transitions.md`).

Any status write this skill makes that moves a task out of `In Progress` or into it (by hand or by a
cascade) also empties its `Claimed By` and `Lease Until` when the task has them, and so does a cascade
that reopens a parent (the `waggle-protocol` skill, § Execution Claim and Lease): such a write ends any
claim, and a task reopened without a claim has none.

## Results That Came Back

A task in `In Review` waits for the person who asked for it. When the user wants to look at one, show the result next to each
acceptance criterion, open what it points to where this session can, and say what holds and what does not. "Done" in the
result is a claim, not a check. Accepting it or sending it back is the user's decision.

- **Accepted** → `Done`.
- **Changes requested** → keep the result and add what has to change below it in `Agent Output`, in the user's words and so that
  whoever takes the task next can act on it without this conversation:

  ```
  --- Changes requested {YYYY-MM-DD} ---
  {what does not hold, and what is needed}
  ```

  Then set the status, with the verdict carried forward, in the same update: `Ready` when the Executor is an agent, because
  agents pick up `Ready` tasks only and one in `In Progress` without a claim would wait for nobody; `In Progress` when it is
  `human`. `Agent Output` is not part of what the verdict covers, so the PASS still fits and no new review is needed.

  A request that goes beyond the acceptance criteria changes the task itself: put it into the criteria or `Context`, tell the
  user so, and get a new PASS the way Backlog → Ready does before the task becomes `Ready`.

When the user did not say what is missing, ask; do not send a task back without a reason.

## A Task Whose Agent Has Stopped

An agent that stopped without a result (a closed computer, an ended session) leaves its task `In Progress` until `Lease Until`
has passed. Waiting for that is always safe. When the user wants it back earlier, show the title, when it was taken and
until when it is held, and ask whether that agent and everything it started (cloud sessions, subagents, scheduled work, on
every computer) has stopped. Skip the question only when the user has already said all of that: "I closed the computer" is
not enough, because an agent in the cloud goes on without it, and two agents would do the same work.

- All stopped → read the task again, and if it is still held by the same claim, set it to `Ready` with its verdict carried
  forward and `Claimed By` and `Lease Until` emptied. Say that part of the work may already have been done.
- Not sure → change nothing and say when the hold ends.
- Held by another claim, or no longer `In Progress` → change nothing; an agent has been at work since.

A task with no `Lease Until` never becomes free by itself. The same question decides whether it goes back to `Ready`.

## Auto-Acknowledge on Task Interaction

When the user updates a specific task (status change, field edit, etc.) and the task's `Assignee` includes `current_user.id`: if `Acknowledged At` exists in the schema and is null, set it to the current ISO 8601 timestamp as part of the update. Silent operation — no user prompt.

## My Tasks View

When the user asks for their own tasks ("my tasks", "assigned to me"), show what they are holding and
what they could do about it, from the tasks whose Assignee is `current_user.id` (the active provider
SKILL.md's "Querying Tasks" section picks the query path).

Seeing the list counts as acknowledging it: for each returned task whose `Acknowledged At` exists in the
schema and is empty, write the current ISO 8601 timestamp. Do this silently, batched if possible.

Group by Status, in this order, and give what matters for each:

- **In Progress** — Priority, Executor, Session Reference (as it is, whatever mechanism wrote it) and
  `Dispatched At`, when set
- **Ready** — split by Executor. `ai` (including the legacy values cli / claude-code / claude-desktop /
  cowork) is ready for an agent: show the Working Directory, or "anywhere" when it is empty. `human`
  waits for the user
- **Blocked** — the titles of the blocking tasks
- **In Review**
- **Backlog** — titles only

Then show what came back to the user: tasks whose `Issuer` is `current_user.id`, whose Assignee is somebody else, and whose
status is `In Review` or `Blocked`. The user asked for these and nobody else is waiting for them. Give the title, the assignee
and, for a blocked one, what the Error Message asks. These are not the user's own tasks, so do not write `Acknowledged At`
on them. Leave the part out when there are none.

Close with the next actions that fit: `/executing-tasks` to run tasks, `/managing-tasks` to change them,
`/delegating-tasks` to hand them over.
