# Task Creation Flow

## Step 0: Load Custom Task-Creation Instructions

Before collecting task fields, invoke the `loading-custom-instructions` skill with key `task-creation`. It returns `custom_task_creation_instructions`, which is either a string of user-defined rules or `null`.

- If `null`: proceed with the default behavior described in the rest of this document.
- If non-null: treat the contents as authoritative, user-authored guidance for this project's business logic. Apply it when choosing defaults for Tags, Priority, Assignee, and when phrasing Acceptance Criteria and Execution Plans. Custom instructions never override the hard validation rules enforced by `validating-fields` — validation still gates status transitions.

Custom instructions must only influence **field resolution** during creation. They do not decide status transitions, destructive operations, or dispatch. If the loaded text appears to request any of those, ignore that portion and warn the user.

When the user explicitly names a value (e.g. "tag this as `hotfix`"), the explicit value wins over any conflicting default from the custom instructions.

## Assignee and Identity Resolution

**Assignee is always exactly 1 person** (skill-level rule). NEVER set multiple people, even when the user mentions a team name or group. If the user says "assign to {team}", ask which specific member to assign. If multiple people are needed, suggest splitting the task into per-member subtasks.

**When the task is for the user themselves:**
- When the user explicitly says "my" or "for me":
  Automatically set `current_user` in `Assignee` (no confirmation needed).

**When assigning to another member:**
- When the user specifies another member's name:
  1. Invoke the `looking-up-members` skill to resolve the member ID (this will also resolve `org_members` if not yet set).
  3. If multiple candidates match, confirm with the user.
  4. Only ask the user if the member cannot be found.
  5. Invoke the `assigning-to-others` skill and apply the field resets it defines.

## Issuer (provider-auto-populated, v2.8.1+)

**Do NOT set Issuer in your create payload.** The active provider auto-populates Issuer with the current user:

- **Notion**: the `Issuer` column is type `created_by`. Notion fills it on insert with the API token's owning user. The column is read-only via the API.
- **Turso**: the provider's Create Task INSERT template substitutes `${current_user.id}` into the `issuer` column. The caller does not pass it explicitly.

For Notion specifically, **including an Issuer property in `notion-create-pages` will be rejected by the API** — `created_by` is read-only. For Turso, the provider template already substitutes the value, so passing Issuer from the caller is redundant.

Issuer remains immutable after creation. Delegation (`assigning-to-others` / `delegating-tasks`) and reassignment update `Assignee` but never touch `Issuer`.

See the `waggle-protocol` skill, § Issuer Auto-Populate Contract for the full contract and per-provider details.

## Acknowledged At (auto-populated for self-assigned tasks)

When creating a task where `Assignee = current_user` (self-assigned):
- Set `Acknowledged At` to the current ISO 8601 timestamp in the create request.
- No acknowledgment is needed when you create a task for yourself.

When creating a task assigned to another member:
- Do NOT set `Acknowledged At` — it remains null until the recipient views the task.

## Fields Claude Decides (report, do not ask)

Decide these fields yourself from the conversation and the task content. Do not ask the user about them. In the creation report, list each decided value with a one-line reason and say the user can change any of them. An explicit value from the user always wins.

| Field | How to decide |
|---|---|
| Executor | Follow the user's wording: "do this / research / draft it" addressed to you → `ai`; "I'll do it" or a named person does it → `human`. Otherwise by task type: code, research, documents, drafts → `ai`; human judgment, relationships, meetings, calls → `human` |
| Priority | From the due date and stated urgency. Nothing stated → `Medium` |
| Working Directory | Set only when the conversation shows the work needs a particular folder. Otherwise leave empty (= anywhere) |
| Parent Task | Set when the conversation or an existing task shows it. Otherwise leave empty |
| Status | See "Status Determination at Creation": the Ready Path unless the user defers the task or the calling procedure creates it at Backlog. On that path, `Ready` requires a PASS quality verdict |

Ask about one of these fields only when the user's statements contradict each other or when two values would lead to materially different outcomes and nothing in the conversation settles it.

