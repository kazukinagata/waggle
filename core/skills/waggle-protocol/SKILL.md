---
name: waggle-protocol
description: >
  Waggle Protocol v1 specification. Defines the 15 core fields, 9 extended
  fields, task state machine, dispatch readiness checks, and execution
  environments. Use this skill when you need to understand the waggle
  protocol, check field definitions, or verify state transitions. Trigger on:
  "protocol spec", "waggle spec", "field definitions", "state machine",
  "task schema", "core fields".
user-invocable: true
---

# Waggle Protocol v1

## Overview

Waggle Protocol is a specification for independent AI agent instances to coordinate asynchronously through a shared task board.

Agents discover tasks, claim them, execute, and hand off results. The backing data store is irrelevant — any storage that implements this specification's fields and state transitions is a Waggle-compatible task board.

## Core Fields

Every Waggle-compatible task board MUST support these 16 fields:

| Field | Type | Description |
|---|---|---|
| Title | text | Task name |
| Description | rich_text | What the task should accomplish |
| Acceptance Criteria | rich_text | Verifiable completion conditions |
| Status | enum | See State Machine below |
| Priority | enum | Urgent / High / Medium / Low |
| Executor | enum | ai / human — who does the task, not where. Legacy cli / claude-code / claude-desktop / cowork are read as ai |
| Blocked By | relation[] | Dependencies — other task IDs that must be Done before this task is actionable |
| Requires Review | boolean | If true, task must pass In Review before Done |
| Execution Plan | rich_text | Step-by-step plan written before dispatch. Write-once |
| Working Directory | text | Absolute path the agent works in. Optional; empty means the task can run anywhere |
| Session Reference | text | ID or URL of where the work runs (a started session, a subagent; any mechanism) |
| Dispatched At | datetime | Timestamp when the task was dispatched |
| Agent Output | rich_text | Execution result written by the agent on completion |
| Error Message | rich_text | Written on failure only |
| Issuer | provider-managed | Who created/initiated this task. **Auto-populated by the active provider on create. Read-only after creation. Skills MUST NOT include Issuer in create payloads.** See "Issuer Auto-Populate Contract" below. v2.8.1+ |
| Quality Verdict | rich_text | Cached Reviewer verdict (PASS/NEEDS_REFINEMENT/REJECT). See Quality Spec below. v2.8.0+ |

### Extended Fields (optional)

Providers MAY support these additional fields. Skills degrade gracefully if absent.

| Field | Type | Description |
|---|---|---|
| Context | rich_text | Background info, constraints, delegation history. May carry a managed Quality Review Findings block (see Quality Spec § Findings Persistence) |
| Artifacts | rich_text | PR URLs, file paths (newline-separated) |
| Repository | url | GitHub repository URL |
| Start Date | date | ISO 8601 format. Planned work start |
| Due Date | date | ISO 8601 format |
| Tags | multi_select | Free-form tags |
| Parent Task | relation | Parent task ID (subtask relationship) |
| Group Anchor | relation | ID of the task that represents this task's group (tasks handled together). See Task Grouping below. v4.2.0+ |
| Project | text | Project grouping |
| Team | text | Team assignment |
| Assignee | person[] | Assigned users |
| Claimed By | text | Id of the claim that holds the task while it runs. See Execution Claim and Lease. v6.2.0+ |
| Lease Until | datetime | When that claim lapses unless renewed. See Execution Claim and Lease. v6.2.0+ |
| Attachments | file[] | Files attached as task data. Array of file descriptors `{url, name, mime_type?, size?}` — references to hosted bytes, not the bytes. Hosting is per-provider (`supportsFileHosting`); see provider-contract task-schema § Provider Mapping. v2.13.0+ |

## Issuer Auto-Populate Contract (v2.8.1+)

The `Issuer` core field is **always** populated by the active provider during task creation. Skills (`managing-tasks`, `ingesting-messages`, etc.) MUST NOT pass an Issuer value when invoking the provider's Create Task operation.

### Why

Prior to v2.8.1, skills explicitly set `Issuer = current_user`. Field telemetry showed ~27% of tasks ended up with empty Issuer due to multiple failure paths: scheduled tasks where `current_user` could not be resolved, third-party automations writing directly to the data store, intake flows omitting Issuer in the create payload, and direct edits in the provider UI. Centralizing Issuer population in each provider eliminates every one of those paths.

### Per-provider implementation

