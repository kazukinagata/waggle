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

You are performing a health check on tasks in the configured data source. This skill analyzes 5 dimensions: task age, field quality, blocked tasks, executor ratio, and acknowledgment status.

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

Two queries are needed. Use the Query Path Detection from the provider SKILL.md (loaded in Session Bootstrap) to execute each query. The provider determines the optimal query mechanism.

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

Use the provider's query mechanism (determined by Query Path Detection) to execute both queries. Save results to temp files:
- `/tmp/monitor_tasks.json` — Query A results
- `/tmp/monitor_blocked.json` — Query B results

Both files should be in the provider's native format (e.g., `{"results": [...]}` for Notion).

## Step 3: Run Analysis

### Script-based analysis (preferred)

```bash
SCRIPT=scripts/analyze-tasks.sh; SKILL_DIR="${CLAUDE_SKILL_DIR}"
if [ ! -d "$SKILL_DIR" ]; then _S="${PWD%%/mnt/*}"; _R="$_S/mnt/.remote-plugins"
  case "$SKILL_DIR" in */plugin_*) _P="plugin_${SKILL_DIR#*/plugin_}"; SKILL_DIR="$_R/$_P"
    if [ ! -f "$SKILL_DIR/$SCRIPT" ]; then _M=$(find "$_R/${_P%%/*}" -path "*/$SCRIPT" 2>/dev/null)
      [ "$(printf %s "$_M" | grep -c .)" = 1 ] && SKILL_DIR="${_M%/$SCRIPT}"; fi ;;
  esac
fi
[ -f "$SKILL_DIR/$SCRIPT" ] || { echo "waggle: skill directory unresolved; $SCRIPT not found. Analysis not performed." >&2; exit 1; }
bash "$SKILL_DIR/$SCRIPT" \
  "<target_mode>" "<target_id>" "<target_name>" \
  /tmp/monitor_tasks.json /tmp/monitor_blocked.json
```

The first eight lines resolve the skill directory for the runtime the shell is
actually running in; see the `provider-contract` skill for why each clause is
required. Resolution and invocation must stay in the same Bash call. If the block
reports the directory unresolved, fall through to the inline analysis below — do not
report metrics the script never produced.

The script outputs a JSON object with 6 sections: `age`, `quality`, `blocked`, `executor_ratio`, `acknowledgment`, and `quality_debt`. Parse this output and render the report as described in Step 4.

### Inline analysis (fallback)

If the analysis script is not available (no bash, no jq), compute the metrics manually from the fetched data:

1. **Age**: For each task, compute `(today - created_time)` in days. Group by status, calculate count/avg/min/max. Find the top 10 non-Done tasks by age.

2. **Quality**: For each status, check field completeness:
   - **Ready / In Progress**: Description, Acceptance Criteria, Execution Plan, Assignee, Issuer should be filled. In Progress also needs Executor.
   - **Backlog**: Description should be filled.
   - **All statuses**: Issuer should be filled (identifies task origin/owner). Flag tasks with empty Issuer.
   - Report fill rates as percentages (including `issuer_pct`). List tasks missing required fields.

3. **Blocked**: List all Blocked tasks (from Query B) with assignee names, priority, and age. Sort by age descending.

4. **Executor Ratio**: Count tasks by executor (ai, human, unset, other) across three slices: all tasks, Done only, non-Done only. The runtime names used before waggle 6.0.0 (cli, claude-code, claude-desktop, cowork) count as ai.

5. **Acknowledgment Status**: Find tasks where `Acknowledged At` is null AND `Assignee` is non-empty AND `Issuer` person IDs do not overlap with `Assignee` person IDs (i.e., assigned by someone else and not yet seen). List with title, assignee name, issuer name, and days since task creation.

