---
name: planning-tasks
description: >
  Generates or refines Acceptance Criteria and Execution Plans for tasks.
  Single task or batch mode. Ensures tasks are executable at agent-autonomous quality.
  Asks the user only what planning cannot find out.
  Use this skill whenever the user wants to plan, prepare, refine, or improve
  a task before execution — including writing AC, execution plans, or making
  tasks ready for autonomous agents.
  Triggers on: "plan task", "refine task", "generate AC", "write execution plan",
  "plan all tasks", "auto-plan", "prepare task", "improve task", "batch plan".
user-invocable: true
---

# Waggle — Task Planning

Turn a task into something its executor can do and check without asking back: Acceptance Criteria (AC) that
say what counts as done, and an Execution Plan that says how to get there. The person who issued the task
decides what it is for; planning finds and writes down the rest, and never makes up a fact or a decision to
fill a gap.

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

Invoke the `loading-custom-instructions` skill with key `task-creation`. The project's own rules it returns
(for example "AC must use Given/When/Then") shape the **content** of AC, Execution Plans and Priority. They
never override validation, and never decide a status change or anything destructive.

## Which Tasks

- **One task**, named by title, ID, or description: find it in the Tasks DB and make sure it is the one meant.
- **Several** ("plan all Backlog tasks"): query by the filter the user gave.
- **A list of task IDs from another skill**: plan each of them.

One task goes through "Planning a Task". Several go through the same steps, with the differences in "Several
Tasks at Once".

## What Must Hold

- **Nothing is saved that the user has not accepted**, except the `[Hearing]` template below.
- **A line nobody confirmed stays marked.** A line with `[INFERRED]` is an assertion that traces neither to the
  issuer nor to a source. It keeps the task out of Ready until someone who knows has answered.
- **Ready needs a PASS, in the same write.** Set Status to Ready only with the `verdict_string` that
  `reviewing-quality` returned, in the `Quality Verdict` property of the same provider update. The provider
  guard refuses a Ready write without one.
- **The user's wording is the intent.** When it does not pass the review, restate it as criteria that can be
  checked. Do not ask them to phrase it better.
- **The requester's original text is not touched.** A `## Original request (verbatim)` section in the
  Description is what the spec is later judged against.
- **Ending at Backlog is a valid result.** An unanswered question is a dependency, not a failure to hide.

## Planning a Task

### Tasks titled `[Hearing]`

These only ask one person one thing, so the plan is always the same. Save these two fields at once and leave the
Status as it is: no agent, no question, and no review, which judges this fixed text differently each time. Say
that it is planned. When the user wants it at Ready, invoke the `managing-tasks` skill for that.

- **AC**: `"Confirm with {person} about {topic_from_title}. Record response in Agent Output. Update Status to Done when confirmed."`
- **Execution Plan**: `"1. Contact {person} via messaging tool\n2. Ask about: {topic}\n3. Record response in Agent Output\n4. Update Status to Done"`

### 1. Get a draft

When the task says nothing to plan from (a bare "fix bug"), ask what needs to happen before spending an agent
on it, and add the answer to the Description. If the user has no answer, leave the task as it is.

Otherwise spawn the `task-planning-agent` with the Title, Description, Context, any AC and Execution Plan the
task already has, Working Directory, Repository, Executor, and the project's own rules. It judges by itself
whether to look at a codebase; a filled Repository does not make something a code task. It cannot talk to the
user: whatever it could not settle comes back in the `open_items` of its Draft Metadata.

### 2. Settle what is open

When the draft reports `requires_issuer_decision: true`, ask the user about every entry of `open_items`,
together in one round, before the review. A review cannot replace this: it judges the draft, not whether the
issuer made the choice in it.

- **A fact** (`type: fact`): ask Yes / No / Unknown in the user's own vocabulary, or ask for the value when the
  value is what is missing.
- **A choice of route** (`type: means`): show every route with its trade-offs, say that the list may be
  incomplete, and accept "none of these / needs investigation".

An `## Interpreted task` section that ends with "Not yet confirmed by the issuer." is such a fact too, also when
the draft does not list it: show how it reads the original request, and ask whether that is right. When it is, take
that sentence out of the Description in the same write as the plan; when it is not, correct the section and draft
again. Until then the task stays at Backlog.