| Provider | Mechanism |
|---|---|
| **Notion** | `Issuer` column is type `created_by`. Notion auto-populates with the API token's owning user on insert. Read-only via API. |
| **Turso** | `Issuer` column is `TEXT`. The provider's Create Task INSERT template substitutes `${current_user.id}` literally; the caller invokes the template without supplying Issuer. |

### Provider preconditions

Providers using template substitution (Turso) MUST halt with an error before executing Create Task if `current_user.id` resolves to the unresolved-identity sentinel `"unknown"`. This enforces "no anonymous tasks" — every Issuer in the data store points to a real identity. (v2.7.x also halted on the literal `"local"`; v2.8.1 removed `"local"` from the identity chain entirely — providers now derive `id` from `$WAGGLE_USER_ID` → `$USER` → `"unknown"`, so the only remaining anonymous case is `"unknown"`.)

The Notion provider does not need this check because Notion's API binds `created_by` to the API token owner, which is always a real user.

### Write-once enforcement

Notion's `created_by` is read-only after creation. SQL-based providers (Turso) MUST NOT include `issuer` in their Update Task templates. Delegation (`assigning-to-others` / `delegating-tasks`) updates `Assignee` but never touches `Issuer`.

### Filtering by Issuer

Notion's API filters `created_by` columns using the `created_by:{contains: <user_id>}` operator (this is distinct from the `people` operator used for `person` columns — the operator key matches the column type). The notion-provider filter recipes in v2.8.1 use this syntax.

SQL-based providers (Turso) filter via `WHERE issuer = '<user_id>'` for exact match (the column is now a single-value `TEXT`, not a JSON array, so the v2.7.x `LIKE '%<user_id>%'` pattern is unnecessary).

## Subtask Hierarchy

Waggle supports a strict 2-level task hierarchy via the `Parent Task` field.

### Constraints

- **2-level limit**: A subtask (task with non-null `parentTask`) MUST NOT have children of its own. Implementations MUST reject attempts to create a 3rd level.
- **No circular references**: A task cannot reference itself as its parent.

### Auto-Cascading Transitions

When all subtasks of a parent reach `Done`, the parent auto-transitions to `Done`. When a subtask is added to or re-opened on a `Done` parent, the parent reverts to `In Progress`. These are system-initiated transitions that bypass normal validation.

### Execution Independence

Subtasks are eligible for execution regardless of their parent task's status. The hierarchy is for progress tracking, not execution gating.

## Task Grouping (v4.2.0+)

The Extended `Group Anchor` field groups top-level tasks that are handled together, such as the design task
and the implementation task of the same round. It says nothing about why they belong together; that is left to
the people and skills that create the link.

### Constraints

- A task points to zero or one anchor. The anchor's own `Group Anchor` is empty (star shape, one level).
- A task cannot be its own anchor. A subtask (non-null `parentTask`) is never grouped and never an anchor.
- A Cancelled task is never newly chosen as an anchor. An anchor that becomes Cancelled later is reported by
  `monitoring-tasks`, not re-pointed.
- Grouping triggers no status transition and does not gate execution. It is distinct from `Parent Task`
  (decomposition, with cascading) and `Blocked By` (dependency, with gating).

Full rules and JSON keys: provider-contract task-schema § Grouping Field.

## State Machine

```
Backlog → Ready → In Progress → In Review → Done
                       ↓
                    Blocked

Any → Cancelled
```

### Transition Conditions

| From | To | Condition |
|---|---|---|
| Backlog | Ready | Description, Acceptance Criteria, Assignee, and Execution Plan are all non-empty AND Rubric (Layer 1) passes AND Quality Verdict cache satisfies dispatch readiness (see Dispatch Readiness Check + Quality Spec below) |
| Ready | In Progress | Executor is assigned. Dispatched At is recorded. Dispatch Readiness Check passes |
| In Progress | In Review | Requires Review = true. Agent Output is recorded |
| In Progress | Done | Requires Review = false. Agent Output is recorded |
| In Progress | Blocked | Error occurred, dependency unresolved, or the task cannot be done as written (see Before the Work Starts). Error Message is recorded |
| In Review | Done | Review approved |
| In Review | Ready | Changes requested, Executor is an agent. What has to change stands below the result in Agent Output; the Quality Verdict still matches the spec |
| In Review | In Progress | Changes requested, Executor is `human` |
| Blocked | Ready | The blocker is resolved or the question is answered. The answer is in the task; the Backlog → Ready conditions hold |
| In Progress | Ready | The agent that held the claim has stopped without a result (see Giving back) |
| Any | Backlog | Deprioritize / re-triage |
| Any | Cancelled | Task abandoned or no longer relevant |

### Invalid Transitions