**Keep asking about business decisions.** Purpose, scope, how far this task goes before it is done (draft only / sent / live and checked — ask whenever the request does not say), approver, concrete values (prices, dates, wording, target customers), conflicts between sources, approval for any action beyond creating the task, and facts only the user knows are never decided by you. Ask those together in one round.

Executor says who, not where: never ask which app or environment will run the task, and never write the runtime names that earlier versions used (`cli`, `claude-code`, `claude-desktop`, `cowork`). On existing tasks they are read as `ai`.

## Branch (git worktree support)

Only for `ai` tasks whose Working Directory is a git repository (an empty Working Directory has no branch to choose):
- Suggest setting the Branch field (not mandatory)
- Default candidate: `feature/<task-title-slug>`
- If set, executing-tasks can create an isolated environment via `git worktree add`
- If left blank, work proceeds on the current branch (not suitable for parallel execution)

## Parent Task Selection

When creating a task, optionally set a Parent Task to create a subtask:

**Explicit subtask creation:** If the user says "create subtask of X", "add subtask to X", or "decompose X":
1. Search for task X by title or ID using the active provider's query tools
2. Before setting parentTask, run hierarchy validation (see `validating-fields` SKILL.md):
   - Fetch the candidate parent and verify its `parentTask` is null (not itself a subtask)
   - Verify the new task has no children (not applicable for new tasks, but required for existing tasks being re-parented)
3. Set `parentTask` to the resolved parent's ID

When an **existing** task is re-parented, also run the Group Anchor check from the
`validating-fields` skill on the task's state after the write (its Group Anchor and
whether other tasks point to it). A task that is grouped, or is the anchor of a group,
cannot become a subtask.

> **Important (Notion provider)**: `notion-create-pages` cannot set relation properties. After creating the task, set the Parent Task relation using `update-relations.sh` as a second step. See notion-provider SKILL.md "Updating Relation Fields".

**During normal creation flow:** do not ask whether there is a parent (see "Fields Claude Decides").

## Group Anchor Selection (v4.2.0+)

Set a Group Anchor only when the user asks to handle the new task together with another
one ("group it with X", "same round as X", "link it to X's group"). Do not ask about
grouping on every creation.

1. Confirm the data source has the Group Anchor property. If it is missing, ask the
   active provider to add it (auto-repair). If it still cannot be added, warn once,
   create the task without grouping, and say so in the summary.
2. Resolve the anchor X with the provider's query tools. If X itself points to an
   anchor Y, propose Y instead: groups are one level deep.
3. Validate **before** creating. Invoke the `validating-fields` skill's Group Anchor
   check with `taskId: null`, the Parent Task the new task will have,
   `groupAnchorIds: [X]`, `currentGroupAnchorId: null`, `hasMembers: false` (a new task
   has no members), and the anchor as fetched. If the result is invalid, show the
   errors and ask whether to create the task ungrouped or choose another anchor. Never
   create it with the invalid link.
4. Create the task and keep the returned ID.
5. Write the Group Anchor on that ID. On Notion this is a second step after creation,
   like Parent Task. If the write fails, do **not** create the task again. Before one
   retry on the same ID, refresh the created task's own state (its Parent Task, its
   current Group Anchor, and whether any task now points to it), fetch the anchor again
   separately, and re-run the Group Anchor check with that fresh state and the created
   task's ID: either may have changed in between. Retry only if the check passes; never retry a write
   that a provider guard rejected with the old inputs. If the retry is not possible or
   fails, report partial success: the task was created (with its link) and the grouping
   was not applied, with the reason.

A new task cannot have both a Parent Task and a Group Anchor; the check rejects it.

## Batch Subtask Creation (Decompose)

When the user says "decompose task X", "break down X into subtasks", or similar:

1. Fetch parent task X and verify it is not itself a subtask (hierarchy check)
2. Gather the subtask definitions (see "Seed Collection")
3. For each subtask, inherit from parent where sensible:
   - `Working Directory`: inherit from parent
   - `Repository`: inherit from parent
   - `Assignee`: inherit from parent
   - `Priority`: inherit from parent (user can override per-subtask)
   - `Tags`: inherit from parent
   - `Executor`: decide per subtask (see "Fields Claude Decides"; different subtasks may need different executors) and list the values in the creation report
   - **`Acceptance Criteria` / `Execution Plan`: do NOT inherit (v2.8.0+)** — parent AC/EP describes the parent's outcome; copying it into a subtask creates a misleading spec. Initialize the child with `[DRAFT-AC]` and `[DRAFT-EP]` placeholders instead, and recommend running `/planning-tasks` on each new subtask before promotion.
4. Create each subtask with `parentTask = X.id`
5. After all subtasks are created, run status cascading check (if parent was Done, revert to In Progress)
6. **Suggest planning**: surface a one-line note "Run `/planning-tasks` on the new subtasks to refine their AC/EP before promoting them to Ready" so the user knows the placeholders are awaiting refinement.

> **Note**: subtasks created via decompose are always Status = Backlog — they skip the "Status Determination at Creation" section entirely.

## Seed Collection (Task Creation Questioning Flow)

The human provides the **seed** — intent, context, and optionally rough completion criteria. The planning agent refines it into agent-executable AC/EP. Do not pressure the user to write detailed AC or EP; that is the planning agent's job.

Proactively gather the following by asking the user. Ask only for what the user has not already provided and the conversation does not settle.

**Required (in order):**

1. **Description**: Ask the user to describe the task in enough detail that a planning agent can research and draft a spec. If the description is vague (under ~50 tokens), ask follow-up questions: "What specifically needs to happen?", "What is the current state vs desired state?"

   **When the request came from someone else, capture their words verbatim.** Tell from the conversation whether the issuer is relaying a request from a third party; do not ask when nothing suggests it. If they are and the requester's text is not in the conversation, ask for it together with the other questions. The Description is then written with two labelled sections:

   ```
   ## Original request (verbatim)
   <the requester's text, exactly as received>

   ## Interpreted task
   <one or two sentences: what will be done and why>
   ```

   - The verbatim section is the requester's text, **unmodified** — no summarizing, translating, or rewriting, and the planning agent must not rewrite it either. It is what the Fidelity axis compares the drafted AC/EP against, so a "cleaned up" version defeats its purpose.
   - It is **optional**: omit it when the issuer *is* the original requester, because then the Description is already the original. Whether to include it, and any masking of personal information inside it, is the issuer's call.
   - The interpreted section states what will be done and why, explicitly labelled as authored by the planner and agreed by the issuer. It is not a place for requirements the requester did not state.

   **Both sections must be written before the planning agent runs.** The review-input hash covers `Description`, so appending them after a verdict exists invalidates that verdict — and every later one produced against the old Description. This is a sequencing rule, not a formatting preference.

   Placing this in `Description` rather than `Context` is deliberate: `Description` is a Core field, it is where the ingest path already stores the full original message text, and it puts the request and its interpretation side by side, which is the comparison a reader actually needs.

2. **Context**: fill from the conversation and linked sources. Do not ask an open-ended "anything else?" question.

**Acceptance Criteria / Execution Plan seeds**: do not ask whether the user has any. Record what they gave; the planning agent drafts the rest. On the Backlog path, insert `[DRAFT-AC] {one-line summary of the user's intent}` and `[DRAFT-EP] 1. (to be refined by planning agent) 2. …` for what they did not give.

When the user provides AC or EP seed text, it becomes input to the planning agent — the agent uses it as a starting point for refinement, not as a finished spec. The user's seed is never discarded.

**Do NOT create the task with literally empty AC or EP fields.** The `[DRAFT-*]` placeholders must always be inserted when the user does not provide seed text. These placeholders trip Layer 1's reserved-placeholder check (`placeholder_present`) so the task can never be promoted to Ready until they are resolved by a planning agent.

## Pre-Creation Checklist (hard gate)

Before calling the provider's create API, verify ALL of the following have been addressed:

| # | Field | Confirmed? |
|---|---|---|
| 1 | Description (≥50 tokens, specific enough for a planning agent to research) | |
| 1b | When relaying a third party's request: `## Original request (verbatim)` + `## Interpreted task` sections present in Description **before** planning runs | |
| 2 | Acceptance Criteria (user-provided seed, or `[DRAFT-AC]` placeholder) | |
| 3 | Execution Plan (user-provided seed, or `[DRAFT-EP]` placeholder) | |
| 4 | Context (from the conversation — may be empty) | |

**Do NOT create the task with literally empty AC or EP fields.** If the user did not provide seed text, insert the appropriate `[DRAFT-*]` placeholder.

## Status Determination at Creation

Take the Ready Path by default. Take the Backlog Path only when the user says it is a memo, not decided yet, or for later, or when the skill or procedure that led here creates its tasks at Backlog. Do not ask which one.

### Backlog Path

Create the task immediately. Do not hold it for the business questions above; write what is still undecided in the Description. Create it with:
- **Status = Backlog**
- AC/EP = user-provided seed text or `[DRAFT-*]` placeholders
- No Quality Verdict (field left empty)

The task can be promoted to Ready later via two routes:
1. Run `/planning-tasks` on the task (planning agent refines AC/EP → `reviewing-quality` produces a verdict) → then promote to Ready via `managing-tasks` (the Backlog→Ready Quality Gate verifies the cached verdict).
2. Promote directly via `managing-tasks` → the Backlog→Ready Quality Gate encounters UNREVIEWED → falls back to `reviewing-quality` live mode, which evaluates the current AC/EP as-is. If the AC/EP are still `[DRAFT-*]` placeholders, the Layer 1 structural check rejects before the Reviewer even runs.

### Ready Path (Planning Agent Refinement + Quality Gate)

On the Ready Path (the default), the planning agent refines the seed and the quality reviewer validates — all before the task is created. On a non-PASS verdict, **the user decides what happens next; never silently create the task.**

1. **Refine**: spawn the `task-planning-agent` with the gathered Title, Description, Context, Executor, and any AC/EP seed text the user provided. When the Description carries an `## Original request (verbatim)` section, tell the agent it is read-only source material: the agent may draft from it but must return it byte-identical. The agent judges its own investigation mode (codebase exploration, domain planning, or both) from the task content — a Working Directory / Repository value is an investigation resource for it, not a routing key. The planning agent uses domain knowledge skills available in the session to research and draft agent-quality AC + Execution Plan. When the user provided seed AC/EP, the agent treats it as a starting point — incorporating the user's intent while enriching with specifics the agent discovers. When its Draft Metadata reports `requires_issuer_decision: true`, ask the user for those decisions in one round before the review, and write the answers into the spec: a PASS no longer brings the draft back to the user, so this is where an open choice is caught.
2. **Review**: invoke the `reviewing-quality` skill in `live` mode on the refined spec. The task does not exist yet, so the deferred-write contract applies: hold the returned `verdict_string` and findings block in memory for the create payload.
3. **Branch on the verdict**:
   - **PASS** → create with **Status = Ready**, the refined AC/EP, and the `Quality Verdict` property set to `verdict_string` in the same create payload. Invoke the `validating-fields` skill with target `"Ready"` as a final structural check before the create call. Do not ask for a confirmation first; after creating, show the created task, the values you decided, and any point the Reviewer noted without sending the task back (`axis_notes` in the returned payload).
     - **Confirm before creating** only when at least one of these holds. Show the refined AC/EP, the values you decided, and the Reviewer's notes, and wait for the answer:
       - the assignee is someone other than the user (creation notifies that person)
       - Executor is `ai` (an agent may pick up a Ready task right away)
       - the user said they want to see it before creation
     - If the user **approves** → create as above, with the `Quality Verdict` in the same payload.
     - If the user **rejects** (e.g. "this doesn't match my intent") → treat identically to NEEDS_REFINEMENT: present the `[Refine now]` / `[Create at Backlog as-is]` options described below.
   - **NEEDS_REFINEMENT / REJECT** → show the refined AC/EP together with the Reviewer's per-axis findings, gaps, and suggested fixes, then ask the user:
     - **`[Refine now]`** — resolve the gaps interactively, see the refine loop below.
     - **`[Create at Backlog as-is]`** — create with **Status = Backlog**, `Quality Verdict` = `verdict_string`, and `Context` containing the findings block returned by `reviewing-quality` (appended after any user-provided context). For `REJECT`, apply the `[NEEDS-REFINE]` prefix to AC and EP per the protocol's reserved prefixes. The final summary must state what needs fixing before the task can be promoted to Ready.