**Recommend no answer in either case.** A guess was once offered as the "(Recommended)" option, the issuer
picked it, and it became an approved requirement that was wrong.

With the answer:

| Answer | What to do |
|---|---|
| Confirmed as drafted | Remove `[INFERRED] ` from the line and record the line in the Confirmation Log block on `Context` (format owned by the `reviewing-quality` skill), so the review can see where it comes from |
| Another value or route | Rewrite the lines it affects from the user's words and log them the same way. If it changes the plan as a whole, run the agent again with the answer |
| No, and no correct value given | Take the line out with everything that depends on it, and ask what is right |
| Unknown | See below |

**When the user does not know**, do one of these instead of writing something plausible:

- leave the line marked and the task at Backlog
- make a task for whoever can answer, and block this one on it
- when the executor can find it out, make it a checking step in the Execution Plan instead of a claim
- when it only shows during the work and stopping to ask is impossible or unsafe, get a rule from the user: "if
  X then A, otherwise B; stop and escalate if Y"

### 3. Show it

Show the AC and Execution Plan and ask `[Accept] [Edit] [Skip]`. Ask this together with the open items when
there are any, so the user is asked once. Skip leaves the task unchanged.

### 4. Review and save

Invoke the `reviewing-quality` skill in `live` mode **for promotion** on what was accepted, and act on its
verdict:

| Verdict | What to do |
|---|---|
| `PASS` | Invoke the `validating-fields` skill for `"Ready"`. When valid, save AC, Execution Plan, Status = Ready and the `Quality Verdict` in one update |
| `NEEDS_REFINEMENT` | Show the gaps and suggested fixes, and ask `[Refine now] [Save anyway]` |
| `REJECT` | Show the gaps and suggested fixes, and ask `[Regenerate with fixes] [Save as-is]` |
| `UNREVIEWED` | The review itself failed. Save what was accepted, keep Backlog, and tell the user why, so they can try again |

**Refining:** the gaps are usually things only the requester knows (who approves, what the brief is). Ask one
concrete question for each of those. A gap the review already gave a complete fix for needs no question. Then
run the agent again with the answers, the user's own wording marked as authoritative intent, and the fixes;
settle its open items; and review again. Go on until it passes or the user prefers to save it as it is.

**Saving without a PASS:** Status stays Backlog, and AC and Execution Plan get the `[NEEDS-REFINE]` prefix.
`reviewing-quality` keeps the verdict and the findings on the task, so a later session can continue from there.

## Several Tasks at Once

The point is that the user confirms once, without anything slipping through that they should have seen.

1. **Draft** in order of Priority, at most 5 `task-planning-agent`s at a time, started in one message so that
   they run in parallel. An agent that fails or times out does not stop the others.
2. **Show all results together**, one line per task, and offer `[Accept all OK] [Review one by one] [Skip all]`:

   ```
   Planning results (5 tasks):
   1. [OK]          "API endpoint"  — AC: 4 criteria, Plan: 6 steps
   2. [OK]          "Fix auth bug"  — AC: 3 criteria, Plan: 4 steps
   3. [NEEDS INPUT] "Refactor DB"   — "Which tables are affected?"
   4. [DECISION]    "Write blog"    — AC: 5 criteria, Plan: 7 steps — 1 line needs your decision
   5. [FAILED]      "Update docs"   — agent error: timeout
   ```

   **"Accept all OK" covers only `[OK]` tasks.** A draft that reports `requires_issuer_decision: true`, or still
   carries a reserved marker (`[DRAFT-AC]` / `[DRAFT-EP]` / `[NEEDS-REFINE]` / `[INFERRED]`), is never `[OK]`:
   the review runs after this confirmation, so nobody else would catch it. List such tasks with their question,
   and settle them one by one afterwards.
3. **Review** the accepted ones with the `reviewing-quality` skill in batch mode **for promotion**, and save each
   by its verdict as in "Review and save". Do not refine in a loop here: a task without a PASS is saved at
   Backlog with `[NEEDS-REFINE]`, and the user can plan it on its own later.

## Summary

End with how many tasks were planned, how many are now Ready, and for each of the rest, the title and what it
is waiting for.