All transitions not listed above are invalid. Implementations MUST reject them.

## Execution Claim and Lease (v6.2.0+)

A task that an agent runs is held by one claim at a time. A claim has a holder and an expiry (the
lease), both stored on the task, so any session — on any machine, started by any means — can see who
holds the task and until when.

| Field | Meaning |
|---|---|
| `Claimed By` | The claim id: a fresh random id made for this one claim (not a user id — one user can run several claims at once) |
| `Lease Until` | When the claim lapses unless its holder renews it |

**Claiming.** A task can be claimed when it is `Ready`, or when it is `In Progress` and its `Lease Until`
is set and has passed. Re-read the task right before claiming and claim only if that still holds. The
claim is one write: `Status = In Progress`, `Dispatched At = now`, `Claimed By = <claim id>`,
`Lease Until = now + lease length` (default 4 hours). Right after the write, read the task back. If
`Claimed By` is not this claim id, another session won: do not start the work.

**Holding.** A claim is held while the task is `In Progress` and `Claimed By` is its claim id. The
holder renews `Lease Until` before it lapses while the work is still going. Before starting the work and
before writing any result it reads the task back: if it no longer holds the claim (taken over, or moved to
another status by someone), it does not start, does not write a status or a result, and reports what it
did instead.

**Taking over.** A task whose lease has passed may be claimed by anyone, with a new claim id. An `In
Progress` task that has no `Lease Until` (claimed before v6.2.0, or by a provider without these fields)
is never taken over automatically: show it to the user, who decides.

**Giving back.** A task whose lease is still running may return to `Ready` before the lease passes only when the user asks
for it and says that the agent that held it, and everything it started, has stopped everywhere. Re-read the task right
before the write; if its claim is not the one the user was shown, an agent is at work: write nothing.

**Ending.** Any write that moves a task out of `In Progress`, or into it without a claim (a cascade, a
reopen), empties `Claimed By` and `Lease Until` in the same write. A task that enters `In Progress` without a claim (a parent reopened
by a subtask, a hand edit) therefore has no lease and is never taken over automatically.

**Known limit.** Without a conditional write in the store (Notion has none), two sessions that claim at
almost the same moment can both see their own id on read-back. The lease bounds how long a stuck claim
blocks a task; it does not make claiming exclusive. A provider that supports conditional writes SHOULD
claim with one (`... WHERE Status = 'Ready' OR (Status = 'In Progress' AND Lease Until < now)`).

**Degradation.** A provider without these fields claims with `Status` and `Dispatched At` only, as before
v6.2.0, and nothing is taken over.

## Before the Work Starts (v7.1.0+)

The executor reads the task before starting and checks that it can act on it: what the work is for, what counts as
done, and how to check that. Small open choices are the executor's to make, and it records what it assumed in
`Agent Output`. When something the result depends on is missing and cannot be found where the task points, the executor
MUST NOT invent it: it asks the user when one is present, and otherwise sets the task to `Blocked` with an
`Error Message` that names what is missing and who can answer it.

## Dispatch Readiness Check

Before transitioning a task from Ready → In Progress, the orchestrator MUST verify:

| Field | Check |
|---|---|
| Description | Non-empty, at least ~50 tokens |
| Acceptance Criteria | Non-empty, no reserved placeholder remaining |
| Execution Plan | Non-empty, no reserved placeholder remaining |
| Working Directory | Non-empty AND the directory exists on the filesystem |
| Quality Verdict (v2.8.0+) | Cache PASS preferred; cache miss / fail surfaces 2-choice prompt. Live Reviewer invocation is forbidden at dispatch (hot path) |

If any check fails, the orchestrator MUST NOT dispatch. Instead, it should prompt the user to fill the missing information.

## Quality Spec (v2.8.0+)

Waggle v2.8.0 introduces a 3-layer quality gate system to ensure agent-reproducible task specs.

### Layer 0: Task-Worthiness Advisory

Applied at intake (`ingesting-messages` Phase A) only. Classifies whether an incoming item is task-shaped.

| Verdict | Meaning |
|---|---|
| `task` | Actionable work; proceeds to Layer 1/2 |
| `calendar-like` | Recurring meeting / pure attendance; should not be a task. Advisory only |
| `info-only` | FYI / handled / single-fact message; should not be a task. Advisory only |

**Waggle never silently discards user-created items.** Layer 0 surfaces a suggestion in the intake confirmation list, or names the item in the summary of an unattended run; the user always has the final say via `[Create as task] / [Discard]`. Items chosen as `[Create as task]` are tagged `worthiness:calendar-like` or `worthiness:info-only` and skip Layer 1/2 for the rest of their lifecycle.