6. **Quality Debt**: All categories are deterministic and structural — no LLM call and no semantic judgment in default monitoring (v3.0.0: the keyword-heuristic categories SHALLOW_AC / SHALLOW_EP_STEPS / MISSING_CONCRETE_ARTIFACT_EP were removed with Layer 1's semantic rules; semantic quality debt surfaces through the Ready Health Score and the `--deep` Reviewer batch instead). The optional `--deep` flag (see Step 5) escalates to a live Reviewer batch.

   **Always evaluated (structural / deterministic):**
   - **Unresolved placeholders**: Tasks whose AC or EP contains a reserved placeholder AND status is not Blocked / Done / Cancelled. (Recognized placeholders: `[DRAFT-AC]`, `[DRAFT-EP]`, `[NEEDS-REFINE]`, `[INFERRED]`.) All four block Ready+ at Layer 1, so all four count as debt — and all four are searched in **both** fields, not just AC.
   - **EMPTY_AC_READY_PLUS**: Status ∈ {Ready, In Progress, In Review} AND Acceptance Criteria is empty.
   - **EMPTY_EP_READY_PLUS**: Status ∈ {Ready, In Progress, In Review} AND Execution Plan is empty.
   - **STUB_INGEST_AGED**: Tasks tagged `ingesting-messages` or `stub-import` that have been Backlog for ≥3 days.
   - **LIKELY_NON_TASK**: Title regex matches `(MTG|定例|参加|meetup|meeting)` AND Description is <100 characters AND AC is empty AND EP is empty. These look like calendar reminders that escaped Layer 0 (e.g., manually created via Notion UI before v2.8.0 or by a user who skipped the worthiness prompt). Surface for batch archival.
   - **Priority missing**: Non-Done / non-Cancelled tasks without a Priority set.
   - **Test tasks**: Titles matching placeholder patterns (`test task — delete me`, `delete me`, `wip delete`, bare `test task`). These should be cleaned up.

   **Ready Health Score**: `(Ready tasks with a v2 or v3 PASS verdict) / (total Ready tasks)`, from the analysis script's `ready_health.score_pct`. Displayed at the top of Section 6 as a single percentage. <70% indicates broad quality debt. The script reports `ready_v2_pass` and `ready_v3_pass` (v3 = produced while a review perspective was active), plus `ready_legacy_v1_pass` and `ready_non_pass_or_missing`, which is what distinguishes "not yet re-reviewed" from "actually bad". Those four counts **partition** `ready_total` exactly — if they do not sum, something is being silently dropped. `ready_malformed_verdict` is a sub-count of the unhealthy bucket, not a fourth bucket: a Ready task whose verdict field holds text that does not parse at all, which usually means someone typed into it directly.

A verdict counts as a PASS only when the **whole cache line is well-formed** — the same shape Layer 1 requires, lowercase 8-hex hash included. Reading the verdict word and the version out of the field independently would score a hand-typed `PASS hash=nope @x v2` as healthy, and a verdict typed into the provider UI is exactly the bypass this report exists to surface. A well-shaped PASS carrying an unknown version (`v4`, `v0`), or a `v3` line without exactly one well-formed `rp=`, is unhealthy too, since validation rejects both. Whether a `v3` line's perspective is the current one is not judged here: the script cannot know the current perspective, and a PASS from a previous perspective is still valid for a task already at Ready.

   **This score checks the verdict's shape, not its freshness** (`hash_freshness_checked: false` in the output). A task whose AC was hand-edited while keeping a matching-shape `v2` PASS counts as healthy here. That is deliberate: detecting a stale hash means recomputing the review input, and a second implementation of that hash — in a shell script, kept in step with the one in `reviewing-quality` by hand — would drift. A drifted hash does not fail loudly; it reports healthy tasks as stale and stale tasks as healthy, which is worse than not reporting freshness at all. Hash staleness is detected on the paths that go through `reviewing-quality` and therefore use the single implementation: `--deep` here, and the daily health check.

   A `v1` PASS counts as *not* healthy: it was produced under the five-axis rubric and was never evaluated on Fidelity.

   Immediately after v4.0.0 this score drops sharply, because every pre-upgrade Ready task carries a `v1` verdict. That is the migration surfacing itself, not a regression — the score recovers as `--deep` and the daily sweep re-review those tasks. Say so when reporting it, and quote `ready_legacy_v1_pass` alongside the percentage, rather than presenting the drop as new quality debt.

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
if [ ! -d "$SKILL_DIR" ]; then _S="${PWD%%/mnt/*}"; _R="$_S/mnt/.remote-plugins"
  case "$SKILL_DIR" in */plugin_*) _P="plugin_${SKILL_DIR#*/plugin_}"; SKILL_DIR="$_R/$_P"
    if [ ! -f "$SKILL_DIR/$SCRIPT" ]; then _M=$(find "$_R/${_P%%/*}" -path "*/$SCRIPT" 2>/dev/null)
      [ "$(printf %s "$_M" | grep -c .)" = 1 ] && SKILL_DIR="${_M%/$SCRIPT}"; fi ;;
  esac