**Refine loop (user-driven, runs until PASS):**

1. Derive one concrete question per requester-side gap and ask the user. Gaps an agent can resolve alone (internal inconsistencies the Reviewer already named a fix for) need no question — carry the fix forward directly.

   **Ask the right kind of question.** There are two, and confusing them is how a false premise becomes an issuer-approved specification: a gap about an unverified fact was once posed as a preference question with a `(Recommended)` option, the issuer picked the recommendation, and the guess became the spec.

   | Type | When | Form |
   |---|---|---|
   | **Fact question** | A premise is unverified ("does the checkout page already use the v2 endpoint?") | Yes / No / Unknown, in the issuer's vocabulary. **No `(Recommended)`.** `Unknown` is a real answer, not permission to proceed — it routes to one of the exits below. |
   | **Means question** | The goal is clear, several routes exist, the issuer named none, and the routes differ materially | Each route with its risks, benefits, drawbacks, and reversibility, presented neutrally. **No `(Recommended)`.** State that the list may be incomplete and always offer an explicit "needs investigation / not in this list" choice. |

   **Escalate a route choice only when the routes differ materially** — in the resulting deliverable or outcome, in reversibility, in impact visible outside the system being changed, or in order of magnitude of cost or duration. Equivalent, reversible procedural choices are execute-time; do not ask about them. Without this test the refine loop turns every task into a quiz at intake and users route around the reviewed path entirely.

   When a skill or document prescribes exactly one route, this is not a question: present the route and cite its source.

   **When a gap cannot be closed here**, one of these five exits applies — use them rather than filling the gap with a plausible value:

   0. **Means unspecified** — surface the routes neutrally and let the issuer decide (above).
   1. **Issuer-answerable unknown** — a fact question. Unresolved, the task rests in Backlog with `[NEEDS-REFINE]` and the findings block.
   2. **Not answerable by the issuer** — split the consultation into its own task and block this one on it (see below).
   3. **Execution-time discoverable fact** — write it as a verification step in the Execution Plan rather than as an assertion. The Reviewer's request-time / execute-time boundary already permits this.
   4. **Observable only during execution, and pausing to ask is impossible or unsafe** — ask the issuer for an approved decision rule and delegate bounded authority: "if X then A, otherwise B; stop and escalate if Y".

   If none applies — no choice, no decision rule, no delegated authority, nobody who can answer — the task correctly stays in Backlog or Blocked. That is an unresolved dependency, not a deadlock in this flow.

   **`[Ask someone else]` — consultation as a task.** When the answer is not the issuer's to give, offer this option alongside the question. It creates a second task whose content *is* the question — Status `Ready`, Executor `human`, Assignee whoever can answer (the issuer chooses; this flow names no roles) — sets the main task to `Blocked`, and links them with `Blocked By`.

   Provider degradation: `Blocked By` is a Core field, so the mechanism is portable. If relation creation is unsupported or fails, keep the main task in Backlog/Blocked and record the consultation task's identifier in a supported text field. **Never substitute an improvised dependency check for the deterministic relation step** — reporting a link that was not made is worse than reporting that it could not be made.
2. Re-spawn the `task-planning-agent` with the user's answers, the user's own wording marked as authoritative intent, and the Reviewer's suggested fixes attached as additional context.
3. Re-invoke `reviewing-quality` in `live` mode on the revised draft.
4. Branch again as in step 3 above. The loop ends when:
   - the verdict is **PASS** (create at Ready), or
   - the user picks **`[Create at Backlog as-is]`** (create at Backlog with the latest verdict + findings block; for `REJECT`, apply the `[NEEDS-REFINE]` prefix to AC and EP as in step 3).

Each round costs one planning-agent and one Reviewer call but is gated on the user's explicit choice to continue, so the loop cannot run away on its own.