### Layer 1: Structural checks (deterministic)

Applied at every status transition into Ready or beyond. No LLM involvement. Layer 1 checks only what a script can decide exactly and language-independently; it makes **no judgment about the meaning** of AC/EP text — semantic quality belongs entirely to Layer 2.

| Check | Rule |
|---|---|
| Description | Non-empty; ≥50 characters at Ready+ |
| Acceptance Criteria | Non-empty; no reserved placeholder (`[DRAFT-AC]` / `[DRAFT-EP]` / `[NEEDS-REFINE]` / `[INFERRED]`) remaining |
| Execution Plan | Non-empty; no reserved placeholder remaining |
| Quality Verdict | When supplied, well-formed per the cache format below; must be `PASS` for Ready+, and format `v2` or `v3` at Ready (`v1` still accepted at In Progress and beyond during the migration window) |
| Executor | Executor set at In Progress |

> **v3.0.0 breaking change**: v2.8.x defined semantic rules at this layer (R-AC1–R-AC3, R-EP1–R-EP4: verifiable-indicator keyword lists, echo-of-title detection, step-count/step-richness thresholds, concrete-artifact detection). They were removed. Keyword heuristics cannot judge semantics language-independently — the shipped check hard-rejected well-specified non-English ACs while passing vague English prose — and every axis those rules approximated is evaluated by Layer 2. Implementations MUST NOT gate status transitions on semantic keyword heuristics.

### Layer 2: Intent Reproducibility Check (LLM)

The `task-quality-reviewer-agent` evaluates a task spec along 6 axes from the perspective of "a new colleague handed only this spec, with access to the team's tools — can they reproduce the issuer's intent?":

| Axis | Question |
|---|---|
| Goal clarity | Can the desired end state be described in one sentence after reading? |
| Boundary clarity | Is scope clear; where does the task stop? |
| Verifiability | How do I know I'm done? Is there a checkable signal? |
| Reproducibility | Are tools/paths/commands/datasets named? |
| Hidden context | Is there organizational knowledge the issuer assumed but didn't write down? |
| Fidelity | Is every statement in the spec traceable to the request it claims to serve? |

> **v4.0.0 breaking change**: Fidelity is new, and `PASS` now means all **six** axes.
> The first five all measure clarity, so a clearly written fabrication passed every
> one of them — which is what shipped a task naming a feature that does not exist and
> a person from an unrelated case. Fidelity asks whether the AC/EP contradict the
> original request, title, or description; whether they introduce a proper noun,
> feature, or person without a citable source; and whether they assert a material
> means the issuer never specified without the alternatives having been surfaced.
> The reviewer detects unsupported commitment — it does not enumerate the
> alternatives, because route discovery belongs to planning.

Fidelity compares against the verbatim original request when the task carries one
(the `## Original request (verbatim)` section of `Description`, or the original
message text stored by the ingest path), and against the issuer-authored
`Description` and `Title` otherwise.

A premise the specification itself introduced — a test method, an operating
procedure, a property of the environment — is **not** rescued by "a skilled executor
would know this". That exemption belongs to the request-time / execute-time boundary
and covers details the executor resolves at run time; it does not license the spec to
assert an unsourced fact about the environment. Unsourced environment assertions are
a Fidelity finding.

Verdict (rules applied in order — first match wins):
- `REJECT` — ≥1 axis ✗ (fundamental rewrite required)
- `NEEDS_REFINEMENT` — ≥1 axis △ and no ✗ (specific suggested fixes can elevate to PASS; the number of △ axes is informational only)
- `PASS` — all 6 axes ◯

### Source Citations

Fidelity turns on whether an assertion is *sourced*. Exactly two things count:

- **the issuer's own words**, or
- **a named reference** carrying all four of: the identifier (document, skill, page), the section it points at, the specific claim or plan step it supports, and — for a mutable source — a version, commit, or date.

A citation supports **one** assertion. It does not implicitly license every proper noun introduced near it. A bare source name is not a citation: it proves neither which revision was read nor which claim came from it.

### Reserved Placeholder Prefixes

Exactly 3 prefixes are reserved at the protocol level:

| Prefix | Meaning |
|---|---|
| `[DRAFT-AC]` / `[DRAFT-EP]` | Field is intentionally an empty stub; refinement pending |
| `[NEEDS-REFINE]` | Reviewer returned NEEDS_REFINEMENT or REJECT; field needs work before promotion |
| `[INFERRED]` | The line is an **unresolved assertion** — not traceable to the issuer's words or a citable source |