fi
[ -f "$SKILL_DIR/$SCRIPT" ] || { echo "waggle: skill directory unresolved; $SCRIPT not found. Group health not checked." >&2; exit 1; }
bash "$SKILL_DIR/$SCRIPT" /tmp/monitor_groups.json
```

If the block reports the directory unresolved, say in the report that group health was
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
if [ ! -d "$SKILL_DIR" ]; then _S="${PWD%%/mnt/*}"; _R="$_S/mnt/.remote-plugins"
  case "$SKILL_DIR" in */plugin_*) _P="plugin_${SKILL_DIR#*/plugin_}"; SKILL_DIR="$_R/$_P"
    if [ ! -f "$SKILL_DIR/$SCRIPT" ]; then _M=$(find "$_R/${_P%%/*}" -path "*/$SCRIPT" 2>/dev/null)
      [ "$(printf %s "$_M" | grep -c .)" = 1 ] && SKILL_DIR="${_M%/$SCRIPT}"; fi ;;
  esac
fi
[ -f "$SKILL_DIR/$SCRIPT" ] || { echo "waggle: skill directory unresolved; $SCRIPT not found. Relation health not checked." >&2; exit 1; }
bash "$SKILL_DIR/$SCRIPT" "$IN"
```

If the block exits non-zero for any reason (directory unresolved, `jq` missing, input that
does not parse), say in the report that relation health was not checked. Do not compare
relations by hand.

The output is `{checked, truncated: [{taskId, title}], issues: [{field, issue, taskId,
title, otherId, otherTitle, status, otherStatus, bothClosed, message}]}`, with `field` `parentTask` or `blockedBy` and `issue` `mutual` or
`self_reference`. A mutual pair is listed once. Render them in "Relation Health" below.
Nothing is removed automatically: which direction is real is a person's decision.

## Step 4: Render Report

Format the analysis results as a markdown report. Respond in the user's language.

### Report Structure

