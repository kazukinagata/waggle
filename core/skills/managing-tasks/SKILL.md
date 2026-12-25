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

When the user asks "what should I do next?" or "next task":

1. Query tasks where Status = "Ready" using the active provider's query tools
2. Filter out tasks where `Blocked By` contains any non-Done task (unresolved dependencies)
3. Sort by Priority: Urgent > High > Medium > Low
4. Within same priority, sort by Due Date (earliest first)
5. Present the top task with its full context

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

For requests like "show me all blocked tasks" or "mark all Done tasks as archived":
1. Query tasks using the active provider's query tools with appropriate filters
2. Present results to user for confirmation
3. Execute updates in sequence using the provider's update tools

## Subtask Status Cascading

After any task status change or subtask creation, check and apply automatic status cascading.

### Trigger Conditions

Cascading runs when:
1. A task's Status is updated AND the task has a non-null `parentTask`
2. A new subtask is created (has `parentTask` set)
3. A task's `parentTask` field is set or cleared

### Cascading Rules

Any status write this skill makes that moves a task out of `In Progress` or into it (by hand or by a cascade) also empties its `Claimed By` and `Lease Until` when the task has
them, and so does a cascade that reopens a parent (the `waggle-protocol` skill, § Execution Claim and
Lease): such a write ends any claim, and a task reopened without a claim has none.

**Rule A — All subtasks Done → Parent auto-transitions to Done:**
1. After updating a subtask to `Done`, fetch all sibling tasks (tasks sharing the same `parentTask`)
2. If every sibling's Status is `Done`, update the parent's Status to `Done`
3. Append to parent's Context: `[Auto] Status set to Done — all subtasks completed`

**Rule B — Subtask added to Done parent → Parent reverts to In Progress:**
1. When creating a subtask whose parent's current Status is `Done`, update parent Status to `In Progress`
2. Append to parent's Context: `[Auto] Status reverted to In Progress — new subtask added`

**Rule C — Subtask re-opened → Parent reverts if it was Done:**
1. After updating a subtask from `Done` to any other status, check the parent's Status
2. If parent is `Done`, update parent to `In Progress`
3. Append to parent's Context: `[Auto] Status reverted to In Progress — subtask re-opened`

### Cascading Pseudocode

```
After updating task T's status:
  1. If T.parentTask is null → no cascading, return
  2. Fetch parent P = get_task(T.parentTask)
  3. If T.status == "Done":
     a. Fetch all subtasks S = query_tasks(parentTask == P.id)
     b. If ALL tasks in S have status "Done" → update P.status = "Done", log in P.context
  4. Else if T.status != "Done" AND P.status == "Done":
     → update P.status = "In Progress", log in P.context
```

These auto-transitions are system-initiated and bypass normal validation (no user confirmation needed).

## Auto-Acknowledge on Task Interaction

When the user updates a specific task (status change, field edit, etc.) and the task's `Assignee` includes `current_user.id`: if `Acknowledged At` exists in the schema and is null, set it to the current ISO 8601 timestamp as part of the update. Silent operation — no user prompt.

## My Tasks View

When the user asks "my tasks", "assigned to me", "show my tasks", or similar:

### Step 1: Fetch My Tasks

Use the active provider SKILL.md's "Querying Tasks" section to fetch tasks filtered by Assignee = `current_user.id`. The provider determines the optimal query path.

### Step 1b: Auto-Acknowledge

After fetching, check each returned task: if the `Acknowledged At` field exists in the schema and is null/empty, update the task to set `Acknowledged At` to the current ISO 8601 timestamp. This is a silent background operation — do not prompt the user. Batch multiple updates if possible.

### Step 2: Display by Status Group

Group tasks by Status and display in the following order:

#### In Progress
For each task, show:
- Title, Priority
- Executor / Session Reference (display as-is if present, whatever mechanism wrote it)
- `Dispatched At` (if set)

#### Ready
Group by `Executor`:
- **ai** (including the legacy values cli / claude-code / claude-desktop / cowork): ready for an agent — show the Working Directory, or "anywhere" when it is empty
- **human**: waiting for manual action

#### Blocked
For each task, show the blocking task titles (from `Blocked By` relation).

#### In Review
List tasks awaiting review.

#### Backlog
List titles only (collapsed to keep output concise).

### Step 3: Next Actions

After displaying the task list, suggest next actions:

```
Next actions:
- Execute tasks: /executing-tasks
- Manage tasks (reassign, change status, etc.): /managing-tasks
- Delegate tasks: /delegating-tasks
```