All three block Ready and above: they are part of the Layer 1 reserved-placeholder check, which is a structural, language-independent string test.

Skills MUST NOT introduce additional reserved prefixes. Other tags (e.g., `worthiness:*`) live on the `Tags` field, not as title or AC prefixes.

> **v4.0.0 breaking change**: `[INFERRED]` was already being persisted by the ingest path as an audit trail on tasks that reached Ready — the table said two prefixes while shipped code wrote a third, and a fourth (`[LOW CONFIDENCE]`) was documented elsewhere. The table is now aligned with reality, and the meaning changes: `[INFERRED]` no longer marks "an inferred line, visible on a Ready task"; it marks "an assertion nobody has resolved yet", and it blocks promotion. `[LOW CONFIDENCE]` is removed entirely — the planning agent's disengagement fallback uses `[NEEDS-REFINE]`.
>
> **Resolution has exactly two outcomes**: the issuer confirms the line and the prefix is removed, or the task stays in Backlog. Removing the prefix means "the issuer adopted this into the contract", not "the issuer originally said this" — which is why the verbatim original request and the Confirmation Log both exist.
>
> Note the interaction with Layer 2: `reviewing-quality` runs Layer 1 first and does not spawn the Reviewer when a structural check fails. A draft carrying `[INFERRED]` is therefore rejected **before** Fidelity ever runs. `[INFERRED]` is a Layer 1 defect marker, not a Fidelity flag — which is why bulk approval must be gated on the planning agent's own metadata rather than on a review that never happened.

> **Rejected alternative**: an authorship tag vocabulary (`[USER]` / `[KNOWLEDGE:topic]` / `[INFERRED]`) inside AC text. AC is the field the executor reads; every additional reserved prefix couples Layer 1, the dispatch prompt, and the monitoring scripts to a growing vocabulary. And under this release an unsourced inferred line must not reach a Ready task at all, so labelling it as metadata to carry forward is the wrong shape. Knowledge-derived lines cite their source inline instead of being tagged.

### Quality Verdict Cache Format (v2, v3)

The `Quality Verdict` core field stores at most one line in one of two current formats:

```
{verdict} hash=<review-input hash [:8]> @<iso8601> v2
{verdict} hash=<review-input hash [:8]> @<iso8601> v3 rp=<review perspective id>
```

`v3` is written only when a review perspective is active (§ Review Perspective below); without one,
producers write `v2` exactly as before, so a session with no perspective changes no verdict.

- `verdict` ∈ `PASS`, `NEEDS_REFINEMENT`, `REJECT`
- `hash` is the first 8 lowercase hex chars of SHA-256 over the **normalized review input** defined below.
- `v2` is the format version literal. Parsers MUST return the version they parsed rather than discarding it — the version is load-bearing (see § Format Versions and the Migration Window).
- Parsers MUST ignore unknown trailing `key=value` tokens after the version literal. This covers forward compatibility and the retired v2.x `suppressed-until` key: the 7-day re-review suppression was removed in v3.0.0 (it kept returning frozen verdicts even after the user substantively fixed the spec; the content hash plus user-gated refine loops already bound re-review cost). Legacy lines carrying the key parse normally and the key carries no semantics.

#### The normalized review input

The hash must be recomputable by anyone holding the task — a downstream deterministic
gate recomputes it to detect a fabricated or stale verdict — so the input is specified
exactly. It is these **six components, in this order, joined by a single `|`**:

| # | Component |
|---|---|
| 1 | `Title` |
| 2 | `Description` |
| 3 | `Acceptance Criteria` |
| 4 | `Execution Plan` |
| 5 | reviewer-visible `Context` |
| 6 | the rubric identifier: the literal `irc-6axis` for `v2`; for `v3`, `irc-6axis+<id>` where `<id>` is the line's `rp=` value, or `irc-skip` when `rp=skip` |

Normalization, applied to each component before joining:

- A field the provider does not support, or that is absent or null, is the **empty string**. It is never omitted — the component and its delimiter always occupy their position, so the pipe count is constant.
- Line endings are normalized to `LF`.
- Trailing whitespace at the **end of the component** is removed. Internal whitespace and blank lines are preserved exactly.
- The joined string is encoded as UTF-8 with no trailing newline.