```
# Task Health Report — {target_name}
_Generated: {date} | Total: {n} tasks_

## 1. Task Age
Table: Status | Count | Avg Days | Min | Max
Subsection: Top 10 Stagnating Tasks (non-Done, sorted by age desc)

## 2. Task Quality
Table: Status | Description | AC | Exec Plan | Assignee | Executor
  (show percentages, highlight values below 50% as concerning)
Subsection: Tasks Missing Required Fields (title, status, missing fields)

## 3. Blocked Tasks (All Assignees)
Table: Title | Assignee | Priority | Age (days)
  (sorted by age desc, includes tasks from other assignees)

## 4. Executor Ratio
Table: Executor | All | Done | Active (non-Done)
  (show both counts and percentages)
  Compute AI ratio = ai / total

## 5. Acknowledgment Status
Table: Title | Assignee | Issuer | Unacknowledged Days | Status
  (tasks where Acknowledged At is null, assigned by someone else, sorted by age desc)
  Show count: "N tasks not yet acknowledged by their assignee"

## 6. Quality Debt
**Ready Health Score**: {pct}% (Ready tasks with cached Reviewer PASS / total Ready)

### Unresolved placeholders ({count})
Table: Title | Status | Age (days) | AC/EP Preview
  (tasks where AC or EP contains [DRAFT-AC] / [DRAFT-EP] / [NEEDS-REFINE] / [INFERRED] and status is not Blocked / Done / Cancelled)
  Each row names the field the marker was found in (`placeholder_field`) and previews that field, not AC unconditionally — a marker sitting only in EP would otherwise be shown with unrelated AC text.

### EMPTY_AC_READY_PLUS ({count})
Table: Title | Status | Age (days)
  (Status in {Ready, In Progress, In Review} with empty Acceptance Criteria)

### EMPTY_EP_READY_PLUS ({count})
Table: Title | Status | Age (days)
  (Status in {Ready, In Progress, In Review} with empty Execution Plan)

### STUB_INGEST_AGED ({count})
Table: Title | Tags | Age in Backlog (days)
  (tagged ingesting-messages or stub-import, Backlog ≥3 days)

### LIKELY_NON_TASK ({count})
Table: Title | Status | Age (days)
  (title regex match + <100 char description + empty AC + empty EP — calendar-like leakage)

### Priority Missing ({count})
Table: Title | Status | Age (days)
  (non-Done / non-Cancelled tasks without a Priority set)

### Test Tasks ({count})
Table: Title | Status | ID
  (titles matching test-task placeholder patterns — suggest cleanup)

### 🚀 Quick Action
If any of the above counts are > 0, include copy-paste-ready commands that
batch-invoke the relevant remediation skill:

    Invoke the `planning-tasks` skill in batch mode for: <id1>, <id2>, ...
    Invoke the `managing-tasks` skill to archive: <likely_non_task_ids>

Also emit an emphasized banner when DRAFT or EMPTY_*_READY_PLUS counts have remained
stagnant for 2+ weeks:

    ⚠️ Quality debt has been stagnant for 2+ weeks. Consider running the
    batch planning command above.

(Historical comparison is a future enhancement; for now the banner is
based on the caller's judgment.)

### --deep mode (v2.8.0+, opt-in, default OFF)

If the user invokes `/monitoring-tasks --deep`, additionally batch-invoke the
`reviewing-quality` skill in live cache-aware mode for all Ready+ tasks. Most
tasks return from cache (PASS); only tasks with empty / stale cache pay the
live Reviewer cost. A PASS produced under a previous review perspective
(`perspective_current: false`) is a cache hit here too and is not rewritten;
list its count separately. Display the resulting Reviewer verdicts in an additional
section "Reviewer-flagged tasks" with the same Quick Action remediation
commands. Default `monitoring-tasks` invocation does NOT invoke the Reviewer
(no LLM cost, no latency).

## Recommendations
```

### 5. Hierarchy Health

Detect parent/subtask status inconsistencies:

- **Stale parents**: Parent tasks where all subtasks are Done but the parent is not Done (cascading may have failed)
- **Orphaned Done parents**: Parent tasks marked Done that have non-Done subtasks (inconsistent state)
- **Deep nesting violations**: Any task whose parent also has a parent (3+ level — should not exist if validation is working)

Report as a table: Title | Issue | Parent/Subtask | Suggested Fix

### 6. Group Health (only when Group Anchor exists)

From the group check output. One table: Title | Issue | Anchor | Suggested Fix. Suggested
fixes: choose another anchor or clear Group Anchor (`anchor_cancelled`, `anchor_missing`),
re-run when the anchor can be fetched (`anchor_unverified`), point members to the
top anchor (`chain`, `cycle`), clear Group Anchor (`self_reference`, `grouped_subtask`),
keep one anchor (`multiple_values`). If `checked` is 0, omit the section.

### 7. Relation Health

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

### Recommendations Guidelines

Generate 3-5 actionable recommendations based on findings. Focus on:

- **Stagnation**: Tasks sitting in Ready/Backlog for 7+ days without progress
- **Quality gaps**: Statuses where Acceptance Criteria or Execution Plan fill rates are below 50%
- **Blocked accumulation**: Blocked tasks older than 5 days, especially those blocking the target user
- **AI delegation opportunity**: If human executor ratio is above 70%, suggest reviewing Ready tasks for AI-executable candidates
- **Unset executors**: Tasks in Ready/In Progress without an Executor assigned
- **Unacknowledged tasks**: Tasks not seen by assignee for 2+ days — suggest sending a reminder or Slack notification
- **Quality debt (retroactive)**: If the unresolved-placeholder count or Priority missing count is non-zero, surface the copy-paste command shown in section 6 so the user can run `planning-tasks` in batch. Keep this a user-initiated suggestion — do not auto-dispatch, to avoid bulk side-effects.
- **Test task cleanup**: If test tasks are detected, list them and ask the user to cancel or delete them.
