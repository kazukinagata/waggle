---
name: monitoring-tasks
description: >
  Performs a health check on tasks. Analyzes task age (stagnation),
  field completeness by status, blocked tasks (including other assignees' blockers),
  and executor ratio (human vs AI delegation).
  Supports 3 modes: specific assignee (by name), all tasks (team-wide overview),
  or defaults to current user when no target is specified.
  Use this skill whenever the user wants to monitor task health, check stagnation,
  audit task quality, or review AI delegation metrics — even if they don't say "monitor" explicitly.
  Triggers on: "monitor tasks", "task health check", "task analysis", "stagnation report",
  "task monitoring", "task report", "group health", "broken groups"
user-invocable: true
---

# Waggle — Task Monitoring

You are performing a health check on tasks in the configured data source. The reader wants to know what is stuck, what is incomplete, and what to do about it. The numbers come from bundled scripts, so two reports on the same data agree; your part is to fetch the data, explain what the numbers mean, and recommend.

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

## Step 1: Determine Monitoring Scope

Determine the target based on the user's request:

| User Request | Mode | Target |
|---|---|---|
| Mentions a person's name (e.g., "yagishitaryoma's tasks") | `user` | Resolve via `looking-up-members` |
| Says "all tasks", "team", "overall" | `all` | No assignee filter |
| No target specified | `user` | `current_user` |

For **mode=user** with a name, invoke the `looking-up-members` skill to resolve the name to a user ID. If ambiguous, ask the user to clarify.

Store the result as:
- `target_mode`: "user" or "all"
- `target_id`: user UUID (only for mode=user)
- `target_name`: display name (or "All" for mode=all)

## Step 2: Fetch Task Data

Use the Query Path Detection from the provider SKILL.md for each query.

### Query A: Target Tasks

**mode=user** — all tasks assigned to the target user (all statuses). Filter by Assignee containing `target_id`.

**mode=all** — all tasks (no filter).

### Query B: All Blocked Tasks

All tasks with Status = Blocked, regardless of assignee. This captures blockers assigned to other people that may affect the target user's workflow.

### Query C: Group Anchors (only when the data source has Group Anchor)

Skip this query when the Group Anchor property or column does not exist. Otherwise,
collect every distinct Group Anchor ID that appears in Query A, keeping the raw relation
(all elements). Fetch each anchor by ID with the provider's single-task fetch, even if it
is outside the monitoring scope (another assignee's task, a Done task). Record the result
per anchor as `found` (with its title, status, Parent Task and own Group Anchor),
`missing` (deleted or archived), or `unavailable` (the fetch failed). These anchors are
lookup data only: they never enter the counts of Sections 1–6.

### Execution

Save the results in the provider's native format (e.g., `{"results": [...]}` for Notion):
- `/tmp/monitor_tasks.json` — Query A results
- `/tmp/monitor_blocked.json` — Query B results

## Step 3: Run Analysis

### Task analysis

```bash
SCRIPT=scripts/analyze-tasks.sh; SKILL_DIR="${CLAUDE_SKILL_DIR}"
[ -f "$SKILL_DIR/$SCRIPT" ] || { echo "waggle: $SCRIPT not found in the skill directory. Analysis not performed." >&2; exit 1; }
bash "$SKILL_DIR/$SCRIPT" \
  "<target_mode>" "<target_id>" "<target_name>" \
  /tmp/monitor_tasks.json /tmp/monitor_blocked.json
```

The first two lines check that the script is in this skill's directory; see the
`provider-contract` skill for the canonical form. The check and the invocation must
stay in the same Bash call. If the script is not found or fails (for example `jq` is missing), say in the
report that the metrics were not computed and why. Do not compute them by hand: a hand count looks as
reliable as the script's and is not. The lists that take no computing are still worth showing from the
fetched data: blocked tasks, tasks with missing required fields, and tasks their assignee has not seen.

The script outputs a JSON object: `age`, `quality`, `blocked`, `executor_ratio`, `acknowledgment`,
`ready_health` and `quality_debt`. Everything in it is structural; no LLM judges anything unless the user
asked for `--deep`.

What the numbers mean where it is not obvious:

- **Executor ratio** counts the runtime names used before waggle 6.0.0 (cli, claude-code,
  claude-desktop, cowork) as ai.
- **Acknowledgment** lists tasks assigned by someone else that the assignee has not seen yet.
- **Unresolved placeholders** (`quality_debt.draft_ac`) are `[DRAFT-AC]`, `[DRAFT-EP]`, `[NEEDS-REFINE]` or
  `[INFERRED]` in Acceptance Criteria or Execution Plan. All of them block Ready. `placeholder_field` names
  the field `preview` was taken from.
- **Ready Health Score** (`ready_health.score_pct`) is the share of Ready tasks with a well-formed `v2` or
  `v3` PASS; below 70% means broad quality debt. `ready_v2_pass`, `ready_v3_pass`, `ready_legacy_v1_pass` and
  `ready_non_pass_or_missing` add up to `ready_total`; if they do not, something was dropped, so say so.
  `ready_malformed_verdict` is a part of the last one: text someone typed into the field.
  - A `v1` PASS is not healthy: it was never evaluated on Fidelity. After an upgrade to v4.0.0 or later the
    score drops because of these tasks and recovers as they are reviewed again. Quote
    `ready_legacy_v1_pass` next to the score so that the drop is not read as new debt.
  - The score checks the verdict's shape, not whether the spec changed since
    (`hash_freshness_checked: false`), nor whether a `v3` line names the current review perspective. Do not
    recompute the hash: `reviewing-quality` has the only implementation, and a second one would drift
    without failing. `--deep` and the daily routine find stale verdicts.

### Group health (only when Query C ran)

Normalize Query A and Query C into the provider-neutral input below and run the check.
The provider SKILL.md's Task Field Mapping gives each provider's names for these
fields; for Notion, `groupAnchorIds` is every element of the `Group Anchor` relation.

```json
{"tasks":   [{"id": "...", "title": "...", "status": "...", "parentTaskId": null, "groupAnchorIds": ["..."]}],
 "anchors": [{"id": "...", "lookup": "found", "title": "...", "status": "...", "parentTaskId": null, "groupAnchorIds": []}]}
```

Write it to `/tmp/monitor_groups.json`, then:

```bash
SCRIPT=scripts/check-groups.sh; SKILL_DIR="${CLAUDE_SKILL_DIR}"
[ -f "$SKILL_DIR/$SCRIPT" ] || { echo "waggle: $SCRIPT not found in the skill directory. Group health not checked." >&2; exit 1; }
bash "$SKILL_DIR/$SCRIPT" /tmp/monitor_groups.json
```

If the block reports the script not found, say in the report that group health was
not checked. Do not judge groups by hand.

The output is `{checked, issues: [{taskId, title, anchorId, issue, message}]}`. Issue
kinds: `anchor_cancelled`, `anchor_missing`, `anchor_unverified`, `anchor_is_subtask`,
`chain`, `cycle`, `self_reference`, `grouped_subtask`, `multiple_values`. Render them in
"Group Health" below. Nothing is re-pointed automatically; suggest fixes only.

### Relation health (Parent Task and Blocked By)

`Parent Task` and `Blocked By` point one way: a child to its parent, a blocked task to its
blockers. Two tasks that list each other in the same field mean the relation was written in
both directions (for Notion, typically a relation synced to itself). Normalize Query A into
the provider-neutral input below; both lists are the raw relations (every element), not the
first one. For Notion, `parentTaskIds` is every element of `Parent Task` and `blockedByIds`
every element of `Blocked By`. A Notion API row carries at most 25 items of a relation and sets
`has_more: true` on that property when there are more; set `relationsTruncated: true` on such a
task.

```json
{"tasks": [{"id": "...", "title": "...", "status": "...", "parentTaskIds": ["..."], "blockedByIds": ["..."], "relationsTruncated": false}]}
```

Run the block below, replacing the `JSON` heredoc body with that input (a per-run temporary
file, so concurrent runs do not read each other's data):

```bash
IN="$(mktemp)" || { echo "waggle: no temporary file; relation health not checked." >&2; exit 1; }
trap 'rm -f "$IN"' EXIT
cat >"$IN" <<'JSON'
{"tasks": [...]}
JSON
SCRIPT=scripts/check-relations.sh; SKILL_DIR="${CLAUDE_SKILL_DIR}"
[ -f "$SKILL_DIR/$SCRIPT" ] || { echo "waggle: $SCRIPT not found in the skill directory. Relation health not checked." >&2; exit 1; }
bash "$SKILL_DIR/$SCRIPT" "$IN"
```

If the block exits non-zero for any reason (script not found, `jq` missing, input that
does not parse), say in the report that relation health was not checked. Do not compare
relations by hand.

The output is `{checked, truncated: [{taskId, title}], issues: [{field, issue, taskId,
title, otherId, otherTitle, status, otherStatus, bothClosed, message}]}`, with `field` `parentTask` or `blockedBy` and `issue` `mutual` or
`self_reference`. A mutual pair is listed once. Render them in "Relation Health" below.
Nothing is removed automatically: which direction is real is a person's decision.

## Step 4: Render Report

Write a markdown report in the user's language. Open with the scope, date and total. Use a table where
there are rows to compare, oldest first, and leave out a section that has nothing to show, except the
Ready Health Score.

1. **Task Age** — count, average, minimum and maximum days per status, and the 10 oldest tasks that are not
   Done
2. **Task Quality** — fill rate per status for Description, AC, Execution Plan, Assignee, Executor and Issuer,
   pointing out rates below 50%; and each task with missing required fields, with the fields
3. **Blocked Tasks** — of all assignees, with assignee, priority and age
4. **Executor Ratio** — ai / human / unset / other for all, Done and active tasks, in counts and percentages
5. **Acknowledgment Status** — the tasks not yet seen, with assignee, status and age, and how many there are
6. **Quality Debt** — the Ready Health Score first, then unresolved placeholders (with the field and its
   preview), tasks without a Priority, imported stubs left at Backlog for 3 days or more
   (`stub_ingest_aged`), likely non-tasks such as meetings (`likely_non_tasks`), and test tasks. When there is something to fix, add a
   command the user can copy, with the task IDs filled in:

       Invoke the `planning-tasks` skill in batch mode for: <id1>, <id2>, ...
       Invoke the `managing-tasks` skill to cancel: <likely non-task and test task ids>

7. **Hierarchy Health** — from Query A: a parent that is not Done although all its subtasks are, a Done
   parent with a subtask that is not Done, and a task whose parent has a parent itself (three levels are not
   allowed). Give the suggested fix for each
8. **Group Health** and 9. **Relation Health** — as described below
10. **Recommendations**

### Group Health (only when Group Anchor exists)

From the group check output. One table: Title | Issue | Anchor | Suggested Fix. Suggested
fixes: choose another anchor or clear Group Anchor (`anchor_cancelled`, `anchor_missing`),
re-run when the anchor can be fetched (`anchor_unverified`), point members to the
top anchor (`chain`, `cycle`), clear Group Anchor (`self_reference`, `grouped_subtask`),
keep one anchor (`multiple_values`). If `checked` is 0, omit the section.

### Relation Health

From the relation check output. One table: Field | Task | Other Task | Issue | Both Closed |
Suggested Fix. List pairs with an open task (`bothClosed: false`) first. A mutual `blockedBy`
pair with both tasks open (neither Done nor Cancelled) is never actionable: say that neither
task will be dispatched. Only a Done blocker counts as resolved: when the other task is Done,
the open one is not held up by this pair (report it as wrong data, not as a stuck task); when
the other task is Cancelled, the open one stays blocked by it, so say so. Suggested
fixes: first make sure the relation itself does not write links in both directions (the
provider's relation direction check) — while it does, removing the wrong link on one task also
removes the right one on the other; then decide which task comes first (or which is the
parent) and remove the reverse link (`mutual`); remove the task from its own field
(`self_reference`). Pairs with both tasks
Done or Cancelled affect nothing; give their count in one line instead of listing them.
Only pairs with both tasks in scope are seen; with mode=user, say so. When many pairs are
mutual, add that the relation itself may be written in both directions (for Notion, synced
to itself) and point to the provider's relation direction check. If `truncated` is not
empty, say the check is incomplete for those tasks (a pair through an item past the provider's
limit cannot be seen) and list them. If `checked` is 0, or there are no issues and nothing is
truncated, omit the section.

### --deep (opt-in)

When the user asks for `--deep`, also invoke the `reviewing-quality` skill in live, cache-aware mode for all
Ready+ tasks and add a section "Reviewer-flagged tasks" with the verdicts. Most tasks return from cache; only
those with an empty or stale verdict cost a review. A PASS from a previous review perspective
(`perspective_current: false`) is a cache hit and is not rewritten; give the number of those separately.
Without `--deep`, never start the Reviewer.

### Recommendations

Give the 3 to 5 actions that would help most, each tied to something in this report. Worth raising: tasks in
Ready or Backlog for 7 days or more; a status where AC or Execution Plan is filled in for less than half;
blocks older than 5 days, above all those that hold up the target user; more than 70% human executors (which
Ready tasks could an AI do?); a Ready or In Progress task without an Executor; tasks unseen by their assignee
for 2 days or more; placeholders, missing priorities and test tasks.

Only suggest. This skill reads and reports: it changes no task and starts no other skill on its own,
because a fix across many tasks is the user's decision.