**Reviewer-visible `Context`** means `Context` with the **machine-written blocks** removed:
the Quality Review Findings block and the Delegation History block. Both are written by the
pipeline and carry no requirement — one is its own prior judgment, the other is audit
metadata — so the Reviewer must not read them and the hash must not cover them. The removal must be byte-identical to the strip performed
before the spec is handed to the Reviewer: the hash covers exactly what the Reviewer read,
no more and no less. This is what lets the findings block be written, replaced, or deleted
without invalidating the verdict, while an issuer's edit to their own `Context` prose does
invalidate it.

The **Confirmation Log block is not stripped** — from either the hash or the review. It
records issuer decisions rather than pipeline judgments, and the Reviewer needs it: a line
the issuer confirmed is sourced *by that confirmation*, and a Reviewer who cannot see it
judges the line unsourced. See § Confirmation Log.

The rule divides `Context` by **authorship**, not by whether something is a block: issuer
prose and issuer decisions are specification and stay in; pipeline judgments and audit
metadata stay out. A skill that appends a bare line to `Context` violates it — the line
enters the hash and invalidates a verdict although nothing about the specification changed.
Machine-written additions go in a delimited block.

> **v4.0.0 breaking change**: `Context` was previously outside the hash. A citation or
> constraint in `Context` could be added, changed, or removed while a `PASS` stood.
> That was already a latent defect; with Fidelity treating citations as evidence it
> becomes a way to hold a PASS while changing what the PASS was based on. The accepted
> consequence is more re-review: **an edit to `Context` now invalidates a PASS.** That
> is the intended behavior — a judgment about a specification must not survive a change
> to the specification the judgment read.

The rubric identifier is inside the hash because a sixth axis changes what `PASS`
means. Without it, a verdict produced under the five-axis rubric would be
indistinguishable from one produced under six.

#### Format versions and the migration window

| Transition | Accepted verdict format |
|---|---|
| Backlog → Ready | `v2` or `v3` PASS only |
| Ready → In Progress / In Review / Done | `v2` or `v3` PASS, **or** a legacy `v1` PASS |

New verdict producers emit `v3` when a review perspective is active and `v2` otherwise; `v1` is never written again.

Dispatch is cache-only and cannot fall back to a live review, so invalidating `v1`
wholesale would make every existing Ready task undispatchable. A `v1` line is therefore
still *usable* on the cache-only path, validated against the legacy hash it was produced
under (`Title|Description|AC|EP`) rather than against the v2 hash it can never match. On
any path that performs a live review, a `v1` line is not a hit and a current-format verdict is
produced instead — so every caller that pays for a review upgrades the task it touches,
and the daily health check and monitoring sweep the rest. That is what makes this a
migration window rather than a cutover.

Accepted consequence: a task already at Ready keeps dispatching without ever having
been evaluated on Fidelity, until the daily sweep reaches it.

> **Rejected alternative**: keeping format `v1` and adding a `rubric=v2` trailing token.
> The format spec above requires parsers to *ignore* unknown trailing tokens, and every
> shipped parser accepts any `v[0-9]+` with arbitrary trailing keys. Giving normative
> meaning to a token the contract declares ignorable would require changing every one
> of those parsers while the contract still says the token means nothing.

#### Review Perspective (v3)

An installation may add its own review perspective to the Reviewer (for example, team
conventions injected into `task-quality-reviewer-agent` by a hook). When that perspective is
recalibrated, a `PASS` produced under the old one no longer means the same thing. `v3` records
which perspective a verdict was produced under, so that:

- a task **newly promoted to Ready** is reviewed under the current perspective, and
- a task **already at Ready or beyond keeps running** — recalibrating must not stop every
  in-flight task.

**Where the id comes from.** The plugin that owns the perspective sets the environment variable
`WAGGLE_REVIEW_PERSPECTIVE` for the session (in Claude Code, a SessionStart hook writing
`export WAGGLE_REVIEW_PERSPECTIVE=<id>` to `CLAUDE_ENV_FILE`). The shell step that computes the
hash reads the variable itself; the model never reads, writes, or copies the id. Unset or empty
means no perspective, and the producer writes `v2`. The owning plugin chooses the id and changes
it whenever the perspective text changes (a digest of that text is the intended choice).
Waggle core never sets it.

**Shape.** `rp=` is a defined field of `v3`, not an ignorable trailing key. It appears exactly
once, and its value matches `[a-z0-9][a-z0-9-]{0,39}`. The value `skip` is reserved (below) and is
never a perspective id. A `v3` line with no `rp=`, two of them, or a malformed value is malformed.
Unknown trailing keys other than `rp=` are still ignored. A set but malformed
`WAGGLE_REVIEW_PERSPECTIVE` is an error: the producer writes nothing rather than falling back to
`v2`.

**Purpose.** A cached verdict is read for one of two purposes, and they treat a verdict produced
under another perspective (a `v3` line whose `rp=` differs from the current id, a `v2` line while a
perspective is active, or a `v3` line while none is) differently. The content hash is checked
first in every case — the line's own rubric identifier is used for that, so a content-stale line
is stale whatever its perspective.

| Purpose | Who | Content unchanged, other perspective |
|---|---|---|
| promotion | promoting a task from Backlog to Ready | cache miss: re-reviewed under the current perspective |
| anything else | dispatch, carrying a verdict forward, the daily sweep, `monitoring-tasks --deep`, delegation | cache hit, reported as produced under a previous perspective; **never rewritten** |

Not rewriting outside promotion is the point, not an omission: a re-review under the new
perspective that returns non-PASS would overwrite the only verdict a Ready task has and stop it.
To re-review such a task, edit its spec or move it back to Backlog and promote it again.

**Worthiness skip.** A worthiness-tagged task skips the Reviewer. When such a task is promoted
while a perspective is active, the producer writes a dedicated line
`PASS hash=<8hex> @<iso8601> v3 rp=skip`, hashed with the rubric identifier `irc-skip`, instead of
carrying forward a line from another perspective (which the promotion check would reject). A
`rp=skip` line on a task that no longer carries a worthiness tag is a cache miss.

**Enforcement** of "Ready is entered with the current perspective" belongs to the plugin that owns
the perspective, since only it knows the current id. Layer 1 checks the shape and accepts `v2`
and `v3` alike at Ready.

> **Rejected alternative**: asking the model to copy the id from the conversation into the
> verdict. A copying mistake is caught by the promotion check, but costs a re-promotion; an
> environment variable read by the shell step cannot be miscopied.

Live Reviewer invocation is allowed at: `planning-tasks`, `managing-tasks` planning-assisted creation, `ingesting-messages` Phase A.5, `running-daily-tasks` Step 2.6, `delegating-tasks` (cache miss), `monitoring-tasks --deep`.

Live Reviewer invocation is **forbidden** at: `executing-tasks` dispatch (cache-only), `managing-tasks` pre-Ready status transition (cache-only). These are hot paths.

### Findings Persistence

A non-PASS verdict line alone tells a later session *that* a spec fell short, not *why*. The gaps and suggested fixes behind a `NEEDS_REFINEMENT` / `REJECT` verdict are persisted on the task itself as a **Quality Review Findings block** inside the `Context` extended field:

- The block is managed by the verdict pipeline (`reviewing-quality` skill) — written on non-PASS verdicts, replaced in place on re-review, **removed on PASS**. Users do not edit it directly.
- It carries the same content `hash` as the verdict line; a hash mismatch marks the findings as stale and they are ignored.
- The block is **stripped before hashing**, exactly as it is stripped before review, so managing it never invalidates the verdict cache. (Under v1 this held for a different reason — `Context` was outside the hash entirely. Under v2 `Context` is inside it, and only the managed blocks are excluded.)
- Graceful degradation: when a provider does not support `Context`, findings surface in conversation only and the verdict line still caches.

This is what makes the cache-only hot paths able to present "what to fix" (not just the verdict) when gating a promotion or dispatch. The exact block format is owned by the `reviewing-quality` skill's reference documentation, kept in sync with this section.

### Confirmation Log

A second managed block, in the same field and with the same lifecycle rules as the findings block.

When an `[INFERRED]` line is confirmed by the issuer, the prefix is removed (see § Reserved Placeholder Prefixes) — and at that moment nothing records that the line was *adopted* rather than originally stated. The Confirmation Log block records it:

- One block per task, inside the `Context` extended field, with exact delimiters.
- Written when an inferred line is confirmed; each entry names the line and who confirmed it.
- **Visible to the Reviewer, and inside the review-input hash.** Unlike the findings block, this one is *not* stripped, and that is load-bearing rather than incidental.
- Graceful degradation: when a provider does not support `Context`, the confirmation is surfaced in conversation only — and a line confirmed there cannot be evidenced to the Reviewer, so fold the confirmed statement into `Description` instead.

Removing an `[INFERRED]` prefix means "the issuer adopted this into the contract", not "the issuer originally said this" — which is exactly the distinction this block preserves. The block format is owned by the `reviewing-quality` skill's reference documentation, kept in sync with this section.

**Why it is not stripped.** Confirming a line removes its `[INFERRED]` prefix and re-runs review. If the Reviewer could not see the confirmation, Fidelity would compare the newly adopted assertion against the original request alone, find no source for it, and flag it — so the only way to resolve an `[INFERRED]` line would produce a spec that can never PASS, and `Ready` would be unreachable for it. A confirmation is the issuer's own words about that line, which is the strongest form of sourcing this protocol recognizes; withholding it from the Reviewer defeats both the marker and the axis.

The symmetric argument — "strip it so confirming a line does not invalidate the verdict" — does not survive contact with the flow. Confirming a line edits `Acceptance Criteria` (the prefix comes off), which invalidates the verdict through the AC component no matter what `Context` does. There was never a verdict to preserve at that moment, so stripping bought nothing and cost the axis its evidence.

### No Open Questions Field

Core provides **no** field for carrying unresolved items, and the Reviewer's PASS condition is not relaxed to "remaining questions are declared".

`Ready` means an executor can start without asking back. A field that lets a task reach Ready with unresolved questions lowers exactly the bar this protocol exists to hold. The argument for such a field is that banning fabrication while keeping a zero-questions PASS creates a deadlock — the review cannot pass, filling the gap is forbidden, so users route around the gate. That deadlock does not exist: there are five exits, all using machinery that already ships (surface the routes; a fact question with the task resting in Backlog; a consultation task with the main task Blocked; a verification step in the Execution Plan; or an issuer-approved decision rule delegating bounded authority). If none applies, the task correctly stays in Backlog or Blocked — an unresolved dependency, not a protocol deadlock.

**If a deployment adds its own field for unresolved items**, that is legitimate — an issuer does need somewhere to write down what they do not yet know. The constraint is on its lifecycle, not its existence:

- It is a **Backlog-only working field**. It must be empty before promotion, and the promotion gate is where that is checked — prose alone gets skipped under time pressure.
- The only sanctioned ways to empty it are the five exits above. Deleting the entry without doing one of them is fabrication, not resolution.

A field that can carry unresolved entries **past** promotion is the Open Questions field rejected here, whatever it is called and whichever layer owns it.

### A Task Is Self-Contained

A task's spec must be readable on its own. An executor holding only the task's fields — Title, Description, AC, EP, Context — must be able to determine what is required without opening an attachment, a file property, or an external document to find a requirement that exists nowhere else.

This is a constraint on **where requirements live**, not a ban on attachments:

- **Text-bearing attachments** (a pasted log, a CSV of target values, a snippet, a config): inline the relevant content into the page body as a code block. The attachment may stay as the archival original; the spec must not depend on opening it.
- **Binary attachments** (a screenshot, a PDF, a design file): attach them, and additionally summarize in the spec the preconditions they establish that affect implementation — the observed state, the values, the constraint. "See the attached screenshot" is not a requirement; "the Submit button is hidden behind the address fields at 375px (see attachment)" is.

A provider-side tool for reading attachments does not remove this requirement. Tooling makes an attachment reachable; it does not make a spec that lives inside one readable, reviewable, or hashable — and the reviewer judges the spec, not the attachment.

### Calibration Requirement

Before a Waggle release that ships the Reviewer agent or Layer 0 classifier, implementations MUST measure agreement against hand-labeled samples. Recommended bar: ≥80% on 30 hand-labeled tasks. Below threshold, the affected layer ships disabled.

## Provider Interface

A Waggle provider is any backend that implements the following operations:

| Operation | Description |
|---|---|
| `create_task(fields)` | Create a new task with the given fields |
| `update_task(id, fields)` | Update one or more fields on an existing task |
| `get_task(id)` | Retrieve a single task by ID |
| `query_tasks(filters, sorts)` | Query tasks with filters and sort ordering |
| `delete_task(id)` | Delete a task |
| `validate_schema()` | Verify all Core fields exist in the backing store |
| `auto_repair_schema()` | Create any missing Core fields with sensible defaults |

### Provider Registration

Providers are delivered as separate plugins (e.g., waggle-notion, waggle-turso). Detection looks for a `{provider}-provider` skill in the session's skill list, then in `installed_plugins.json`. See the detecting-provider skill for the detection algorithm.

## Where Tasks Run

Waggle does not detect a runtime environment. An `ai` task runs wherever an agent can reach
its Working Directory (an empty one can run anywhere), and that is checked right before the
task starts. Parallel execution is offered by what the session can do at that moment:

| Capability present | Parallel Method |
|---|---|
| A subagent tool is available | Subagents in the current session |
| A tool that starts another agent session from a prompt is available | Separate sessions |

Every session supports single-task execution in the current session.

## Versioning

This is Waggle Protocol **v1**. Breaking changes to Core fields or the state machine require a major version bump.
