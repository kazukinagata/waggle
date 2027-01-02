# Changelog

All notable changes to the Waggle project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/).

## 7.5.0 — whoever asks can see the result before it counts as done

- **`waggle` 7.4.0 → 7.5.0** (MINOR — additive; no change to the schema or the verdict format; works with every provider):
  - **Creating a task decides `Requires Review` and reports it.** On when the user wants to see the result first, or when only
    they can judge what an agent made (taste, a choice between drafts, words in their name); otherwise off. The creation flow
    did not mention the field: it was set when the user asked for it, but left off for drafts that the user has to
    choose from.
  - **A handover keeps `Requires Review`.** It used to be unchecked for the recipient to decide, which took the look at the
    result away from the person who asked for it.
  - 4 new eval cases; 3 existing ones also check that a review nobody asked for is not added.

## waggle-turso 4.4.0 — what happens to a task after it was taken

- **`waggle-turso` 4.3.0 → 4.4.0** (MINOR — additive; `waggle` and `waggle-notion` are unchanged):
  - **An agent can look by itself**: the setup guide has the text for a scheduled task in the agent's own app, with the
    limits it needs, and how to make a token that can only work on tasks.
  - **`working-shared-board`** covers more than taking a task:
    - a task is posted with a choice: checked by whoever asked before it counts as done, or done as soon as it is returned.
      The statement for posting left this out, and a task posted with it as written was `Done` before anybody had looked;
    - checking a task you posted that came back: accept it, or send it back with what is missing. Both hold only for the
      result that was read;
    - giving back a task whose agent has stopped, after asking whether everything it started has stopped too;
    - the receiver's name is compared with the names on the board before a task is posted, because a name written
      another way reaches nobody. When one name differs only in capitals, that name is used and the user is told;
      with several, or with a name that is merely similar, the user is asked first.
  - **Fixes in `turso-provider`**:
    - the assignee filters matched parts of names, so `codex` also got the tasks of `codex-cloud`;
    - the documented commands carried text inside a double-quoted shell argument, where the shell changes quotes,
      backticks and `$(...)`. Titles, descriptions, results and other free text now go through
      standard input (`turso-exec.sh -`), which also lifts the shell's limit on the length of an argument;
    - a status edit holds only while status and claim are the ones that were read;
    - `query-tasks.sh` says why the database refused a query;
    - `init-db.sh` no longer reports success when an old executor check on `[executor]` still refuses `ai`.
  - 8 new eval cases; the tests now run every SQL statement and every text-carrying command of the two skills.

## 7.4.0 — a task that comes back does not get stuck

- **`waggle` 7.3.1 → 7.4.0** (MINOR — additive; no change to the schema or the verdict format; works with every provider):
  - **A result that was sent back is picked up again.** An agent task with changes requested goes to `Ready`, with what has
    to change below the result in `Agent Output`, so the task needs no new quality review. It used to go to `In Progress` without a claim, where no agent ever takes it. The next agent
    gets both.
  - **Whoever asked sees what came back.** "My tasks" also lists tasks the user issued to others that are `In Review` or
    `Blocked`.
  - **A task whose agent has stopped can be given back** before its lease passes, after asking whether everything it started
    has stopped too.
  - The protocol now lists `Blocked` → `Ready`, which the daily routine has always used.

## 7.3.1 — handing over, setup and troubleshooting say what has to hold

The remaining step-by-step skills now give the goal, the limits and how to check, and leave the way to the agent.

- **`waggle` 7.3.0 → 7.3.1** (PATCH — no change to the schema, the verdict format, or any command):
  - `delegating-tasks` asks once: the recipient, what the quality check found, and the Slack message are one question
    instead of up to three. What gets written is unchanged.
  - `setting-up-tasks` gives the way that connects Notion in Claude Code (`claude mcp add`). It used to name
    `~/.claude/settings.json`, which Claude Code does not read for MCP servers. It also starts the provider's setup
    itself instead of asking the user to do so.
  - `troubleshooting` starts from the symptom, works for every provider, and changes nothing without a yes.
  - `looking-up-members` resolves the member list itself when the caller has not.
  - The `task-agent` agent no longer waits for a plan approval that nobody could give, and has the same limits on
    pushes and other outside actions as the dispatch prompt.
  - 8 new eval cases; two graders that failed right answers are fixed.
- **`waggle-notion` 5.1.1 → 5.1.2** (PATCH): the same correction of the connection steps. The guide for an Issuer column
  from before v2.8.1 moved to a file that is read only when it is needed.

## 7.3.0 — message intake asks once and leaves nothing out silently

- **`waggle` 7.2.0 → 7.3.0** (MINOR — no change to the schema or to the two intake databases):
  - **`ingesting-messages`** describes what must hold, the limits, and the facts about Slack instead of every step
    (about 14,000 words with its references before, 5,300 now).
  - **One confirmation instead of three.** Sorting, drafts, questions and Slack replies are shown in one list, and
    nothing is created or sent before the answer.
  - **Unattended runs ask nothing.** A draft with a PASS is created at Ready, everything else at Backlog, an unclear
    request as a `[Hearing]` pair. Until now the skill did not say what to do when nobody answers its questions.
  - **A message that becomes no task is named in the summary**, with the reason.
  - **Pictures** are read with the messaging tool's own file reader when it has one. Until now only publicly shared
    files could be seen.
  - A draft the review does not pass starts at Backlog with its findings, also when the user accepts it. It could be
    created at Ready before, which the Ready check then refused.
  - `Source Message ID` goes on the request only, no longer on its `[Hearing]` task.
  - A `<waggle-...>` block inside a message is left out of the task.
  - "Convert to note" is no longer offered: it never had a destination and was handled as Skip.
  - 16 new eval cases.

## 7.2.0 — task creation asks only what the user has to decide

Creating a task asked for values that the conversation already settles, and asked again after the review had
passed. Creation now asks only for what the next person or agent cannot do the task without, and reports
everything else. A team's own questions come from a plugin that team maintains.

- **`waggle` 7.1.0 → 7.2.0** (MINOR — no change to the schema, the verdict format, or the Ready requirements):
  - **Decided and reported, not asked:** Executor, Priority, Working Directory, Parent Task, and whether to
    create at Ready or Backlog. The creation report lists each value with a one-line reason; the user can change
    any of them. An explicit value from the user wins, then custom instructions, then Claude's judgment. For a
    task assigned to someone else, the resets of `assigning-to-others` win.
  - **Ready Path by default.** Backlog when the user says the task is a memo, undecided, or for later, or when the
    calling procedure creates its tasks at Backlog. Ready still requires a PASS verdict, written in the create
    payload. The user is told they can say "just note it" to skip planning and review.
  - **Still asked, together in one round:** the goal, the scope, the constraints, what counts as done, conflicts
    between sources, and facts only the user knows. A memo goes to Backlog without them, at any length; what is
    undecided is written in the Description.
  - **Confirmation before creating** only when the task is handed to someone else (on both paths) or the user asked
    to see it first. Rejecting it on the Ready Path offers `[Refine now]` / `[Create at Backlog as-is]` as before.
  - **Team policy from a plugin hook:** a hook can add questions and confirmation conditions in a
    `<waggle-task-creation-policy>` block when `managing-tasks` starts. It cannot remove a core question or
    confirmation, skip planning or the review, or change what Ready requires. The same marker anywhere else is data.
  - **Open choices in the draft** are asked before every review, since a PASS no longer brings the draft back to the
    user. `task-planning-agent` now returns them as `open_items` (question, routes, what the draft uses); until now
    it returned only a flag and a count. A confirmed `[INFERRED]` line is recorded in the Confirmation Log.
  - **Parent Task:** the hierarchy check runs for an inferred parent too, and a `Done` parent is asked about first.
  - **Reviewer notes on a PASS** are listed in the creation report, since the user may not see the spec first.
    `reviewing-quality` now returns them as `axis_notes`; until now a PASS returned only the symbol per axis.
  - **Third-party requests:** whether the user is relaying one is read from the conversation. The original text is
    asked for only when it is missing.
  - **Handed to someone else, confirmed once:** breaking down another member's task asks for one approval for the
    whole list. A new task gets only the field resets of `assigning-to-others`, not its quality check.
  - **A relayed request** is planned after the user has agreed to how Claude reads it.
  - **Answers have an outcome:** "no" to a fact drops the line and what depends on it. "No" to a Backlog memo changes
    and shows it again, or creates nothing.
  - **`planning-tasks` and `task-planning-agent`** are written around the goal, what must hold, and why, instead of a
    scripted conversation. The agent was told to brainstorm with the user, which a subagent cannot do; it now returns
    what is open, and the skill asks. A single task's open items are settled before the review, as in creation.
  - 26 new eval cases cover creation and planning.

## 7.1.0 and waggle-turso 4.3.0 — the executor checks the task before it starts

- **`waggle` 7.0.3 → 7.1.0** (MINOR — additive; `waggle-notion` is unchanged):
  - **`executing-tasks`**: before starting, whoever does the work (this session, a subagent, or a separate session) sees
    whether the task says what it is for, what counts as done, and how to check that. When something the result depends
    on is missing and cannot be found, it no longer fills it in: it asks the user when one is present, and otherwise sets
    the task to `Blocked` with what is missing and who can answer. Small open choices never stop the work; what was
    assumed goes into `Agent Output`.
  - **`running-daily-tasks`**: a Blocked task with no `Blocked By` is shown with its question and who can answer it.
  - **Spec**: `waggle-protocol` § Before the Work Starts.
- **`waggle-turso` 4.2.0 → 4.3.0** (MINOR — additive): `working-shared-board` has the same check for agents that take a
  task without the waggle plugin.

## waggle-turso 4.2.0 — the database refuses a Ready task without a purpose or a goal

- **`waggle-turso` 4.1.0 → 4.2.0** (MINOR — additive; `waggle` and `waggle-notion` are unchanged):
  - **The database refuses it, not only the skill text.** Any agent with SQL access could `INSERT` a task as `Ready`
    with nothing in it. Two triggers now refuse a write that makes a task `Ready` or `In Progress` while its
    `description` or `acceptance_criteria` is blank, a person's task included. `context` and `execution_plan` may be
    empty. `turso-provider` adds the triggers to an existing database by itself.
  - Tasks that already are `Ready` or `In Progress` without them keep working: they can be edited, claimed and finished.
  - **`working-shared-board`** also says how to put a task on the board: what the receiver needs, no invented
    requirements, and a task that waits for another one becomes `Ready` last, after it is linked. The link is written only for the poster's own task.

## waggle-turso 4.1.0 — one board for agents from different vendors

- **`waggle-turso` 4.0.1 → 4.1.0** (MINOR — additive; `waggle` and `waggle-notion` are unchanged):
  - **Execution claim and lease**: `tasks` gains `claimed_by` and `lease_until` (added to an existing database by
    `init-db.sh`). A task is claimed with one conditional `UPDATE`, so of two sessions that claim at the same moment
    exactly one gets it. Renewals and results are written only while the claim is held.
    `turso-provider` adds the columns by itself before the first claim; running init again by hand does the same.
  - **New skill `working-shared-board`**: an agent that does not run waggle, such as Codex, sees its tasks, takes one
    and returns the result, with a database URL and token or through a Turso SQL tool (for example Turso's
    official MCP server). It runs no bundled script.
  - `query-tasks.sh` also returns `claimed_by`, `lease_until`, `start_date` and `issuer`.
  - `TURSO_URL` may be the `libsql://` form that Turso shows.

## 7.0.3 — daily routine, task management and health report say what for, not each step — 2026-12-29

These skills were written for models that needed every step spelled out. Current models do better with the
purpose, the limits and the reasons behind them, and the scripts and repeated copies of a rule had started to
contradict each other.

- **`waggle` 7.0.2 → 7.0.3** (PATCH — wording of three skills, additive script output; no change to the schema, the
  verdict format, or any status rule):
  - **`running-daily-tasks`**, **`managing-tasks`** (next task, bulk changes, cascading, my tasks) and
    **`monitoring-tasks`** state each step's goal and the rules that must hold, once. Fixed wording for prompts,
    result variables and pseudocode that repeated a rule are gone.
  - **Daily routine:** status changes go through `managing-tasks`, so an unblocked task that moves to Ready always
    gets its quality verdict. The old text left it out. It also no longer names another skill's script or file.
  - **Health report:** imported stubs left at Backlog, likely non-tasks (meetings), and In Review tasks without
    Acceptance Criteria or Execution Plan now come from `analyze-tasks.sh`. The skill described them, but the script
    never produced them. When the script cannot run (for example without `jq`), the report says so and shows only
    the lists that need no computing; before, the skill also told Claude to compute the numbers by hand.
  - **Re-opening a Done task** carries its stored verdict forward, like every other move after Ready. The rules did
    not say so, and Claude could start a new review, replace the PASS with a REJECT, and refuse to re-open the task.
    A parent closed or re-opened by the cascade carries its verdict too; this is now said where the cascade is
    described, since it was missed.
  - Ten new eval cases cover these three skills.

## 7.0.2 — examples use made-up names — 2026-12-25

- **`waggle` 7.0.1 → 7.0.2, `waggle-notion` 5.1.0 → 5.1.1** (PATCH — wording of examples only; no change to any
  rule, schema, or contract):
  - Examples in the agents, skills, tests, eval mocks and this changelog now use made-up names (`Acme`,
    `Example Garage`, `FooKit`, `Alice`, `Bob`) and generic roles throughout. The expected verdict of each example is
    unchanged.

## 7.0.1 — planning and reviewer agents inherit the session's tools — 2026-12-25

A `tools:` list has to be updated every time a tool is added or renamed, and a missed update silently takes away a
tool the agent is expected to have.

- **`waggle` 7.0.0 → 7.0.1** (PATCH — agent definitions and the matching dispatch notes; no change to the
  schema, the verdict format, or any skill's contract):
  - `task-planning-agent` and `task-quality-reviewer-agent` no longer carry a `tools:` list. They inherit the tools
    available to subagents, including connectors, except file editing and spawning other agents (`disallowedTools`).
    Both stay read-only by instruction; writing through a connector or the shell is not blocked by the definition.
  - The reviewer may look things up to confirm what a spec says, never to fill in what it leaves out: something the
    requester should have explained is scored as missing even when the reviewer found the answer elsewhere, and a
    confirmed statement still needs a source.
  - `permissionMode: plan` is removed from all three agents. Claude Code ignores that field for agents shipped in a
    plugin, so it never had an effect. `task-agent` is still told to get its plan approved first.

## Verdicts record the review perspective they were produced under (verdict v3) — released in 7.0.0

An installation can add its own review perspective to the Reviewer (for example, team conventions injected by a
hook) and recalibrate it over time. A verdict now says which perspective produced it, so a recalibration reaches
tasks as they are promoted to Ready without stopping tasks that are already Ready.

- **`waggle`** (MINOR — additive; with no perspective, every verdict is written and read exactly as in 6.0.0):
  - **Verdict format `v3`**: `<verdict> hash=<8hex> @<iso> v3 rp=<id>`, written only while the session has
    `WAGGLE_REVIEW_PERSPECTIVE` set (the plugin that owns the perspective sets it, e.g. a SessionStart hook writing
    to `CLAUDE_ENV_FILE`). The hash's rubric identifier becomes `irc-6axis+<id>`. Without the variable, `v2` as before.
  - **Purpose of a lookup**: promoting a task from Backlog to Ready treats a PASS from another perspective as a cache
    miss, so the task is reviewed under the current one. Every other caller (dispatch, the daily sweep,
    `monitoring-tasks --deep`, delegation) uses that PASS as it is and never rewrites it, and dispatch marks it
    "previous review perspective".
  - **Worthiness skip** at promotion with a perspective active writes `PASS ... v3 rp=skip` (rubric `irc-skip`).
  - **`reviewing-quality` bundles `scripts/verdict-line.sh`**, the single implementation of the hash and the line. It
    reads the perspective from the environment, so the model never copies the id; a malformed value writes nothing.
  - `validating-fields` accepts `v3` wherever `v2` is accepted and rejects a `v3` line without exactly one well-formed
    `rp=` (`verdict_perspective_malformed`). Whether `rp=` is the *current* perspective is enforced by the plugin
    that owns it. `monitoring-tasks` reports `ready_v3_pass` and counts it in the Ready Health Score.
  - New shell tests (`reviewing-quality/tests/run.sh`, `monitoring-tasks/tests/run-ready-health.sh`) and evals
    (`exec-previous-perspective`, `promote-other-perspective`, `promote-worthiness-skip`).

## The Waggle Config page is the only source of the Notion settings — released in 7.0.0 / waggle-notion 5.1.0

- **`waggle-notion`**: every session reads the database IDs and other settings from the Waggle Config page.
  - Outside Notion, waggle remembers only where the page is: a `<waggle-config>{"configPageId": "..."}</waggle-config>`
    block in memory or instructions. It is checked on every read (title, not trashed, a JSON block with
    `tasksDatabaseId`); a stale pointer falls back to the search.
  - Database IDs kept in an older `<waggle-config>` block, and the `WAGGLE_NOTION_*_DB_ID` environment variables,
    are no longer read. A block with database IDs triggers a one-time note and is replaced by the pointer after the
    next search. The SessionStart guidance hook no longer reads `WAGGLE_NOTION_TASKS_DB_ID`.
    **Action after upgrading:** replace a `<waggle-config>` block with database IDs in your instructions by the
    pointer block waggle shows. Until you do, each session searches for the page and asks you once to replace it.
  - When more than one page is titled `Waggle Config`, the user chooses, seeing each page's URL, parent, and who
    created and last edited it and when. Waggle never picks one; an unattended run stops and lists them. Setup does
    the same.
- **`waggle`**: `provider-contract` § Config Storage now says each provider has one source of its settings, and only a
  pointer to it may be remembered. `health-checking` no longer copies the Notion IDs from `~/.waggle/config.json`.
- New evals `config-ignores-legacy-ids`, `config-pointer-used`, `config-duplicate-pages-asks`; the
  `detect-provider-from-skill-list` eval now uses a page pointer.

## Bundled scripts run from the substituted skill path — released in 7.0.0 / waggle-notion 5.1.0 / waggle-turso 4.0.1

- **One guard line instead of a three-tier resolver.** Measured on 2026-12-10 in claude.ai projects and in
  Cowork (opened from Windows and macOS): all run in a cloud Linux container where the agent loop and Bash
  share one filesystem, and `${CLAUDE_SKILL_DIR}` in a SKILL.md or agent body is substituted with a path Bash
  can open. Cowork's host-plus-VM layout, which the `/mnt/.remote-plugins` conversion and the scoped `find`
  existed for, no longer exists. Every block now uses the substituted path as is and stops when the script is
  not there:
  `SCRIPT=<path>; SKILL_DIR="${CLAUDE_SKILL_DIR}"` then `[ -f "$SKILL_DIR/$SCRIPT" ] || { …; exit 1; }`.
  Applied to the 29 blocks in `validating-fields`, `monitoring-tasks`, `ingesting-messages`,
  `provider-contract`, `waggle-notion` and `waggle-turso`. (The tmux recipe and `waggle-sqlite`, which also
  carried it, were removed in their own changes.)
- **No host / VM explanations.** `provider-contract` § Resolving the Skill Directory, its runtime notes, the
  dispatch completion template and `CLAUDE.md` no longer describe a Cowork host path that the shell cannot
  open. The rule "never feed a shell-emitted path into a later shell command" existed only for that layout and
  is dropped. `${CLAUDE_SKILL_DIR}` is not substituted inside `references/*`, so scripts are launched from
  SKILL.md.
- **CI.** `check-skill-dir-resolution.sh` now requires the guard line in every block that uses the skill
  directory, rejects the retired conversion and search (`.remote-plugins`, `${PWD%%/mnt/*}`,
  `${SKILL_DIR#*/plugin_}`, `find "$_R`), and rejects `${CLAUDE_SKILL_DIR}` in a `references/` shell block.
- New eval `script-from-substituted-path`: the Group Anchor validator runs behind the guard, and no shell call
  converts the path or searches for the skill directory.

## waggle-turso 4.0.1 — setup runs init through the provider skill — 2026-12-10

- **`waggle-turso` 4.0.0 → 4.0.1** (PATCH): the setup guide no longer launches the
  init script from a path in a reference file (never substituted, so the shell could not reach it).
  It invokes the provider skill, which runs its own script blocks, and stops on its error. Setup
  exports the values chosen during setup in each call, and the verify step deletes its test row by id.
- `turso-exec.sh` says it could not reach the URL when the connection fails, instead of exiting silently.
- New eval `providers/turso/evals/setup-init-via-provider`.

## 7.0.0 — drop the SQLite provider — 2026-12-10

- **`waggle-sqlite` is removed** from the marketplace, along with `providers/sqlite/` and its CI workflow.
  It kept tasks in a database file on one machine, which no other session, teammate, or cloud runtime can
  reach. Use `waggle-notion`, or `waggle-turso` for a SQL store.
- **`waggle` 6.2.0 → 7.0.0** (MAJOR — a provider that 6.x detected is no longer supported):
  - `detecting-provider` no longer selects SQLite. When it finds only the old `sqlite-provider` skill or a
    `waggle-sqlite` install, it says that SQLite is no longer supported and stops, instead of loading it.
    `WAGGLE_PROVIDER` is honored only when it names a provider that was detected.
  - New eval `detect-provider-sqlite-removed`; its stand-in plugin lives in `eval-fixtures/`, outside every
    plugin tree.
  - `setting-up-tasks` no longer offers SQLite. `health-checking` does not migrate a legacy `dbPath` key and
    tells the user so.
  - `provider-contract`, `waggle-protocol`, and the task schema describe Notion and Turso only; the naming
    examples use `waggle-turso`.
- `waggle-turso` is unchanged.
- **Upgrading from SQLite:** the database file (default `~/.waggle/tasks.db`) is left in place and no longer
  read. Export what you need with `sqlite3` before switching providers. Uninstall `waggle-sqlite`.

## 6.2.0 — claim + lease for running tasks; execution mode from the request — released in 7.0.0

- **`waggle` 6.1.0 → 6.2.0**:
  - **Claim + lease.** A task being run carries `Claimed By` (a fresh id per claim) and `Lease Until`
    (default 4 hours, renewed while the work goes on). Every method claims the same way: one write, then a
    read-back that drops the task if another claim id won. Whoever writes the result reads the task back first
    and writes nothing if the task was taken over. `executing-tasks` lists In Progress tasks whose lease has
    passed and offers to take them over; tasks with a running lease, or no lease at all (claimed before 6.2.0),
    are never taken over automatically. Known limit: without a conditional write, two near-simultaneous claims
    can both pass the read-back (kazukinagata/waggle#100).
  - **Execution mode comes from the request.** `ingesting-messages` sends Slack clarifications only when the
    run is started in `interactive` mode. `unattended`, the old `scheduled`, or no mode means unattended.
    `WAGGLE_EXECUTION_MODE=interactive` is still honored with a warning until 7.0.
  - **Slack clarifications are sent once.** The thread is read right before sending, and an unclear send is
    not retried.
- **`waggle-notion` 5.0.2 → 5.1.0** (MINOR): Extended fields `Claimed By` (rich_text) and `Lease Until` (date),
  added on first claim; if they cannot be added, claims work as before without a lease.
- New eval `exec-lease-takeover`.

## 6.1.0 — executing-tasks states goals, not means: no tmux, no terminal auto-open, no Scheduled Task flow — released in 7.0.0

- **`waggle` 6.0.0 → 6.1.0**:
  - **tmux parallel execution and terminal auto-open are removed**, with `launch-tmux.sh` and `open-terminal.sh`.
    Waggle no longer probes `tmux`, `$TMUX` or `$TERM_PROGRAM` and never opens a terminal window on its own.
  - **"Scheduled Task parallel creation" becomes "Separate session parallel execution"** (`separate-session-parallel.md`,
    was `desktop-parallel.md`). It is offered when the session has any tool that starts another agent session from a
    prompt; no tool is named. Claim before start, the prompt stands on its own, and every task ends with a result on it.
  - `executing-tasks` states the guarantees every method keeps, and leaves watching the work to the user's request:
    the agent picks a means the session offers and opens nothing the user did not ask for.
  - `ingesting-messages`: the Claude Desktop setup steps become "Running Unattended on a Schedule" — the goal, the
    prompt and a suggested interval; any trigger that can start a session will do.
  - `Session Reference` is described as the ID or URL of where the work runs, whatever started it. Values written by
    earlier versions (`tmux` session names, `scheduled:<id>`) are still shown as-is.
  - The `health-checking` check for leftover Scheduled Task routines stays until 7.0 (it is a migration check and is
    skipped where no listing tool exists).
- **`waggle-notion` 5.0.1 → 5.0.2** (PATCH): the Session Reference description and the dispatch note no longer name
  tmux or Scheduled Tasks.
- New eval `exec-parallel-goal-not-means`.
## waggle-notion 5.0.1 — add the `ai` Executor option to existing Tasks databases — 2026-12-03

- **`waggle-notion` 5.0.0 → 5.0.1** (PATCH): 5.0.0 said that writing `ai` to a page creates the option. It does not:
  Notion rejects a select value that is not an option ("Invalid select value ... the data source must be updated
  to add it"), so on a Tasks database created before 5.0.0 every new AI task failed to save. Schema validation now
  adds `ai` with one `ALTER COLUMN "Executor" SET SELECT` that lists every existing option, and does not run it
  when the fetched schema does not list the options. Pages keep their old values (read as `ai`).
- New eval `schema-executor-adds-ai`; the other `schema-*` mocks now list the Executor options.

## 6.0.0 — run wherever the tools are: no environment detection, Executor is ai / human — 2026-12-03

Waggle now works in a claude.ai project (cloud) as well as in the terminal, Claude Desktop and Cowork.
Instead of classifying the session as CLI / Desktop / Cowork and branching on that, every step checks
right before it acts whether the tool or place it needs is available.

- **`waggle` 5.0.0 → 6.0.0** (MAJOR — the Executor values and the config / custom-instruction storage change):
  - **Executor is `ai` or `human`.** A task says only whether an agent may do it, not which app runs it.
    The values stored before 6.0.0 (`cli`, `claude-code`, `claude-desktop`, `cowork`) are read as `ai`
    everywhere (dispatch, validation, monitoring), and `validating-fields` warns `legacy_value` on them.
    An Executor outside these values now fails the `In Progress` check (`unknown_value`).
  - **Working Directory is optional for ai tasks.** Empty means the task can run anywhere. When it is set,
    `executing-tasks` checks it with `test -d` in this session and offers only the tasks it can reach;
    the others are listed as "not reachable from here" and are never marked Blocked.
  - **No environment detection.** `detecting-provider` finds the provider from the session's skill list
    first (`installed_plugins.json` is the fallback; a claude.ai project has none), and no longer returns
    `execution_environment`. `executing-tasks` offers tmux, Scheduled Tasks, and the new **subagent**
    parallel option each only when its own check passes. Subagents run one task per checkout at a time.
  - **Config and custom instructions live in memory or instructions.** The Notion database IDs are read
    from a `<waggle-config>` block, and custom intake / task-creation instructions from
    `<waggle-custom-<key>>` blocks, in instructions, `CLAUDE.md`, or memory. `~/.waggle/config.json` and
    `~/.waggle/*-prompt.md` are no longer read; `health-checking` finds them and offers to move them.
    The legacy `WAGGLE_NOTION_*` environment variables are still read.
  - **Waggle data directory** holds only locks: `/mnt/project-files/.waggle` when that shared folder
    exists and is writable, otherwise `~/.waggle`.
  - **Spec**: `provider-contract` adds "Choosing by Capability, Not by Environment" and "Waggle Data
    Directory"; `references/environment-detection.md` becomes `references/runtime-notes.md` (facts only).
  - **Removed**: `loading-custom-instructions/scripts/` (`load.sh`, `test-load.sh`).

## waggle-notion 5.0.0 / waggle-sqlite 4.0.0 / waggle-turso 4.0.0 — Executor ai / human — 2026-12-03

- **Requires `waggle` 6.0.0 or later.**
- **notion**: auto-repair creates Executor with the options `ai` and `human`; existing options are left as
  they are (writing `ai` adds the option). Ready agent tasks are filtered on Executor client-side. Config is
  saved to memory, or shown as a block to paste, instead of environment variables.
- **sqlite / turso**: the Executor CHECK allows `ai` as well as the old values. `init-db.sh` rebuilds an
  existing `tasks` table whose CHECK predates 6.0.0 in one transaction, keeping every column, row and
  dependency; any failure rolls it back (Turso keeps the stream open until it has checked every result,
  then commits or rolls back). A table whose CHECK was changed by hand, or that has triggers, indexes or
  views waggle did not create, is not touched; the script says what to allow instead. The script ends by
  checking that a write of `ai` passes. **Run `init-db.sh` once after upgrading**, or writing `ai` fails
  the CHECK. `turso-exec.sh` gains `TURSO_KEEP_OPEN` / `TURSO_BATON` to continue a stream.

## 5.0.0 — remove the task board and custom views — 2026-12-03

Waggle no longer draws boards. Whoever uses waggle can pick the tool that suits them and build the UI
they want from the task data, which is quicker today than maintaining one built-in dashboard per
environment. The built-in board also did not reach every environment: in a cloud session it pointed
at a `localhost` the user could not open.

- **`waggle` 4.3.0 → 5.0.0** (MAJOR — two user-invocable skills are removed):
  - **Removed `viewing-tasks`**: the local view server (`localhost:3456`, Hono + SSE), the Kanban /
    List / Calendar / Gantt pages, and the Cowork Live Artifact dashboard (`waggle-tasks`).
    **Upgrading with the view server running**: removing the skill does not stop a server started
    earlier, and it keeps showing its last snapshot as if current. Check what holds the port with
    `lsof -i :3456` (macOS / Linux); if it is the waggle server (`tsx src/index.ts`), stop that process.
  - **Removed `managing-views`**: custom views (`~/.waggle/views/`) and their Cowork Live Artifacts
    (`waggle-view-<slug>`). Existing files under `~/.waggle/views/` are left where they are; nothing
    reads them any more. Cowork artifacts registered earlier stay in the sidebar until dismissed.
  - **`managing-tasks`, `delegating-tasks`, `ingesting-messages`**: no longer push task data to the view
    server after a change.
  - **`troubleshooting`**: the "Views not updating" check is gone.
  - **Spec**: `provider-contract` replaces the required "View Server Data Push" section with "Task
    Field Mapping" — the same table of stored fields to the keys of the flat task JSON (canonical keys,
    with the `parentTaskId` / `groupAnchorId` input aliases), which `monitoring-tasks` uses to
    normalize tasks. The `TasksResponse` shape and the "Fetch All Tasks for view server push"
    requirement are dropped.

## waggle-notion 4.0.0 / waggle-sqlite 3.0.0 / waggle-turso 3.0.0 — no view server push — 2026-12-03

- **Requires `waggle` 5.0.0 or later.** "Pushing Data to View Server" is removed, and waggle 4.x's
  `viewing-tasks` loads the board through that section, so a 4.x core with these providers opens an
  empty board. Update core and providers together.
- The section's field table stays, renamed "Task Field Mapping".
- **sqlite / turso**: the table now lists `created_at` → `createdAt`, which the query already returned.

## 4.3.0 — Parent Task and Blocked By point one way only — 2026-12-02

A Notion workspace had `Parent Task` and `Blocked By` changed to two-way relations synced to themselves: linking
A to B also wrote A into B's same field, so every pair pointed both ways. Both tasks of each dependency looked
blocked (Ready tasks never reached the next-task list or dispatch), and parents looked like their own children's
children. The schema now says so explicitly, and monitoring reports such pairs.

- **`waggle` 4.2.0 → 4.3.0** (MINOR):
  - **Spec**: `provider-contract` task schema adds one constraint: `parentTask` and `blockedBy` point one way;
    a provider may show the reverse direction in a separate field waggle never reads or writes, never in the
    same field. No new canonical field.
  - **`monitoring-tasks`**: new "Relation Health" section. `scripts/check-relations.sh` reports tasks that
    list each other in `Parent Task` or `Blocked By` (once per pair, open pairs first) and tasks that list
    themselves. Tasks whose relations the provider returned only in part (Notion: more than 25 items) are
    listed as an incomplete check. Nothing is removed automatically. Tests: `tests/run-check-relations.sh`
    (in CI). Its suggested fix says to correct the relation itself before removing single links.
  - **`executing-tasks`, `managing-tasks`**: honor the provider's relation direction check before
    dispatching or writing, even when session bootstrap was skipped.

## waggle-notion 3.11.0 — two-way relations with a separate reverse property — 2026-12-02

- Setup creates `Blocked By` with the reverse property `Blocking` and `Parent Task` with `Sub-tasks`
  (`RELATION('<ds>', DUAL '<reverse>' '<id>')`), so people can see dependents and children in Notion. waggle
  still reads only `Blocked By` and `Parent Task`. Existing one-way relations keep working; nothing is migrated.
- Schema validation adds a relation direction check. `notion-fetch` shows a relation's synced property only as
  a base64 ID and never a property's own ID, so `scripts/check-relation-sync.sh` compares it with the property
  IDs from one query row. A relation synced to itself, or to another field waggle reads (e.g. `Parent Task` ⇄
  `Blocked By`), is an error that gives the `ALTER COLUMN ... SET RELATION(..., DUAL ...)` fix. Writes,
  status transitions and dispatch stop; read-only reports (monitoring, listing) continue after the error so
  the affected pairs can still be found. The fix is not run automatically, because the reverse links already
  written need a person to decide their direction. With only the official connector (no property IDs) the
  state is `unknown` and the operation continues. Tests: `tests/relation-sync/run.sh` (in CI).
- `query-tasks.sh` takes an optional fourth argument `<limit>`: one request with that `page_size`, no further
  pagination. The relation direction check uses it to read one row. Tests: `tests/query-limit/run.sh` (in CI).
- `Blocked By` auto-repair (a missing Core field) adds the relation with the `Blocking` reverse property.

## 4.2.0 — Group Anchor: group top-level tasks under one representative — 2026-12-02

A new Extended field, `Group Anchor`, marks tasks that are handled together (for example, the design task and
the implementation task of the same round) without reusing Parent Task (hierarchy, status cascade) or Blocked
By (dependency, execution gating). It is a one-way self-relation that holds 0 or 1 task and points to the
group's representative, the anchor. Groups are stars, one level deep; only top-level tasks take part; a
Cancelled task cannot be newly chosen as an anchor (a Done one can). It never changes a status and never
blocks execution.

Release the providers first: `waggle` 4.2.0 needs `waggle-notion` 3.10.0, `waggle-sqlite` 2.5.0 or
`waggle-turso` 2.5.0 for the property, the group queries and the guarded writes. With an older provider the
field is absent and grouping is skipped with a warning.

- **`waggle` 4.1.1 → 4.2.0** (MINOR):
  - **Spec**: `provider-contract` task schema and `waggle-protocol` define the field, its keys (`groupAnchor`,
    `groupAnchorId` in the view server, saved views and validation) and its constraints.
  - **`validating-fields`**: new `scripts/validate-group-anchor.sh` checks the shape of one task after the
    intended write — at most one anchor, no self-reference, no chain, top-level only in both directions
    (including giving a Parent Task to a grouped task or an anchor), no newly chosen Cancelled anchor. It fails
    closed when the members lookup or the anchor fetch did not complete. Tests: `tests/run-group-anchor.sh`
    (in CI).
  - **`managing-tasks`**: sets, replaces, clears and reads groups; validates before creating, writes the
    relation on the returned page ID, and reports partial success instead of creating the task twice. Mixed
    Group Anchor / Parent Task requests are written in an order that keeps every intermediate state valid.
  - **`monitoring-tasks`**: new Group Health section from `scripts/check-groups.sh` (provider-neutral input;
    anchors outside the scope are fetched as lookup data only): Cancelled, missing or unfetchable anchors,
    chains, cycles, self-references, grouped subtasks, more than one value. Tests:
    `tests/run-check-groups.sh` (in CI).
  - **`viewing-tasks` / `managing-views`**: `groupAnchorId` in the task data (optional; older payloads omit
    it). The detail panel shows the anchor and, on an anchor, its grouped tasks. Cowork artifacts map the
    `Group Anchor` property.
  - **Evals**: `core/evals/` adds `group-set-anchor` and `group-reject-chain`.

## waggle-notion 3.10.0 — Group Anchor property — 2026-12-02

- Schema check lists `Group Anchor` as an Extended relation and auto-repair adds it with its own
  `ADD COLUMN "Group Anchor" RELATION('<TASKS_DS_ID>')` call. `notion-setup` adds it in Step 4b.
- Relation writes for Group Anchor and Parent Task are replace-only. Group members are found with a
  `relation contains` filter on the uncapped query tool; with only the official connector the lookup is
  reported as unverifiable, never as "no members".
- Notion cannot write conditionally, so the constraints are checked before writing (best effort);
  monitoring reports what slips through.

## waggle-sqlite 2.5.0 / waggle-turso 2.5.0 — Group Anchor column — 2026-12-02

- `group_anchor_id` column (with index). `init-db.sh` adds it to existing databases and re-reads the column
  set to confirm it; the provider probes for it before the first grouping read or write.
- Group queries, and guarded UPDATE statements for Group Anchor and Parent Task that re-check the structural
  rules (and a newly Cancelled anchor) inside the write, so two writers cannot cross-link two tasks. Turso
  examples tell a statement error from a guard miss. Tests: `providers/sqlite/tests/run-group-anchor.sh` and
  `providers/turso/tests/run-init-db.sh` (in CI).
- `query-tasks.sh` and the view-server mapping carry `group_anchor_id` / `groupAnchorId`.
## 4.1.1 — quality reviewer inherits the session model and gets room to finish — 2026-12-02

- **`waggle` 4.1.0 → 4.1.1** (PATCH — fixes the reviewer stopping without a verdict):
  - **`task-quality-reviewer-agent`** no longer pins `model: claude-sonnet-4-6`; it inherits the model of
    the session that spawns it.
  - **`maxTurns` 4 → 30.** In real use the reviewer hit the 4-turn cap and stopped without a verdict
    (9 times over two weeks, 7 of them right after a tool result), even though it was told to
    return `INSUFFICIENT_CONTEXT` near the cap. The cap now only stops a runaway.
  - The limits that existed to fit 4 turns are gone: at most one knowledge skill, at most 3 files /
    ~10K tokens of reading. The reviewer still checks only what the spec references and does not survey
    a repo, and still returns `INSUFFICIENT_CONTEXT` when it cannot verify.
  - Not evaluated before release: a more capable model and fewer limits are expected to help. Review time
    and the number of reviews that stop without a verdict are to be re-measured after release.

## 4.1.0 — core skills pick the Notion query tool by intent — 2026-11-23

- **`waggle` 4.0.1 → 4.1.0** (MINOR — needs `waggle-notion` 3.9.0 for the same rule on the provider side):
  - **`health-checking`** no longer checks whether one Desktop Extension tool exists by its full name.
    Its Notion query tool check lists every uncapped `notion-query` tool (Desktop Extension or a remote
    connector, whatever the server part of its name), probes each for pagination, and reports a connector
    that declines the user (HTTP 401 or 403, judged by meaning) as its own WARN. A tool that ignores
    `page_size` is reported as such — an old Desktop Extension or a connector without pagination. The
    separate row for the pre-rename extension is gone: that version also lacks pagination, so the
    `has_more` probe already flags it.
  - **`viewing-tasks` / `managing-views`** (Cowork Live Artifacts) bind the uncapped query tool chosen at
    run time. Having both the Desktop Extension and a remote connector is now normal, so instead of
    stopping on two tools named `notion-query` they probe each candidate (even a sole one) and bind the first that answers with
    `has_more`, skipping — and reporting — one that declines the user, and never binding one that ignores
    `page_size`; if none qualifies they stop. The official connector's
    `notion-query-data-sources` is never bound. The generator scripts' examples no longer name a server.
  - **`ingesting-messages` / `managing-tasks`** describe the paginated query tool and the direct-write tools
    without the Desktop Extension's names.
  - **CI**: `core/scripts/check-no-hardcoded-tool-names.sh` rejects full `mcp__<server>__notion-*` names in
    skills, hooks and guidance.
  - **Evals**: `core/evals/` adds three cases for the health check (remote connector only, Desktop Extension
    only, neither). Not run in CI.

## waggle-notion 3.9.0 — works without the Desktop Extension; tools chosen by intent, not by name — 2026-11-23

`notion-provider` named its tools by their full names (`mcp__notion-extension__notion-query` and so on) and
stopped with "install the Desktop Extension" when they were absent. The server part of a full name differs
per environment — a remote MCP connector is named by whoever runs it, and Cowork can show an opaque id such as
a UUID — so in a session without the Desktop Extension nothing matched, even when an equivalent tool was
connected.

- **Tools are described by what they do.** The provider looks for "a tool that queries a Notion database with
  a filter" (unqualified name `notion-query`) rather than a full name, so the Desktop Extension and a remote
  query connector are both recognized.
- **Which query tool to use is now a stated rule.** A session can hold two families of query tools: the
  uncapped `notion-query`, and the official connector's `notion-query-data-sources`, which shares one query
  quota across the workspace on some Notion plans. Use the uncapped one first; use the official one only when
  no uncapped one is available, or when every uncapped one returned a permission error. `page_size` is always
  passed (a remote connector returns only its first default-sized page without it). `notion-search` is still
  never a fallback for filtered queries.
- **Access errors.** A remote connector may decline a user while still listing its tool — HTTP 403 (no
  permission) or 401 (login not verified, reconnect), worded by whoever runs it and often in the user's
  language. On such an error the provider retries with another uncapped tool if there is one, otherwise uses
  the official query, and relays the error text to the user.
- **A query tool that ignores `page_size`** is reported as such (a Desktop Extension older than v0.4.0, or a
  connector without pagination), rather than assuming it is the extension.
- **Relations, attachments and page-body images without the Desktop Extension.** The official connector's
  `notion-update-page` can set relation properties (an array of page IDs; it always replaces, so `append` is
  fetch + merge + write) and files properties (file upload IDs from `notion-create-file-upload`). Reading
  attachments and body images goes through `notion-fetch` / `notion-get-file-download-urls` and an immediate
  download from the shell. These are added as the path after the CLI script and the Desktop Extension, which
  stay first where available. Verified against the official connector on 2026-11-23.
  - Appending to a files property through the official connector resets the existing entries' display names
    (it returns them only as URLs). The provider uses the Desktop Extension for that when it can, and
    otherwise confirms with the user before appending to a non-empty property.
  - The official connector shows signed file URLs (they expire within minutes). The provider downloads at
    once and never pastes such a URL outside the conversation.
- **`providers/notion/CLAUDE.md`** no longer says `notion-update-page` cannot write relations or files.
- **SessionStart guidance** describes the direct-write tools it warns against by what they do instead of the
  Desktop Extension's tool name.
- **Evals.** `providers/notion/evals/` adds four `claude plugin eval` cases for the query-tool choice (both
  families present; the uncapped tool declines the user with a 403, or with a 401 asking to reconnect; the
  Desktop Extension alongside a declining remote connector). Not run in CI.

## 4.0.1 — `managing-tasks` no longer claims a project's "what's next" — 2026-11-02

- **`waggle` 4.0.0 → 4.0.1** (PATCH — skill description and README only; no behavior change):
  - **`managing-tasks` description scoped to individual tasks.** It listed a bare
    "what's next" among its triggers, so a question about a whole project — what
    the project should do next, or how far it has progressed — routed to task
    management even when another installed skill tracks that project. The trigger
    is now "pick the next task", and the description states that a project's next
    step or progress is out of scope. The "next task" recommendation itself (Ready,
    unblocked, by priority then due date) is unchanged, as is the body of the skill.
  - Description length is 1020 characters (limit 1024). The opening sentence was
    condensed to make room; no trigger phrase other than "what's next" was removed.
  - README's usage example `"what's next?"` became `"what's my next task?"` to match.

## waggle-notion 3.8.0 / notion-extension 1.3.0 — read a task's attachments — 2026-08-20

Setting a `files` property has been possible since v2.13.0. **Reading** one was not, in
any environment: the hosted `notion-fetch` reports that a file is attached but cannot
retrieve it, and there is no script path either. So an executor holding only the task
could see *that* something was attached and never what it said — which is exactly the
case where a requirement goes unread.

`notion-read-files-property` is the mirror of `notion-set-files-property`. It works on
any files-type property, not only a Tasks DB.

### Two kinds of entry, handled differently

A files property holds two things, and the difference decides the behavior:

- **Notion-hosted** (from an upload): the bytes are in Notion's storage, reachable only
  through a signed URL that expires after ~1h. The tool fetches these. This is the case
  that needed a tool at all.
- **External** (a pasted URL): Notion stores only the URL — the bytes were never there.
  **The tool does not fetch these.** It returns the name and URL, and the caller uses a
  general-purpose fetcher if it wants the content. The URL is not a secret (it is visible
  in Notion's own UI), so returning it is safe, and returning it is sufficient — there is
  no reason for this server to become a general-purpose fetcher, and every reason not to
  let it reach arbitrary hosts.

### Signed URLs are treated as credentials

Possession of a pre-signed storage URL *is* authorization, for about an hour. So:

- **The URL is never returned** — not in the result, not in an error message, not in a log.
  A hosted entry comes back with `url: null`; that is the credential being withheld, not a
  missing value. Download errors are scrubbed of any URL before surfacing, because the fetch
  layer routinely embeds the failing URL in its own messages.
- **The Notion token is never sent to it.** The URL points at Notion's storage host, not
  `api.notion.com`. The signature is the authorization; attaching a bearer token would hand
  the integration credential to a host with no business holding it.
- **Expiry is checked before fetching**, with a 60s skew so a download does not fail
  mid-transfer. An expired URL triggers one page re-retrieval rather than a 403 that reads
  like a permissions problem and is not one.
- **Redirects are followed manually**, 5 hops max, re-checking each hop: https only, never to
  a loopback, private, link-local, or CGNAT address. The first URL comes from Notion; a
  redirect target does not.
- **Display names never decide the path.** `../../etc/passwd` is reduced to its basename
  before being joined with `out_dir`.

### Delivery

Text-bearing files (`text/*`, json, xml, yaml) come back inline, capped at 256KB with
truncation reported — a 40MB log must not silently become 40MB of context. Everything else
is written under `out_dir` and only the local path is returned. Entries over 50MB,
unrecognized entry types, and requested names matching nothing are listed in `skipped` with
a reason rather than silently dropped.

### Breaking: notion-set-files-property no longer returns the signed URL

The write tool returned the post-update file list including the pre-signed URL of every
freshly uploaded entry. That is a credential — possession is authorization for about an
hour — written into a tool result, and from there into a transcript and any log that
captures one. It was cheap to include, because the PATCH response already holds it; that
is not a reason to hand it out.

A Notion-hosted entry now comes back with `url: null` from both tools. External entries
keep their URL, which is a string the user typed into Notion and not a secret.

**If you were using that URL to read an attachment back**, use `notion-read-files-property`,
which fetches through the signed URL without exposing it. Before this release there was no
other way to reach an attachment's contents, which is presumably why the write shape handed
the URL out in the first place.

### This does not replace a readable spec

Core requires a task to be self-contained: an executor holding only the task's fields must be
able to tell what is required without opening an attachment. This tool makes an attachment
*reachable*; it does not make requirements that live inside one reviewable or hashable, and
the reviewer judges the spec, not the attachment. The norm ships in core 4.0.0 alongside this,
deliberately — the tool is the complement, not the substitute.

Extension test suite 67 → 228 cases. **The extension must be repacked
(`npx @anthropic-ai/mcpb pack .`) and reinstalled** before the new tool appears.

## 4.0.0 — Intent fidelity — 2026-08-19

Three field incidents showed the same failure shape: a task stopped being a record of
what the issuer asked for. A 300-character external request became a 2,688-character
task whose executor could not tell which lines were the issuer's. Text pasted as a
formatting example became requirements — including a feature that does not exist and a
person from an unrelated case — and it PASSed quality review. This release makes a task
hold three properties: only statements that are true, whose authorship and verification
status are distinguishable, and that a human can read.

### Breaking changes

Four, and each of them changes behavior you may be relying on.

1. **`PASS` now means six axes, not five.** The Reviewer gains **Fidelity**: does the
   AC/EP contradict the original request, introduce a proper noun or person without a
   citable source, or commit to a material means the issuer never specified without the
   alternatives having been surfaced. The first five axes all measure *clarity*, so a
   clearly written fabrication satisfied every one of them. Specs that passed before may
   not pass now — that is the intent.

2. **Verdict cache format `v2`, with a changed hash definition.** The hash now covers
   the normalized review input: `Title`, `Description`, `Acceptance Criteria`,
   `Execution Plan`, **reviewer-visible `Context`**, and a rubric identifier. Two
   consequences: **editing `Context` now invalidates a PASS** (it did not before, so a
   citation or constraint could be changed while the verdict stood), and re-review volume
   goes up. The findings block is stripped before hashing and stays harmless — but for a
   new reason, since `Context` is now inside the hash rather than outside it. The
   confirmation log is deliberately **not** stripped: it is issuer evidence the reviewer
   must see, and a confirmed line is sourced by that confirmation. The rule divides
   `Context` by authorship — issuer prose and issuer decisions are specification and stay
   in the hash; pipeline judgments and audit metadata are stripped — so a skill appending a
   bare line to `Context` is now a bug. Parsers must return the parsed version instead of
   discarding it. **Backlog → Ready requires a current `v2` PASS; Ready → In Progress and
   beyond still accept a legacy `v1` PASS** during the migration window, because dispatch
   is cache-only and rejecting `v1` there would strand every existing Ready task — so on
   the cache-only path a `v1` line stays *usable*, validated against the legacy hash it was
   produced under rather than the v2 hash it can never match. On any path that performs a
   live review, `v1` is not a cache hit and a `v2` verdict is produced, so every caller that
   pays for a review upgrades the task it touches. The daily sweep and monitoring sweep the
   rest progressively. Expect the Ready
   Health Score to drop sharply right after upgrading and recover as the sweep runs;
   that is the migration surfacing itself, not new quality debt.

3. **`[INFERRED]` is protocol-reserved and blocks Ready.** Its meaning changes from
   "an inferred line, visible on a Ready task as an audit trail" to "an assertion nobody
   has resolved yet". Tasks the ingest path individually accepted with inferred lines are
   now created at **Backlog**, not Ready, and existing tasks carrying the prefix cannot be
   promoted until the lines are confirmed or removed. `[LOW CONFIDENCE]` is removed
   entirely; the planning agent's disengagement fallback uses `[NEEDS-REFINE]`.

4. **Ready requires PASS — the documented "Save anyway" promotion is gone.**
   `schema-and-transitions.md` described an override that promoted a non-PASS verdict to
   Ready. That override never worked: Layer 1 rejects any supplied non-PASS verdict at
   Ready and above, and downstream guards deny it too. The documentation was wrong, not
   the enforcement. "Save anyway" now means Backlog plus the findings block.

### Calibration was NOT measured for this release

`waggle-protocol` § Calibration Requirement states that a release shipping the Reviewer
MUST measure agreement against hand-labeled samples (recommended bar: ≥80% on 30 tasks),
and a sixth axis is exactly the change that makes the previous measurement
non-inheritable. **It was skipped as an explicit one-time exception decided by the
project owner.** The requirement in the protocol was deliberately left unrelaxed. See
`docs/calibration-results.md` § v4.0.0 for what is and is not known — in particular,
Fidelity's false-positive rate on legitimate specs is unmeasured.

### Added

- **Fidelity axis** in `task-quality-reviewer-agent` and the Layer 2 table, with the
  three questions it asks (contradiction, unsourced introduction, unsurfaced material
  means), its scoring rule, and its comparison baseline.
- **Source citation definition**: the issuer's own words, or a named reference carrying
  identifier, section, the claim it supports, and a version or date for a mutable source.
  One citation supports one assertion; a bare source name is not a citation.
- **`## Original request (verbatim)` / `## Interpreted task`** sections in `Description`
  on the conversational creation path, captured during Description collection — before
  planning runs, since the hash covers `Description`. The verbatim section is optional
  (omitted when the issuer *is* the requester) and read-only to the planning agent.
- **Delegation History** managed block. Delegation appended a bare `Delegated from ...`
  line to `Context`; with `Context` now inside the hash that made the assignment gate's
  own `PASS` stale the instant it was stored, so the next cache-only dispatch rejected the
  task that had just been delegated. Machine-written additions to `Context` now live in a
  delimited block and are stripped before hashing, which also keeps the silent cache-hit
  path that reviewing after the append would have destroyed.
- **Confirmation Log** managed block, recording that a line was adopted into the contract
  rather than originally stated. It is reviewer-visible and inside the hash — a confirmed
  line is sourced *by* the confirmation, so a reviewer that could not see it would judge a
  just-confirmed line unsourced and `[INFERRED]` would be unresolvable in practice.
- **Question taxonomy** (fact vs means, neither carrying a `(Recommended)` option) and
  the **materiality test** that decides when a route choice is escalated at all.
- **Consultation as a task** reachable from the refine loop, not only from ingest.
- **Draft Metadata** returned by the planning agent (`requires_issuer_decision`,
  `unresolved_lines`), so bulk approval can exclude flagged drafts before any review runs.
- **Self-contained spec** requirement: an executor holding only the task's fields must be
  able to tell what is required without opening an attachment.
- Layer 1 rule `verdict_stale_format`. Test suite 38 → 52 cases.

### Changed

- **Bulk approval** in `planning-tasks` Phase 4 excludes drafts carrying an unresolved
  marker or flagged by the planning agent's metadata. It was the last unguarded bulk path:
  the reviewer ran in Phase 5, after the batch was already committed.
- **Monitoring** tested only `Acceptance Criteria` for the substring `[DRAFT`. It now
  tests all four reserved strings across **both** AC and EP — it was blind to a
  `[NEEDS-REFINE]` line and to everything sitting in EP.
- **The daily health check** selected only empty or non-PASS verdicts, so a task whose AC
  was hand-edited while keeping an old PASS was invisible to it. It now also selects
  stale-hash and legacy-format candidates.
- **Delegation and assignment** keep their advisory override, but the prompt now states
  that assignment is allowed while Ready stays blocked.
- **Quoted or sample material** is a style exemplar, not a requirement — in the ingest
  classification guide and the planning agent.
- **Constructed source links are verified at construction** against thread data already
  in hand, and recorded as unverified rather than stored when verification fails.
- The `[Create at Ready]` prompt no longer promises "~90 seconds" (measured: 6m34s).

### Providers

- **waggle-notion 3.7.7** — the `Quality Verdict` column doc named `v1` as the format.
  Corrected to `v2`, noting that `v1` lines on tasks promoted before core 4.0.0 still
  exist and remain dispatchable. Documentation only; no schema change.
- **waggle-sqlite / waggle-turso** — unchanged. Neither restates the cache format.

### Not adopted

An Open Questions field with a relaxed PASS condition; an authorship tag vocabulary in AC
text; a mandatory "what and why" line inside AC; a `rubric=` trailing token instead of a
format bump; a batch size cap; one extra link fetch per task before saving. Each is
recorded with its reasoning in the protocol spec or the relevant skill.

## Turso is unsupported on Cowork, in both tables — 2026-08-19

The provider compatibility tables disagreed. `provider-contract` § Environment Support
listed Turso as unsupported on Cowork; `references/environment-detection.md` §
Provider Compatibility listed it as supported. Only one of them can be right, and a
reader who consulted the wrong one would plan a Turso deployment that cannot
authenticate.

Turso on Cowork is **unsupported**. The reason is credential delivery rather than
connectivity. The provider talks to the database over HTTPS, which Cowork's execution
VM permits, but it needs `TURSO_URL` and `TURSO_AUTH_TOKEN` in the shell
environment. That VM does not inherit the host's environment, and every injection
route that does reach it keeps the values in plaintext — not an acceptable place for a
database credential. Safe delivery needs a Desktop Extension, which does not exist
yet.

Both tables now say No and both carry that reason, stated as a deliberate refusal so
that discovering an injection mechanism is not mistaken for discovering support.

The SQLite row in `provider-contract` picked up the measured reason its counterpart in
`environment-detection.md` already had: the execution VM has no `sqlite3` binary, on
top of the host DB file being unreachable from it.

The two resolver examples in `provider-contract` § Resolving the Skill Directory named
concrete provider scripts. A contract document naming another skill's internal file is
the coupling the project convention forbids, and it invited copying the example
verbatim — the one mistake the `SCRIPT` variable exists to prevent. Both now use the
same neutral placeholder as the contributor documentation.

Documentation only. No skill behaviour, protocol semantics, or script changes.

- **`waggle` 3.0.3 → 3.0.4** (PATCH)

## Skill-directory resolution before shell invocation — 2026-08-19

`${CLAUDE_SKILL_DIR}` is substituted when a skill loads, and the value is a path in
the **agent loop's** filesystem. Where code execution happens in that same filesystem
— CLI and Claude Desktop — the path is directly usable. On Cowork it is not: the agent
loop runs natively on the host while Bash runs in an isolated Linux VM, and the host
path does not exist there. So every `bash ${CLAUDE_SKILL_DIR}/scripts/foo.sh` failed on
Cowork with "No such file or directory", while Read, Glob, and Grep reached the same
path without trouble.

The failure mode was worse than an error. The agent could not find the script, silently
substituted an improvised equivalent, and a deterministic check never ran — nothing
surfaced to the user. `provider-contract` mandated the unresolved form, so this had
spread by design rather than by accident: 55 direct `bash ${CLAUDE_SKILL_DIR}/...`
invocations, and 61 shell-context occurrences in 11 files once the non-`bash` forms
(`cd`, command substitution) are counted.

### New requirement for provider authors

**`provider-contract` gains a requirement.** A provider SKILL.md may no longer invoke a
bundled script as `bash ${CLAUDE_SKILL_DIR}/scripts/foo.sh`. Every shell invocation MUST
first resolve the skill directory, in the same shell invocation, using the canonical
resolver in `provider-contract` § Resolving the Skill Directory, and MUST fail closed
when resolution does not land on the expected file. The § also adds a rule against
feeding a shell-emitted path back into a later shell command.

Third-party providers written the old way keep working on CLI and Claude Desktop and
were already broken on Cowork, so **nothing regresses** — but the MUST is new, and a
provider that wants to work on Cowork has to adopt it. The compliance checklist covers
it, and CI enforces it in this repository.

- **`waggle` 3.0.2 → 3.0.3**, **`waggle-notion` 3.7.5 → 3.7.6**,
  **`waggle-sqlite` / `waggle-turso` 2.4.1 → 2.4.2** (PATCH — the protocol semantics
  are unchanged and CLI / Claude Desktop behaviour is byte-for-byte identical):

#### Fixed

- **Bundled scripts were unreachable from the shell on Cowork** (all three provider
  SKILL.mds, `validating-fields`, `viewing-tasks`, `managing-views`,
  `monitoring-tasks`, `ingesting-messages`, `loading-custom-instructions`,
  `executing-tasks/tmux-parallel.md`): every shell invocation now resolves the skill
  directory in three tiers. (1) **Convert the path** — deterministic, no search; the
  host path carries the `plugin_<id>/skills/<name>` tail, the one segment common to
  all three paths a plugin occupies, so the plugin is identified exactly. This
  matters: skill directory names are not unique across plugins, so a name-keyed
  search could not have disambiguated them. (2) **Scoped search** under
  `.remote-plugins`, narrowed by plugin id, accepted only on exactly one candidate —
  insurance against a change in mount layout. (3) **Fail closed** — the script does
  not run and the caller reports that the operation was not performed.

  CLI and Claude Desktop are unaffected: the `[ ! -d ]` discriminator holds there, so
  the rewrite branch is never entered. If a future runtime stops substituting the
  variable, it expands to empty and the snippet degrades to fail-closed rather than
  to a wrong path.

- **`validating-fields` could report a passing gate that never ran**: the fail-closed
  path honours the skill's own contract — exit 0, with the outcome in the JSON. It
  returns `valid: false` with a `skill_dir_unresolved` error, so a caller inspecting
  `.valid` blocks the transition instead of proceeding. Reimplementing the rules in
  the model is explicitly forbidden: an improvised validator does not error, it
  returns `valid: true`, which is the silent-wrong-answer the gate exists to prevent.

- **Dispatch prompts could carry an unresolvable path** (`executing-tasks`,
  `provider-contract/references/dispatch-completion-template.md`, `turso-provider`):
  dispatch generation substitutes the resolved literal absolute path, and now asserts
  that neither `${CLAUDE_*}` nor `$SKILL_DIR` / `$SCRIPT` survives into the emitted
  prompt or launcher. A dispatched agent runs in its own session where those are
  unset, so a surviving `$SKILL_DIR` expands to an empty path.

#### Changed

- **`provider-contract`** gains § Resolving the Skill Directory as the normative
  source: the canonical resolver, why each clause of it is required, and the rules for
  applying it (same shell invocation; the block is a template parameterised by *this*
  script's path; fail closed, never model-improvised). Script Path Convention rule 3
  is rewritten and a rule 5 added; the compliance checklist gains five items.
- **`CLAUDE.md`** carries the same rule, so the contract and the contributor
  documentation no longer disagree. It also distinguishes reading a bundled file
  (Read / Glob / Grep — nothing further needed) from reaching one through the shell
  (`bash`, `cd`, `source`, command substitution — resolution required).
- **Repeated invocations collapsed into one block plus an argument table** — the
  turso and sqlite filter recipes, the notion relation examples. These were one recipe
  with N argument sets, not N recipes; every place a command is actually issued still
  carries a complete resolver block.

#### Added

- **CI: `skill-dir-resolution`** (`core/scripts/check-skill-dir-resolution.sh`,
  `.github/workflows/skill-dir-resolution.yml`) enforces the resolution contract. The
  fenced shell block is the unit of checking, because each Bash call is a fresh process
  — a resolver in an earlier block does not carry over, which is precisely the failure
  the guard exists to catch. Three properties per block:

  1. **No unresolved use.** `${CLAUDE_SKILL_DIR}` may appear only as
     `SCRIPT=<path>; SKILL_DIR="${CLAUDE_SKILL_DIR}"`. This is an allowlist of one
     form, not a denylist of commands: a denylist would have to enumerate every way a
     path reaches the shell — `bash`, `cd`, `source`, `cat`, shell `grep`, `<`
     redirection, `awk -f`, `PATH` injection, or executing the path with no leading
     command word — and would pass whichever form it forgot.
  2. **Self-contained.** A block that uses `"$SKILL_DIR"` must itself assign it, and
     assign it before first use.
  3. **Complete and fail-closed.** A block that assigns it must carry the whole
     resolver body — both tiers — and a fail-closed guard, with the guard *before* the
     use, so nothing runs against an unchecked path. This catches a block that keeps
     the assignment but drops a clause, including the `#`-for-`##` substitution that
     would silently produce a broken path. Comments do not count toward completeness or
     the guard — whole-line *and* trailing — so a resolver deleted but *described* in a
     comment is still caught. Trailing comments are cut with a small shell-aware
     scanner rather than a `#` split, because the resolver legitimately contains `#`
     inside `${SKILL_DIR#*/plugin_}`, which is the clause most worth checking.
     Uses inside the resolver's own tests are recognised as such, so only the real
     invocation is subject to the ordering rule.

  A site that must fail *open* instead — a best-effort convenience step, never a check
  or a write — declares itself with a `# waggle-ci: fail-open` comment. There is one:
  the terminal auto-open in `executing-tasks/tmux-parallel.md`.

  Only fenced shell blocks are inspected, so prose naming a forbidden pattern and
  comments inside a block still pass.

#### Documentation — Cowork claims corrected

Same measurement run. Behaviour is unchanged everywhere; only reasons and facts change.

- **tmux is installed in Cowork's VM** — the "not available" claim was wrong. Waggle
  still does not offer tmux parallelism there, because whether a pane created inside
  the VM is visible to the user is unverified. Recorded so nobody enables it on the
  strength of tmux merely existing.
- **"Cowork has no persistent filesystem" is not unconditionally true**: the session
  home is per-session and permission-denied from other sessions, while a connected
  folder is host-backed and survives across sessions. Each site now names the layer
  that actually applies — the session home in every case, hence no behaviour change.
- **The ingest lock stays a no-op on Cowork**, but for the right reason: it lives
  under the session home, which a competing session cannot reach. Not "because the
  filesystem is ephemeral". Concurrent access through a connected folder is untested.
- **SQLite stays unsupported on Cowork**, now with the concrete reason: `sqlite3` is
  absent from the VM. The setup guide's "verify sqlite3 is available" step can never
  pass there.
- **Measured tool availability** in the VM: `tmux` and `jq` present, `sqlite3` absent.
  This settles the standing "jq may be missing" concern for Cowork; the general no-jq
  fallbacks stay, being correct for CLI.
- **Environment variables**: confirmed absent for every `CLAUDE_*` variable, so
  detection is sound — but the rule is not absolute, since temp-directory variables
  such as `TMPDIR` are present.
- **The Live Artifact underscore-prefix 400** is reframed as a historical observation.
  Its mitigation (notion-extension v0.5.0+, hyphen-only prefix) is already in effect,
  so the failure condition does not arise; the version floor is kept for that reason.
  The underlying claim is marked untested.
- **"The resolved notion-query MCP tool" was singular but two families are present**
  at once — the notion-extension `notion-query` and the Notion connector's data-source
  tools. `viewing-tasks` and `managing-views` now state the selection rule: match the
  exact unqualified name `notion-query`, never a prefix or substring match (which
  would wrongly pick `notion-query-data-sources`), and stop on real ambiguity.

Verified against the measurements and left alone: the Cowork detection signals, and
the absence of an artifact delete API.

## Cross-skill references replaced with skill-name references — 2026-08-18

Follow-up to the `core/` move. Six places pointed at another skill's files by
spelling a path in prose; those paths never resolved at runtime and quietly went
stale whenever anything moved. The cross-reference rule in CLAUDE.md exists for
exactly this, and the provider plugins were violating the self-reference rule
that `provider-contract` itself states.

- **`waggle` 3.0.1 → 3.0.2**, **`waggle-notion` 3.7.4 → 3.7.5**,
  **`waggle-sqlite` / `waggle-turso` 2.4.0 → 2.4.1** (PATCH — documentation and
  reference hygiene; no behavior change):
  - Prose references to `skills/waggle-protocol/SKILL.md` in
    `ingesting-messages`, `assigning-to-others`, and `managing-tasks` now name
    the `waggle-protocol` skill instead of a path.
  - `notion-provider` referenced `skills/reviewing-quality/references/cache-format.md`
    — a path inside a different plugin, which never resolved from the Notion
    plugin root. It now names the `reviewing-quality` skill.
  - Two scripts pointed at their own SKILL.md by repository path; they now say
    "this skill's SKILL.md".
  - `sqlite-provider` and `turso-provider` addressed their own scripts as
    `${CLAUDE_PLUGIN_ROOT}/skills/<self>/scripts/...` (40 occurrences), the
    pattern `provider-contract` explicitly forbids. Now `${CLAUDE_SKILL_DIR}/scripts/...`,
    which is robust to rename and relocation.

`provider-contract` documented `${CLAUDE_PLUGIN_ROOT}` for provider script
references while its own rule 3 forbids that pattern for a skill's own scripts.
The contract now says `${CLAUDE_SKILL_DIR}` in both places. Resolution timing is
unchanged either way: the runtime substitutes both variables into the SKILL.md
text when the Skill tool loads it, so an On Completion Template carries a
literal absolute path by the time `executing-tasks` copies it into a dispatch
prompt — the dispatched agent never resolves a variable itself.

Three cross-skill script invocations are knowingly left as they are, because
replacing them means changing a flow rather than renaming a path:
`core/agents/task-planning-agent.md` reads a `planning-tasks` template file, and
the SQLite/Turso setup guides call the provider skill's `init-db.sh` /
`turso-exec.sh` directly.

## Core plugin moved out of the marketplace root, skill descriptions fixed — 2026-08-18

The `waggle` core plugin never appeared in the marketplace plugin list, so no
release after 2.15.0 reached Cowork users; only the three provider plugins were
listed and updatable. Three validation rules — enforced by Cowork but not by
`claude plugin validate`, even with `--strict` — were rejecting the core plugin.

- **`waggle` 3.0.0 → 3.0.1** (PATCH — packaging and metadata only; no behavior change):
  - **Core moved from the repository root to `core/`.** Its marketplace entry
    source changes from `./` to `./core`. A plugin's tree must contain exactly
    one `.claude-plugin/plugin.json`; because core was the repository root, its
    tree also contained the three provider manifests (4 in total) and was
    rejected. `providers/` stays where it is. The plugin id is still
    `waggle@waggle` and `${CLAUDE_PLUGIN_ROOT}` / `${CLAUDE_SKILL_DIR}` resolve
    against the plugin root, so installs and in-skill references are unaffected.
  - **`managing-tasks` description shortened** from 1093 to under 1024
    characters, the documented ceiling. Dropped the redundant "If the user
    mentions tasks in any way" sentence and the SessionStart implementation
    note; all trigger phrases are retained.
  - **XML-looking tags removed from two descriptions.** `<store/project>` in
    `managing-tasks` and `waggle-view-<slug>` in `managing-views` became
    `{store/project}` and `waggle-view-{slug}`. Angle-bracket tags are rejected
    in `description`, backticks around them notwithstanding.
  - **`CHANGELOG.md` moved into `core/`** so that
    `${CLAUDE_PLUGIN_ROOT}/CHANGELOG.md`, which the `troubleshooting` skill reads
    for post-upgrade diagnosis, still resolves now that the plugin root is
    `core/` rather than the repository root.
  - Repository paths updated to match the move: `CLAUDE.md`, `README.md`,
    `docs/quality-calibration.md`, `docs/calibration-results.md`, and the
    `validating-fields` workflow.

Note for future edits: `ingesting-messages` sits at exactly 1024 characters,
the limit. Any addition to that description will fail validation.

## Quality gates restructured: structural-only Layer 1, suppression removed, unified planning agent — 2026-07-22

A field report (Cowork session, 2026-07-21) exposed three compounding failures
while a user tried to promote a coordination task to Ready. (1) The Layer 1
`semantic_quality` check hard-rejected two well-specified Japanese ACs because
its verifiable-indicator vocabularies (command names, numeric units, state
verbs) were English-only — while vague English prose containing a `/` or the
word "test" passed. (2) The task had been routed to `code-planning-agent`
solely because its Repository property was set (the URL was reference
metadata on a human coordination task), producing a git-heavy draft that
mismatched the requester's intent and prompted the hand-rewrite that then
failed (1). (3) Two consecutive same-axis REJECTs triggered the 7-day
re-review suppression — freezing the verdict against further edits — even
though the Reviewer had never run and the failing check was a free local
script. Each mechanism amplified the others; all three are addressed here.

- **`waggle` 2.15.0 → 3.0.0** (MAJOR — protocol spec breaking changes):
  - **Layer 1 is structural-only.** The `semantic_quality` keyword heuristic is
    removed from `validate-task-fields.sh`, and the semantic rules
    R-AC1–R-AC3 / R-EP1–R-EP4 are deleted from the protocol spec and the
    `validating-fields` rubric reference. Layer 1 now enforces only
    language-independent structure: non-empty Description/AC/EP, Description
    ≥50 chars, no reserved placeholder (`[DRAFT-AC]` / `[DRAFT-EP]` /
    `[NEEDS-REFINE]` — newly enforced by the script, closing a
    documented-but-unimplemented gap), verdict-line integrity, and
    executor/working-directory invariants. Semantic quality (verifiability,
    groundedness, step richness) is owned entirely by Layer 2's
    `task-quality-reviewer-agent`. Well-specified non-English ACs can now
    reach Ready. The spec adds an explicit prohibition on reintroducing
    semantic keyword gates at Layer 1.
  - **7-day re-review suppression removed.** The `suppressed-until` key is
    retired from the Quality Verdict cache format, together with its
    hash-bypass special case and the creation-time `prior_verdict` hint
    plumbing that existed only to count same-axis failures. Rationale: the
    content hash already deduplicates identical content, every refine loop is
    gated on an explicit user choice, and suppression froze verdicts even
    after users substantively fixed their specs. Legacy v2.x verdict lines
    carrying the key still parse (unknown-trailing-key tolerance); the key
    carries no semantics.
  - **Planning agents unified.** `code-planning-agent` and
    `knowledge-planning-agent` are merged into a single
    **`task-planning-agent`** that judges its investigation mode (codebase
    exploration, domain-template planning, or both) from task content and
    plans to the executor (human-verifiable outcomes for `Executor=human`;
    commands/paths for AI executors). Property-based routing ("Repository set
    → code agent") is removed from `planning-tasks`, the `managing-tasks`
    creation flow, and `running-daily-tasks`. Breaking for anything spawning
    the old agent names.
  - **REJECT recovery is regenerate-first.** On a REJECT verdict,
    `planning-tasks` now offers `[Regenerate with fixes]` (re-spawn the
    planning agent with the reviewer's findings and the user's own wording
    marked as authoritative intent) instead of dead-ending at Backlog. Users
    are never asked to reword their spec to satisfy a gate.
  - **Drift guard.** `skills/validating-fields/tests/run.sh` expands from
    verdict-only coverage to full rule coverage (38 cases, including a
    pure-Japanese-AC regression test and legacy `suppressed-until`
    tolerance), and a new `validating-fields-tests.yml` workflow runs it in
    CI. SKILL.md documents the sync requirement: script, rule docs, and tests
    must change together, with the tests as arbiter.
  - `monitoring-tasks`: the keyword-heuristic debt categories `SHALLOW_AC`,
    `SHALLOW_EP_STEPS`, and `MISSING_CONCRETE_ARTIFACT_EP` are removed with
    the Layer 1 semantic rules; semantic quality debt surfaces through the
    Ready Health Score and the `--deep` Reviewer batch.
  - Unchanged by design: `Executor=human` tasks keep full gate parity
    (deliberate decision — human tasks still deserve reviewed specs).
- **`waggle-notion` 3.7.3 → 3.7.4** (PATCH — companion doc bump): Quality
  Verdict format documentation updated for the retired `suppressed-until`
  key. No behavior change.

## notion-extension tool descriptions: state hosted-MCP boundaries up front — 2026-07-14

In real sessions the model tended to route Notion operations to the hosted
Notion MCP tools first: only 2 of the extension's 5 tool descriptions said
what the hosted tools cannot do, and neither said it in the first sentence.
Tool selection weighs the opening of a description heavily, so the neutral
descriptions read as interchangeable with the hosted equivalents.

- **`notion-extension` 1.2.2 → 1.2.3** (PATCH — description-only; no behavior
  change): every tool description now opens with the factual boundary versus
  the hosted Notion MCP — `notion-query` ("prefer this over notion-search /
  notion-query-data-sources for filtered/sorted queries", plus an explicit
  not-for free-text-search deferral), `notion-update-relation` ("use instead
  of notion-update-page for relation properties"), `notion-upload-image` /
  `notion-set-files-property` ("the only tool that can upload a local
  file..."), `notion-read-images` ("the only tool that returns images the
  model can see — notion-fetch returns text only"). Claims are limited to
  verifiable capability gaps to avoid over-selection; when-not-to-use notes
  added where misuse was plausible. `manifest.json` tool listings updated to
  match. Extension repack required (`npx @anthropic-ai/mcpb pack .`);
  reinstall for Desktop/Cowork.
- **`waggle-notion` 3.7.2 → 3.7.3** (PATCH — companion bump). Bundled
  extension metadata changes only; skill behavior unchanged.

## notion-extension file-upload fixes: MIME mismatch + WAF-block diagnosis — 2026-07-14

A field report (Cowork session, `notion-set-files-property` attaching an HTML
mock) failed with a bare `HTTP 403` on `POST /v1/file_uploads/{id}/send`, which
the session's Claude misdiagnosed as a missing "Insert content" capability.
Investigation with the same integration token showed two independent defects:

1. **WAF block (the reported 403)**: the WAF in front of `api.notion.com`
   serves an HTML block page (non-JSON, so `notionApi` degraded it to a bare
   `HTTP 403`) when the multipart body matches an attack signature — reproduced
   with `javascript:` URIs (`javascript:void(0)`) inside an uploaded HTML file.
   Not fixable client-side; compressing the file to `.zip` is the workaround.
2. **MIME mismatch (latent 400)**: the send declared the type from the local
   extension→MIME map (`.html` and anything else unmapped fell back to
   `application/octet-stream`), but Notion validates the send type against the
   `content_type` it inferred from the filename at create time — so even
   WAF-clean `.html` uploads failed with a 400 mismatch.

- **`notion-extension` 1.2.1 → 1.2.2** (PATCH — bug fixes): the send now echoes
  the create response's `content_type` (falling back to the local map only when
  Notion infers none), making the declared type match by construction for any
  extension; and a 403 with a non-JSON body now raises a diagnostic error
  naming the WAF block and the `.zip` workaround (new pure helper
  `apiErrorDetail`, unit-tested) instead of a bare `HTTP 403`. Verified against
  the live API: benign `.html` uploads now succeed, WAF-blocked uploads surface
  the hint, images unaffected. Extension repack required
  (`npx @anthropic-ai/mcpb pack .`); reinstall for Desktop/Cowork.
- **`waggle-notion` 3.7.1 → 3.7.2** (PATCH — companion bump). The bundled
  extension's upload behavior changes; skill behavior is unchanged.

## notion-extension query "Premature close" fix — 2026-07-01

`notion-query` (and other tools going through `@notionhq/client`) intermittently
failed with a Node `Premature close` error against the Notion API, even though
direct REST calls with the same `NOTION_TOKEN` succeeded reliably (verified via
curl: metadata fetch, paginated queries up to 100 rows/1.15MB, cursor-based
continuation — all 200 OK). Root cause: `@notionhq/client` falls back to its
bundled `node-fetch` v2 unless an explicit `fetch` is passed to its constructor,
and node-fetch v2 has a long-standing bug in its chunked-response termination
detection ([node-fetch/node-fetch#1576](https://github.com/node-fetch/node-fetch/issues/1576))
that misfires depending on how the response body is split across TCP packets —
intermittent by nature, and not reproducible via curl or Node's built-in fetch.

- **`notion-extension` 1.2.0 → 1.2.1** (PATCH — bug fix): `new Client({ auth, fetch })`
  now passes the built-in Node 18+ `fetch` (already required elsewhere in the file
  for the File Upload API) into the Notion SDK client, routing
  `notion.databases.query()` / `notion.pages.update()` / `notion.pages.retrieve()`
  through the same undici-based client as the rest of the extension instead of
  through `node-fetch`. Extension repack required (`npx @anthropic-ai/mcpb pack .`);
  reinstall for Desktop/Cowork.
- **`waggle-notion` 3.7.0 → 3.7.1** (PATCH — companion bump). The bundled extension's
  HTTP client changes, but the provider plugin's external skill behavior is
  unchanged.

## Quality Verdict integrity check at Ready / In Progress — 2026-06-17

Telemetry surfaced a quality-gate bypass where a batch flow (a manually-invoked
`running-daily-tasks` run) promoted tasks to `Ready` by writing a self-authored
`PASS` Quality Verdict instead of running `reviewing-quality` — the "hash" was a
human-readable mnemonic (e.g. `line0612a`) rather than a real `sha256("Title|Description|AC|EP")`
prefix, and the timestamp was a placeholder. Because the Ready gate was advisory
(SessionStart guidance, no verification), a fabricated verdict satisfied it.

- **`waggle` 2.14.0 → 2.15.0** (MINOR — new validation; no schema change):
  - `validating-fields` now accepts an optional `qualityVerdict` canonical field and, on
    `Ready` / `In Progress` transitions, **deterministically rejects a malformed verdict**
    (a string whose `hash` is not a real `[0-9a-f]{8}`, e.g. a mnemonic) and a **non-PASS**
    verdict. A fabricated, hand-authored verdict can no longer pass the field validator.
  - An absent verdict stays a warning (not a hard error): it may be written in a separate
    update, and the content-hash match (`hash == sha256("Title|Description|AC|EP")[:8]`) is
    verified by the org-layer hook, out of scope for this provider-agnostic check.
  - `validating-fields/SKILL.md` documents the new `qualityVerdict` field, its construction
    from Notion (`Quality Verdict` rich_text) and SQLite/Turso (`quality_verdict`), and the
    Ready/In Progress requirement. New `skills/validating-fields/tests/run.sh` covers the cases.
  - Known limitation: a mnemonic hash that is coincidentally all-hex (e.g. `fac0618a`) passes
    the format check; catching it requires the content-hash recompute, deferred to the
    org-layer hook (which can fetch the task content).
  - Providers unchanged.

## Start Date extended field — 2026-06-17

A new optional `Start Date` extended field complements the existing `Due Date`, letting a task
express a planned work window (start → due). Previously the schedule views had to *guess* when work
began — the Gantt chart derived a bar's start from `dispatchedAt` (falling back to `dueDate`), which
is a heuristic rather than a plan. `Start Date` is a standard `date` field (ISO 8601), optional with
graceful degradation exactly like `Due Date`: no validation, no status-transition gating.

- **`waggle` 2.13.0 → 2.14.0** (MINOR — new extended field + view-server data model):
  - `waggle-protocol` Extended Fields and `provider-contract` task-schema gain `Start Date | date | `startDate``; the canonical JSON shape and query-output example carry `startDate`.
  - View server `Task` type carries `startDate`, pushed through by every provider. **Full view integration**: detail panel shows it; List view adds a sortable `Start Date` column; the filter bar gains a `Start Date` has/none filter (persisted as `?start=`); the Calendar plots a task on its start day (marked `▶`) in addition to its due day; the Gantt now uses `startDate` for the bar start when present, falling back to the prior `dispatchedAt → dueDate` behavior.
- **`waggle-notion` 3.6.0 → 3.7.0** (MINOR — new optional property):
  - `Start Date` maps to a Notion `date` property (`task_start_date`). It is a plain date, settable via `notion-update-page` — **no extension repack required**. Auto-repair DDL `ADD COLUMN "Start Date" DATE`; the setup guide creates it on fresh boards.
- **`waggle-sqlite` 2.3.0 → 2.4.0** and **`waggle-turso` 2.3.0 → 2.4.0** (MINOR — new column):
  - `start_date TEXT` column. `init-db.sh` also migrates existing DBs via the same idempotent `pragma_table_info`-guarded `ALTER TABLE ... ADD COLUMN` pattern used for `attachments` (Turso does it as query-then-ALTER over the HTTP API).

## Attachments extended field (`file[]`) — 2026-06-08

A new optional `Attachments` extended field lets tasks carry files **as task data** (a property), portable across providers. This closes the gap where `rich_text` fields (Description / Acceptance Criteria) cannot hold images and PR #69 only covered page-**body** images. The abstract type is `file[]` — an array of file descriptors `{url, name, mime_type?, size?}` that **reference** hosted bytes rather than holding them, because file hosting is a per-provider capability (`supportsFileHosting`), not just a column type.

- **`waggle` 2.12.0 → 2.13.0** (MINOR — new extended field + view-server data model):
  - `waggle-protocol` Extended Fields gains `Attachments | file[]`; `provider-contract` task-schema documents the `file[]` descriptor shape, the canonical JSON, and a `supportsFileHosting` Provider Mapping table (Notion=true, SQLite/Turso=false). Waggle has no runtime capability negotiation — `supportsFileHosting` is guidance for skills: against a non-hosting provider, require an externally-hosted URL and never upload a local file.
  - View server `Task` type carries `attachments`; providers push it through. No UI rendering yet — Notion `file`-type URLs are signed and expire ~1h, so rendering a pushed URL in a long-lived view would break; deferred to a follow-up.
- **`waggle-notion` 3.5.0 → 3.6.0** + **`notion-extension` 1.1.0 → 1.2.0** (MINOR — new write surface):
  - `Attachments` maps to a Notion `files` property. New `attach-file.sh` (CLI/`NOTION_TOKEN`) and `notion-set-files-property` MCP tool (Desktop/Cowork) set/append files — `notion-update-page` cannot. Local files upload via the File Upload API (reusing the body-image flow); external URLs store as-is; append is read-modify-write. Auto-repair DDL `ADD COLUMN "Attachments" FILES` (live-confirmed), best-effort with graceful manual fallback.
  - Extension repack required (`npx @anthropic-ai/mcpb pack .`); reinstall for Desktop/Cowork. New helper unit tests (`mimeForAttachment`, `validateSetFilesInput`, `toWritableFiles`).
- **`waggle-sqlite` 2.2.0 → 2.3.0** and **`waggle-turso` 2.2.0 → 2.3.0** (MINOR — new column, no hosting):
  - `attachments TEXT DEFAULT '[]'` JSON-array column (same convention as `tags`/`assignee`). `init-db.sh` now also migrates existing DBs via an idempotent `pragma_table_info`-guarded `ALTER TABLE ... ADD COLUMN` (Turso does it as query-then-ALTER over the HTTP API). `supportsFileHosting=false` — values must be externally-hosted, caller-supplied URLs.

## Findings block carried into ingesting-messages deferred creates — 2026-06-06

Follow-up to v2.11.0 (its explicitly deferred item). `ingesting-messages` Phase A.5 runs the quality review before the task exists, so `reviewing-quality` returns the verdict and findings block to the caller instead of writing them (deferred-write contract). v2.11.0 updated the contract but not `ingesting-messages` itself — the returned findings block was ignored, so DM-sourced tasks accepted with a `NEEDS_REFINEMENT` / `REJECT` verdict carried only the one-line verdict: a later `/planning-tasks` run or Ready-transition gate fell back to verdict-only display with no record of *what* to fix.

- **`waggle` 2.11.0 → 2.12.0** (MINOR — behavior change in `ingesting-messages`; no schema change):
  - Phase A.5 holds the returned findings block in memory alongside the verdict; on non-PASS creates (any status) Step 3 appends it to the task's `Context` in the same create payload, mirroring what `reviewing-quality` writes itself for existing tasks.
  - `task-creation-templates.md` Common Fields and the Ready+ rule document the carry: never attach a block whose hash does not match the `verdict_string` being written.
  - Phase B edit invalidation now covers the block: editing a draft discards verdict + block together; Re-review carries the freshly returned block, Defer omits both.
  - `reviewing-quality` drops the "ingesting-messages currently ignores the returned findings block" interim note — the contract now holds for all creation-time callers.

## Creation-time quality gate + findings persistence — 2026-06-06

In a planning-assisted `managing-tasks` creation (user asks the planning agent to draft AC/EP), a `NEEDS_REFINEMENT` Reviewer verdict led to the task being silently created at Backlog — no user choice — and the Reviewer's gaps and suggested fixes survived only in chat (only the one-line `Quality Verdict` string was persisted). Two root causes: the task-creation flow had no instruction for branching on a creation-time verdict (the equivalent gate already existed in `planning-tasks` Step 5 and `ingesting-messages` Phase B), and no skill persisted the findings anywhere — which also made `schema-and-transitions.md`'s "present the cached gaps + suggested fixes" instruction unfulfillable on the cache-only pre-Ready path. A further mismatch: the Reviewer's gaps are usually requester-side information (who approves, what the brief is), so the existing "re-spawn the planning agent with the fixes attached" refinement could never resolve them without asking the user.

- **`waggle` 2.10.0 → 2.11.0** (MINOR — behavior change + new protocol convention; no schema change):
  - `managing-tasks` task-creation-flow gains "Planning-Assisted Creation & Creation-Time Quality Gate": agent-drafted AC/EP gets a live `reviewing-quality` review before the task is created; on non-PASS the user explicitly chooses `[Refine now] [Create at Backlog as-is]` — never a silent Backlog create. The refine loop asks the user one concrete question per requester-side gap, re-plans with the answers, and re-reviews — repeating until PASS, until the user parks the task, or until the existing suppression guard (2 consecutive same-axis failures → 7-day freeze) ends it. Status Auto-Determination now requires verdict PASS (in addition to the Rubric) when a creation-time verdict exists.
  - `reviewing-quality` persists non-PASS gaps/fixes as a **Quality Review Findings block** on the task's `Context` field in the same step as the verdict cache write: at most one block per task, hash-tied to the verdict line for staleness detection, replaced on re-review, removed on PASS, stripped from `Context` before the spec reaches the Reviewer agent. Cache hits on non-PASS verdicts now return `gaps`/`fixes` read from the block, making them presentable on cache-only hot paths. A "Deferred-write contract" section covers creation-time callers (block returned in-memory and carried in the create payload; the in-memory previous verdict feeds the suppression check).
  - `planning-tasks` Step 5 `NEEDS_REFINEMENT` adopts the same user-driven loop (`[Refine now] [Save anyway]`, questions before re-plan, until PASS / save / suppression), replacing the at-most-once re-plan that skipped the user. REJECT and batch-mode notes point at the persisted findings.
  - `managing-tasks` pre-Ready quality gate documents where the cached gaps/fixes actually come from (the persisted block) and the fallback when they are absent or stale.
  - `waggle-protocol` Quality Spec gains a "Findings Persistence" section; the `Context` extended-field description notes the managed block; `managing-tasks` planning-assisted creation joins the allowed live-Reviewer call sites.
- Providers unchanged — the block lives inside the existing `Context` column.
- `CLAUDE.md` documents that plugin-level subagents under `agents/` are a stable public interface (not skill internals) — multiple skills already spawn them by name; renaming one is a breaking interface change.
- Out of scope (follow-up): carrying the findings block into `ingesting-messages` deferred create payloads (`reviewing-quality` documents that the returned block is currently ignored there).

## Output discipline — suppress step-by-step narration — 2026-06-06

Skill flows narrated every internal step to the user ("Now I'll detect the provider…", "Config resolved. Now validating the schema.", verdict hashes, view-server push results). A single `managing-tasks` task creation produced ~20 such one-liners around its tool calls — protocol internals relayed as chat, burying the messages that matter (prompts, gate verdicts, the final summary). Root cause: no skill carried any output-style directive, so the agent fell back to its default narrate-every-transition behavior, amplified by the fine-grained step structure and the 6+ SKILL.md loads per flow.

- **`waggle` 2.9.0 → 2.10.0** (MINOR — behavior change across all workflow skills):
  - Every user-invocable workflow skill (12 core) gains an `## Output Discipline` section: no step-transition narration, no protocol internals; user-facing text is limited to (a) prompts needing input, (b) errors/warnings, (c) intermediate results that change the outcome — e.g. a non-PASS quality verdict and its gaps, which explain why a task lands at Backlog instead of Ready (PASS verdicts fold silently into the final summary), and (d) the final result summary.
  - Every shared skill (8 core) gains a `**Silent operation:**` line: return results to the invoking flow; the caller owns all user communication; only errors, warnings, and prompts required to proceed surface directly.
  - `provider-contract` adds the silent-operation rule as a contract requirement for provider skills, so a waggle flow's user-visible output is identical regardless of backing provider.
  - `waggle-protocol` and `provider-contract` themselves carry no Output Discipline block — they are specification documents, not pipelines.
  - `CLAUDE.md` Key Conventions documents the pattern so new skills include the matching block.
  - Wording follows skill-creator guidance: explain the why instead of bare MUSTs, keep the block lean, generalize rather than enumerate specific offenders.
- **`waggle-notion` 3.4.0 → 3.5.0, `waggle-sqlite` 2.1.0 → 2.2.0, `waggle-turso` 2.1.0 → 2.2.0** (MINOR each):
  - `{provider}-provider` skills gain the `**Silent operation:**` line; `{provider}-setup` skills gain the `## Output Discipline` section.

## Give planning and reviewer agents the Skill tool — 2026-06-05

The planning agents drafted AC / Execution Plans from generic knowledge only. Org-distributed knowledge and operational skills (installed plugins) were invisible to them: a restricted `tools:` list excludes the `Skill` tool, and excluding the `Skill` tool also removes the available-skills listing from the agent's system prompt (verified empirically — an agent with `tools: Read, Bash, Grep, Glob` reports no Skill tool and no skills list, while an all-tools agent sees both). Adding `Skill` gives the agents the catalog *and* the ability to load a skill properly, so AC/EP can be grounded in domain procedures instead of re-derived from scratch.

- **`waggle` 2.9.0** (MINOR — agent capability extension; no skill or provider changes):
  - `agents/code-planning-agent.md`, `agents/knowledge-planning-agent.md`, `agents/task-quality-reviewer-agent.md`: `tools` now include `Skill`.
  - Planning agents gain one design-step instruction: if the available skills list contains domain-knowledge or operational skills relevant to the task, invoke them via the Skill tool before drafting, and ground AC/EP in what they prescribe.
  - Reviewer gains a bounded allowance: may invoke at most one read-only knowledge skill to ground its judgment (`maxTurns: 4` is unchanged and remains the hard cap).
  - **Generic by design.** Waggle names no specific skills or plugins; which skills exist is an installation concern. Org-specific nudging (e.g. "use these plugins for this domain") belongs in org extension plugins — e.g. a `SubagentStart` hook that injects `additionalContext` for these agent types.

## Page-body image upload & read support (Notion provider) — 2026-06-05

The Notion provider previously handled only database properties — there was no way to paste an image into a task page body, or to make images pasted there (mockups, screenshots a human added as context) visible to the agent. Both directions now exist on both access paths (Desktop Extension MCP tools and CLI bash scripts).

- **`notion-extension` 1.0.0 → 1.1.0** (MINOR — two new tools; `providers/notion/extension`).
  - **`notion-upload-image`**: appends an image block to a page body from exactly one of `file_path` (local file, sent through the Notion File Upload API: `POST /v1/file_uploads` → multipart send → attach; single-part cap 20MB) or `external_url` (embedded as an external image block, no upload). Optional `caption`. Returns a minimal echo `{ok, page_id, block_id, image_type, filename?}`. The File Upload endpoints are called via the Node 18+ built-in `fetch` because the pinned `@notionhq/client` 2.3.0 predates that API — the SDK is intentionally **not** bumped (newer majors move `databases.query` to the dataSources API and would destabilize the existing tools); a startup guard exits with a clear error if `fetch` is unavailable. All raw fetches (REST calls and image downloads) carry a 30s `AbortSignal` timeout so a hung connection cannot block the MCP server.
  - **`notion-read-images`**: walks the page's block tree (`blocks.children.list`, paginated; recurses into toggles/columns/callouts to depth 3, never into `child_page`/`child_database`), downloads each image block, and returns the images as **inline MCP image content** the model sees directly — preceded by a text part with a JSON summary (`{count, total_found, images:[{index, block_id, mime_type, size_bytes, caption, source_type}], skipped}`) whose `images` order matches the image parts. Notion's `file`-type URLs are signed and expire after ~1 hour, so the tool downloads immediately and callers never touch URLs. Optional `max_images` (default 10), `block_ids` filter (dash-insensitive), `include_nested`. Images over 5MB, non-raster types (svg/tiff/heic — Claude vision cannot view them), and requested `block_ids` matching no image are reported in `skipped` with a reason instead of returned.
  - Image-handling logic that needs no network (MIME map, upload-input validation, image-block collection/recursion classification) lives in a new `server/helpers.js`, unit-tested in `providers/notion/tests/extension/` (`run.sh`, 33 cases). The network handlers are verified manually against a real workspace.
- **`waggle-notion` 3.3.1 → 3.4.0** (MINOR — new feature surface).
  - **CLI parity scripts** (`providers/notion/skills/notion-provider/scripts/`): `upload-image.sh <page_id> <file_path|--url <url>> [caption]` and `download-images.sh <page_id> [output_dir]`, following the existing `update-relations.sh` conventions (NOTION_TOKEN + jq preflight, `Notion-Version: 2022-06-28`, 429 `retry_after` / 500 exponential-backoff retry). The download script saves to `<output_dir>/<block_id>.<ext>` and prints a JSON manifest, skipping images over 5MB (curl `--max-filesize` + post-download size check — mirrors the extension's inline limit); on CLI the agent then views the files with the Read tool (the MCP inline-image return only exists on the extension path).
  - **`notion-provider` SKILL.md** gains a "Page Body Images" section with the same per-environment path detection as relation updates (CLI → bash scripts via shell `NOTION_TOKEN`; Claude Desktop / Cowork → extension MCP tools, v1.1.0+ detected by tool availability) and the caveats (capability, size caps, URL expiry).
  - **"Insert content" capability is required for uploads** — verified live: a token with only Read/Update content passes `POST /v1/file_uploads` and the multipart send, then fails at the block-append step with `403 restricted_resource`. Both the extension server and the bash script append a remediation hint (enable Insert content at notion.so/profile/integrations) to that error. The extension README, manifest `user_config` description, and `notion-setup` setup-guide previously instructed Read (+Update) content only and now name all three capabilities.
  - File Upload API confirmed working against `Notion-Version: 2022-06-28` (the version used everywhere in the provider) — no version-header change needed.

## Strengthen SessionStart guidance with reviewing-quality bypass note — 2026-06-01

Follow-up to the SessionStart soft-guidance change (below). That change removed the hard Ready+ Quality-Verdict gate (#66); the intent to prevent **bypassing the `reviewing-quality` review** before a Ready+ promotion was left only implicitly covered by "route through the skills." A payload-based hard re-enforcement was considered and rejected: the only Waggle-distinctive signal in an `update-page` payload is the `Quality Verdict` property name, and in an OSS context that name could collide with an unrelated database's column — so any deny keyed on it risks a false positive. Enforcement on this path is therefore left advisory; the guidance is made explicit instead.

- **`waggle-notion` 3.3.0 → 3.3.1** (PATCH — guidance text only; no logic, interface, or behavior change). `providers/notion/hooks/session-guidance.sh` now states: before moving a task into a Ready+ status (`Ready` / `In Progress` / `In Review` / `Done`), a live `reviewing-quality` run must produce a fresh `Quality Verdict` written in the same update as the Status change, and a task must never be promoted to Ready+ with a bare Status-only write. The stale "the Quality-Verdict gate" phrasing (which implied an enforced gate that no longer exists) was reworded to "the quality review (AC/EP rubric + reproducibility check)."
  - This remains **advisory, not enforced** — nothing blocks a direct write. It is the strongest available nudge against the one bypass path that cannot be detected without false positives (a bare `Status=Ready+` write carrying no Waggle-distinctive property).
  - Test: `providers/notion/tests/hook/run.sh` adds an assertion that the injected guidance contains the `reviewing-quality` + `Ready+` clause (now 12 cases).

## Replace the PreToolUse hard-deny guard with SessionStart soft guidance — 2026-06-01

The PreToolUse guard (PRs #65 / #66, below) hard-denied direct Notion MCP writes that *looked like* a Waggle Task page. The "looks like a Task page" decision was a pure property-name fingerprint with no way to scope the write to the configured Tasks data source: `update-page` / `update-relation` payloads carry only a `page_id` (no parent data source), a fetch is infeasible in a synchronous 5s hook, and on Cowork the Tasks-DB id is not even available to the hook. As a result the guard **false-positive-denied unrelated Notion databases** — e.g. any create touching `Title`+`Description` (two "common" fields), or any write setting `Status` to a common value like `Done`. No smarter fingerprint can fix this on the unscopable path. We chose to stop enforcing at the tool boundary and instead **guide** the model.

- **`waggle-notion` 3.2.0 → 3.3.0** (MINOR — enforcement mechanism replaced). Removes the PreToolUse hard-deny guard and replaces it with a non-blocking **SessionStart** guidance hook.
  - **Removed.** `providers/notion/hooks/check-task-write.sh` and its test suite (`providers/notion/tests/hook/` — `run.sh`, `driver.sh`, 30 fixtures + transcripts). The off-switches `WAGGLE_TASK_WRITE_GUARD` and `WAGGLE_QUALITY_GATE` no longer exist (there is nothing to switch off — guidance never blocks). The Ready+ Quality-Verdict *gate* (#66) is likewise no longer enforced at the hook boundary; the `reviewing-quality` pipeline and the advisory cache checks in `managing-tasks` / `executing-tasks` are unchanged.
  - **Added.** `providers/notion/hooks/session-guidance.sh`, a SessionStart hook (matcher `startup|compact|resume`) that injects standing `additionalContext`: Task pages live in the Waggle Tasks database; do not write them directly via `notion-create-pages` / `notion-update-page` / `notion-update-relation`; route every task operation through the Waggle skills; direct writes bypass the AC/EP rubric, executor invariants, Acknowledged At auto-set, subtask cascading, and the Quality-Verdict gate; reads are fine. The Tasks data-source id is embedded only when `WAGGLE_NOTION_TASKS_DB_ID` is set. The `compact` source re-injects the guidance after context compaction so it is not lost.
  - **Same fail-open wrapper** as the old guard: `P="${CLAUDE_PLUGIN_ROOT:-}/hooks/session-guidance.sh"; [ -f "$P" ] && exec bash "$P"; echo '{}'`. On Cowork-Windows (`${CLAUDE_PLUGIN_ROOT}` empty) the script is unreachable and the wrapper emits a clean no-op.
  - **`skills/managing-tasks/SKILL.md`** description no longer claims direct writes are "blocked by a PreToolUse hook"; it states they skip quality gates and that a SessionStart reminder reinforces routing through the skill.
  - **Trade-off (intentional).** Zero false positives — no Notion write is ever blocked. Bypass suppression is now **advisory, not enforced**: a determined or forgetful agent can still write a Task page directly. Hook availability on Mac Cowork is unverified and is to be confirmed on-device (does SessionStart fire, and does the guidance survive compaction).
  - **Tests.** `providers/notion/tests/hook/run.sh` now exercises the guidance script (well-formed SessionStart JSON; id embedded only with the env var; fail-open on bad stdin), the wrapper (unresolved vs. resolved `CLAUDE_PLUGIN_ROOT`), and the SessionStart matcher (`startup`/`compact`/`resume` match, `clear` does not).

## PreToolUse Ready+ verdict gate — unreviewed tasks cannot enter Ready+ — 2026-05-29

Builds on the PreToolUse guard (same date, below). A live-log audit (`waggle_live_review_report.html`, 2026-05-28) found that **97% (29/30) of sessions with a live trigger never invoked `reviewing-quality`** and the `task-quality-reviewer-agent` subagent ran **zero** times. The cause is structural: every entry skill's `reviewing-quality` invocation was natural-language prose with no hard mechanism, and the real gates (`managing-tasks` Backlog→Ready, `executing-tasks` dispatch) only *read* the `Quality Verdict` cache advisorily. With the live reviewers rarely running, the cache stayed empty/`UNREVIEWED`, so the advisory gates passed everything. This entry adds a hard, payload-deterministic gate so the invariant no longer depends on the model remembering to run a prose step.

- **`waggle-notion` 3.1.0 → 3.2.0** (MINOR — gate extension). Adds a **Ready+ verdict gate** to `providers/notion/hooks/check-task-write.sh`: a create/update that promotes a Task to a Ready+ status (`Ready` / `In Progress` / `In Review` / `Done`) is **denied** unless the same payload carries a valid `Quality Verdict`.
  - **Invariant.** A write that sets Status to a Ready+ value must include a `Quality Verdict` matching `^(PASS|NEEDS_REFINEMENT|REJECT) hash=[0-9a-f]{8} @<iso> v1` (non-`UNREVIEWED`). `NEEDS_REFINEMENT` / `REJECT` are accepted — a user can still "Save anyway" with a real verdict; only **promoting an unreviewed task** is blocked. `Backlog` / `Blocked` / `Cancelled` writes are below the gate and unaffected.
  - **Payload-first (Cowork-robust).** The decision reads the verdict from the tool payload, not the transcript — it survives auto-compaction and works where `transcript_path` is unreadable (Cowork VM split). A `reviewing-quality` / `task-quality-reviewer-agent` trace in a readable transcript is accepted as a supplementary allow signal, but is never required.
  - **Anti-fabrication (bar-raising, not crypto).** The gate enforces verdict *format* only. Cryptographic hash re-verification is intentionally **non-blocking**: `reviewing-quality` computes its hash in prose (no deterministic serializer exists yet), so a payload-side `sha256` re-check would false-deny legitimate fresh verdicts. Hardening the hash into a blocking check is deferred to a follow-up once the serialization is pinned.
  - **Off-switch.** `WAGGLE_QUALITY_GATE=off` disables the verdict gate independently while leaving the writer guard active; `WAGGLE_TASK_WRITE_GUARD=off` still disables everything. Both fail open on internal error.
  - **Gate interaction (intentional).** For a Ready+ write, a valid-format verdict (or a `reviewing-quality` transcript trace) **allows the call and exits before #65's skill-auth check** — so for Ready+ promotions the quality gate *supersedes* the skill-auth gate rather than stacking with it. This is deliberate: only `reviewing-quality` (always invoked under an authorized writer skill) produces a verdict, so a valid verdict is itself evidence of an authorized path, and the payload-first decision is what makes the gate work on Cowork where the transcript is unreadable. The trade-off is that a hand-fabricated verdict string clears both gates for a Ready+ write — see the format-only anti-fabrication note above; hardening is deferred to the hash follow-up. The #65 skill-auth gate continues to apply unchanged to all non-Ready+ Task writes (Backlog/Blocked/Cancelled creates, relation updates, field edits).
  - New fixtures `18`–`29` in `providers/notion/tests/hook/` cover Ready+ deny/allow, carry-forward, supplementary trace, both off-switches, and multi-page batch creates with mixed statuses (`28`/`29`). (Fixture `13` updated: delegation resets Status to `Backlog`, never promotes to Ready, so it no longer collides with the gate.)

- **`waggle` 2.8.4 → 2.8.5** (PATCH — skills emit the verdict the gate requires). The hook requires the verdict in the *same* payload as the Status change; these skills now produce that atomic write instead of writing the verdict separately (or not at all):
  - `reviewing-quality`: its return contract adds `verdict_string` — the canonical cache string callers echo into a Ready+ promotion payload (avoids each caller re-implementing the cache format).
  - `planning-tasks`: PASS→Ready now persists the live verdict **in the Status=Ready write** (previously PASS computed a verdict but never wrote it to the page). Single and batch flows.
  - `managing-tasks`: Backlog→Ready and all Ready+ transitions (incl. "mark done" and auto-cascade) carry the verdict in the Status payload; the `UNREVIEWED` "Save anyway with no verdict" path is removed — a cache miss runs a live review first.
  - `executing-tasks`: Ready→In Progress dispatch carries the existing verdict forward in the In Progress write.
  - `ingesting-messages`: the Category A hearing-blocker (created at `Ready`) now obtains a verdict via `reviewing-quality` and includes it in the atomic create; edited Category B drafts are created at `Backlog` (verdict deferred) rather than at `Ready` with an empty verdict.
  - **Limits.** Notion-UI direct edits bypass MCP and remain uncatchable by the hook (catch-net: `running-daily-tasks` Step 2.6 / `monitoring-tasks --deep`). Format validation raises the bar but is not cryptographic proof of a real review.

## PreToolUse guard against direct Notion writes on Tasks — 2026-05-29

The architectural enforcement promised by the 2026-05-24 entry ("the PreToolUse hook itself, shipping in v2.9.0") now ships — in the **`waggle-notion` provider plugin**, **not** in waggle core. This supersedes the abandoned core-hook approach (PR #64).

- **`waggle-notion` 3.0.1 → 3.1.0** (MINOR — new hook). Adds `providers/notion/hooks/hooks.json` + `providers/notion/hooks/check-task-write.sh`, a `PreToolUse` hook that hard-denies (`permissionDecision: "deny"`) direct Notion MCP writes to Waggle Task pages unless an authorized Waggle writer skill is active in the recent transcript.
  - **Why a provider hook in an external script.** The matched tools are Notion-specific, so the hook lives in the Notion provider, keeping core clean. The guard logic (schema fingerprint + transcript authorization) is an external script `check-task-write.sh`, invoked from `hooks.json` via a thin shell-form wrapper: `P="${CLAUDE_PLUGIN_ROOT:-}/hooks/check-task-write.sh"; [ -f "$P" ] && exec bash "$P"; echo '{}'`. The plugin's target audience is **macOS**, where plugin hooks run on the native shell and `${CLAUDE_PLUGIN_ROOT}` resolves to a real path, so an external script is clean and maintainable (vs. a ~50-line inline `bash -c` blob). On **Cowork-Windows**, `${CLAUDE_PLUGIN_ROOT}` is empty in *every* hook form (exec-form pre-substitution and env export both dead — verified on-device 2026-05-30), so the script is unreachable and in-script platform detection can never run; the wrapper instead detects the unresolved-root *symptom* and **fails open cleanly** (`echo '{}'` → allow, exit 0) rather than crashing with a noisy `exit 127`. The earlier prototype (PR #64) used `bash "${CLAUDE_PLUGIN_ROOT}/..."` directly and broke silently there; the wrapper makes that fail-open explicit while keeping the macOS/Linux/WSL path fully functional. Shell form requires the placeholder to be double-quoted yourself (here it sits inside the quoted `P="…"` assignment).
  - **What it matches.** `mcp__…__notion-create-pages`, `…__notion-update-page`, and `…__notion-update-relation` (prefix-agnostic, so both the hosted Notion MCP and the `notion-extension` server are covered). `notion-query` and other reads are not matched.
  - **How it decides.** For create/update it fingerprints the property-name set: any one *distinctive* Waggle field (`Executor`, `Acknowledged At`, `Quality Verdict`, `Execution Plan`, `Acceptance Criteria`, `Blocked By`), or two *common* fields (`Status`, `Priority`, `Assignee`, `Due Date`, `Tags`, `Title`, `Description`), or a `Status` set to a Waggle status value, marks the call as a Tasks write. Expanded property keys are normalized first — `date:` / `place:` prefixes and the `userDefined:` prefix that Notion uses for url/id properties (e.g. `date:Due Date:start` → `Due Date`, `userDefined:URL` → `URL`). `update-page` is only inspected for `command: "update_properties"`. Any `notion-update-relation` (which only exists on the waggle-exclusive `notion-extension` server) is treated as a Tasks write unconditionally.
  - **Authorization.** The call passes if the recent transcript shows an active Waggle *writer* skill: `managing-tasks`, `ingesting-messages`, `delegating-tasks`, `executing-tasks`, `planning-tasks`, `running-daily-tasks`. Read-only `viewing-tasks` / `monitoring-tasks` are intentionally **not** authorizers (the shared `assigning-to-others` skill is omitted too — it is always invoked under one of the writer skills above, so it never needs its own entry).
  - **Fail-open & opt-out.** Any internal error returns allow (`{}`) so hook bugs never brick a session. Set `WAGGLE_TASK_WRITE_GUARD=off` to disable entirely.
  - **Migration note (BREAKING-LITE).** Workflows that previously wrote directly to the Tasks DB outside an entry skill now receive a deny with a redirect to `/waggle:managing-tasks`. This is the intended behavior; opt out via the env var if needed.
  - Unit tests: `providers/notion/tests/hook/` (`run.sh` runs all fixtures through `driver.sh`, which invokes `check-task-write.sh` directly, plus the matcher regex and two wrapper assertions — unresolved-root clean allow, and resolved-root reaches-the-script).

- **`waggle` 2.8.3 → 2.8.4** (PATCH — description triggers). Sharpens skill-discovery coverage for prompts that were observed bypassing entry skills:
  - `managing-tasks`: adds dependency/relation triggers (block, unblock, blocked by, parent task, subtask, link tasks, relation, …) and scoped-query phrasing ("tasks for <store/project>").
  - `ingesting-messages`: adds Slack-scoped lookup triggers ("find my tasks in slack", "check slack for my tasks", "my mentions in slack", "pull tasks from slack").
  - `executing-tasks`: notes that explicit "execute the X task" / "run task ID …" requests enter through this skill so the Ready-state transition runs the quality gate.
  - `viewing-tasks`: clarifies it is read-only and that writes/mutation-leading scoped filters route through `managing-tasks`.

## `managing-tasks` description hardened against MCP-direct bypass — 2026-05-24

The `managing-tasks` skill's description had a soft anti-shortcut signal ("If the user mentions tasks in any way, use this skill") that didn't name the specific bypass path Claude was tempted to take — direct `notion-create-pages` / `notion-update-page` / `notion-update-relation` calls on the Tasks DB. The description now explicitly names these tools as forbidden and announces the upcoming PreToolUse hook (shipping in v2.9.0) that will enforce this.

- **`waggle` 2.8.2 → 2.8.3** (PATCH — description tweak). Two changes to `skills/managing-tasks/SKILL.md` frontmatter:
  1. Added an anti-shortcut directive that names the three Notion MCP tools that bypass quality gates (AC/EP rubric, executor invariants, `Acknowledged At` auto-set, subtask cascading) and previews the upcoming hook.
  2. Disambiguated "assign" from `delegating-tasks`. `managing-tasks` now triggers on "assign to self" only; "assign to another person / hand off" stays exclusive to `delegating-tasks`.
- Body and reference files unchanged. Skill behavior is unchanged at runtime — only the description language is sharpened.
- This is the first of two planned changes. The follow-up (v2.9.0) will add the PreToolUse hook itself, providing language-agnostic architectural enforcement on top of this soft signal.

## notion-extension `notion-update-relation` response slimmed — 2026-05-22

- **`notion-extension` 0.5.0 → 1.0.0** (MAJOR — output contract change). The `notion-update-relation` MCP tool previously returned the full Notion Page object from `notion.pages.update()` (typically 3–10 KB per call: 15 Core + 9 Extended properties with their full rich_text / relation arrays). It now returns a minimal confirmation echo:

  ```json
  { "ok": true, "page_id": "<uuid>", "property_name": "Blocked By", "mode": "append", "relation_ids": ["<id1>", "<id2>"] }
  ```

  `relation_ids` reports the post-update final state — for `append` mode this is the merged + deduplicated list (the value `handleUpdateRelation` already computes internally as `finalIds`). A repo-wide search confirmed no skill, script, or test reads any field of the previously returned Page object, so the cut is non-breaking in practice. The motivation is per-call token consumption: `notion-update-relation` is invoked on every Blocked By / Parent Task update across `managing-tasks` / `delegating-tasks` / `ingesting-messages` flows, so the ~95% payload reduction adds up quickly over a session. Callers that need other page fields after the update should re-fetch via `notion-fetch` or `notion-query`.

- **`waggle-notion` 3.0.0 → 3.0.1** (PATCH — companion bump). The bundled extension's output shape narrows, but the provider plugin's external skill behavior is unchanged — no consumer in `skills/` depends on the dropped Page-object fields. `providers/notion/extension/README.md` and `providers/notion/skills/notion-provider/SKILL.md` ("Path 2: Desktop Extension") are updated to document the new shape.

- **Bug fix (alongside the response cut)**: `mode: "append"` with `relation_ids: []` previously cleared the existing relation as a side effect of the merge being skipped (`finalIds` defaulted to the empty input). Treating "append nothing" as a destructive write was surprising — the prior shape hid this because the full Page object was returned regardless. The 1.0.0 release adds a guard that short-circuits this case as a no-op and returns the existing relation IDs. To clear a relation, callers must use `mode: "replace"` with `relation_ids: []`.

- **Bug fix**: the MCP `Server()` constructor in `server/index.js` had its `version` field still hardcoded to `"0.5.0"`; bumped to `"1.0.0"` to match `manifest.json` / `package.json` (otherwise MCP capability negotiation would surface a version mismatch).

- **Migration**: any external automation that reads `properties.*`, `last_edited_time`, `archived`, etc. off the response must switch to `notion-fetch` / `notion-query` to retrieve those fields. None of the internal Waggle skills are affected. The CLI shell-script path (`update-relations.sh`) is untouched.

## Provider plugin version catch-up — 2026-05-19

The `waggle` plugin (root) was bumped through 2.8.0 → 2.8.1 → 2.8.2, but the three provider plugins in `providers/*/.claude-plugin/plugin.json` were not bumped alongside, even though their content changed materially:

- **`waggle-notion` 2.1.0 → 3.0.0** (MAJOR). v2.8.0 added the `Quality Verdict` core field to auto-repair. v2.8.1 changed the `Issuer` column type from `PERSON` to `CREATED_BY`, which is a breaking change for existing databases — `docs/quality-calibration.md` and the Migration Guide in `providers/notion/skills/notion-provider/SKILL.md` describe the manual migration. The major bump records this break.
- **`waggle-sqlite` 2.0.0 → 2.1.0** (MINOR). v2.8.1 added an `Issuer` column substitution to the Create Task INSERT template and a precondition halt when `current_user.id` resolves to a fallback sentinel. The underlying schema is unchanged, so existing databases need no migration; the bump reflects the behavioral addition.
- **`waggle-turso` 2.0.0 → 2.1.0** (MINOR). Same set of changes as `waggle-sqlite`.

This is a bookkeeping entry — no source-code change beyond the three manifest files. The underlying behavior was already shipped in waggle 2.8.0 / 2.8.1; this catch-up just realigns the provider version numbers to match the changes they actually carry.

## [2.8.2] - 2026-05-19

### Changed

- **`agents/task-quality-reviewer-agent.md`** tuned based on v2.8.0 calibration findings. The v2.8.0 calibration over 30 tasks yielded 92.9% agreement (rated), but the two disagreements pointed at distinct failure modes, and qualitative memos consistently flagged a third pattern (executor-homework overreach). v2.8.2 directly addresses two of three:

  - **Mandatory Step 3 "Goal clarity definition test"** (replaces the prose criterion): the Reviewer now must enumerate every proper noun / brand / store / project name / internal jargon term in the goal sentence and explicitly answer "What is &lt;term&gt;?" from the spec alone for each. If any term fails the test, Goal clarity is ✗ — no rationalizing from context. There is no △ on this axis; the test is binary. Examples show the difference between "Acme Boots LP" (✓ if a product link is inline) and "republish the topics with FooKit" (✗ — `topics`, `FooKit` undefined).
  - **New Step 4 "Request-time vs execute-time boundary"** (applied before the axis evaluation in Step 5) explicitly partitions responsibilities. Information the executor can resolve themselves (branch names, file paths via grep, equivalent tool choices) is execute-time and MUST NOT down-score Verifiability or Reproducibility. Information the executor cannot resolve without the requester (goal, deliverable definition, links to undocumented decisions) is request-time and is the only valid target for gaps and fixes.
  - **Rules** section gains "Don't ask the requester for the executor's homework" and "Undefined domain nouns are Goal-clarity failures, not Hidden-context warnings."
  - **Output format**: every gap and every fix MUST be a request-time item. Execute-time details (branch names, exact code edits) are no longer permitted in gaps or fixes. The Goal-clarity entry in the per-axis findings template is now `◯/✗` (binary) instead of `◯/△/✗`.

- **Sanity-check rerun on the two v2.8.0 disagreement cases**:
  - Case A (undefined domain nouns: a task containing terms like `FooKit`, `サンプルコレクション`, `topics` without definitions). Previously `NEEDS_REFINEMENT`; now `REJECT` ✓ — Goal-clarity definition test correctly flags every undefined noun.
  - Case B (AC mixes Pre-requirements with completion criteria; implementation and design conflated in a single task). Previously `NEEDS_REFINEMENT`; still `NEEDS_REFINEMENT`. This is a task-granularity / AC-composition failure that the v2.8.2 axes do not target directly — see `docs/calibration-results.md` for the analysis and the v2.8.3 follow-up plan.

  Net: 1 of 2 known disagreements resolved with no regressions on the v2.8.0 PASS / NEEDS_REFINEMENT distribution.

- **`docs/calibration-results.md`** appended with a v2.8.2 prompt-tuning section recording the two sanity-check verdicts, the resolution status, and the v2.8.3 follow-up (task-granularity axis).

### Follow-ups (v2.8.3+)

1. Introduce a "task-granularity" axis (or strengthen Boundary clarity) so that ACs which conflate Pre-requirements, design outputs, and implementation completion criteria are flagged as boundary failures. This is the remaining v2.8.0 disagreement pattern.
2. Full re-run of the 30-task calibration against the v2.8.3 Reviewer prompt to confirm both disagreements are resolved without regressions.

## [2.8.1] - 2026-05-19

### Changed (breaking)

- **`Issuer` is now provider-auto-populated.** The core field switches from a skill-set `person[]` to a provider-managed value populated automatically at task-creation time. Skills MUST NOT include `Issuer` in their create payloads. Motivation: telemetry on a 100-task sample showed ~27% of tasks ended up with empty `Issuer` because the old design required every skill / intake / automation path to remember to set it explicitly, and several paths reliably forgot (scheduled tasks where `current_user` failed to resolve, third-party automations writing directly to the data store, intake-template payload omissions, manual Notion-UI creates). Centralizing the responsibility at the provider boundary eliminates every one of those paths in one move. See `skills/waggle-protocol/SKILL.md` § Issuer Auto-Populate Contract.
- **Notion provider: `Issuer` column type `PERSON` → `CREATED_BY`.** `notion-provider/SKILL.md` auto-repair DDL now creates a `CREATED_BY`-typed Issuer on fresh databases. Existing v2.7.x databases keep their old `PERSON` column; auto-repair will NOT replace it because the change is destructive. Operators upgrading must run the migration manually — see `providers/notion/skills/notion-provider/SKILL.md` § Migration Guide: v2.7.x → v2.8.1. The migration's trade-offs are explicit in that guide: existing Issuer values are lost (Notion back-fills the new column from each page's `created_by` metadata, surfacing the actual creator rather than any deliberate "issuer override"); the people-array shape becomes single-user; the proxy / "on behalf of" workflow no longer survives. The recommended replacement for that workflow is setting `Assignee` (rather than overloading `Issuer`).
- **SQLite/Turso providers: `Issuer` populated by the Create Task INSERT template.** The `issuer TEXT DEFAULT ''` column in `init-db.sh` is unchanged, but the provider SKILL.md Create Task examples now substitute `${current_user.id}` into the INSERT directly. Callers do not pass Issuer. A precondition check halts the INSERT if `current_user.id` resolves to a fallback sentinel (`"local"` or `"unknown"`) — this enforces the "no anonymous tasks" rule and prevents the empty/sentinel-valued Issuer failure mode at the source. SQLite/Turso filter recipes for "owned by user via Issuer fallback" now use `t.issuer = '<user_id>'` exact match instead of array-contains, since the column is now a single-value TEXT.
- **Filter syntax for Notion Issuer queries**: shifts from `"Issuer","people":{...}` to `"Issuer","created_by":{...}` to match the new column type. Operator names (`contains`, `is_empty`) are unchanged. `running-daily-tasks` does not embed this syntax — it asks the active provider for the filter — so the change is confined to the Notion provider SKILL.md filter recipes.

### Changed (non-breaking)

- `skills/managing-tasks/references/task-creation-flow.md` — the "Issuer (auto-populated, write-once)" guidance is rewritten to instruct skills to NOT set Issuer in create payloads.
- `skills/ingesting-messages/references/task-creation-templates.md` — the Common Fields table loses its `| Issuer | [current_user] |` row, replaced by a note explaining that the provider auto-populates.
- `skills/assigning-to-others/SKILL.md` + `skills/delegating-tasks/SKILL.md` — the "Issuer is preserved" rule is now reframed: enforcement moves from the skill to the provider boundary (Notion's `created_by` is read-only; SQLite/Turso Update Task templates do not include `issuer`). Skill-side behavior is now simply "don't pass Issuer in update payloads," which falls out naturally from following the provider templates.
- `skills/validating-fields/SKILL.md` Construction Guide — Notion read path changes from `.properties.Issuer.people | length > 0` to `(.properties.Issuer.created_by.id // null) != null`. SQLite/Turso read path tightened from a length-based check to an explicit null/empty check. Canonical JSON contract is unchanged (`issuer` is still a boolean).
- `skills/monitoring-tasks/scripts/analyze-tasks.sh` — `has_issuer` and `issuer_ids` extractions updated to the new Notion shape. Downstream set-difference logic for "assigned by someone else" detection is unchanged because it works regardless of whether `issuer_ids` has 0 or 1 element.

### Migration

Operators with an existing v2.7.x Notion database MUST run the manual migration in `providers/notion/skills/notion-provider/SKILL.md` § Migration Guide before upgrading skills. Fresh databases get the correct column type automatically via auto-repair. SQLite/Turso databases do not need migration — the schema is unchanged, only the INSERT template guidance changed.

## [2.8.0] - 2026-05-19

### Added

- **3-layer Task Quality Gate system** (Layer 0 worthiness advisory, Layer 1 deterministic Rubric, Layer 2 LLM Intent Reproducibility Check). The protocol spec (`skills/waggle-protocol/SKILL.md`) gains a Quality Spec section documenting all three layers, the 2 reserved placeholder prefixes (`[DRAFT-AC]` / `[DRAFT-EP]` and `[NEEDS-REFINE]`), and the `Quality Verdict` cache format v1. Goal: ensure every task that reaches Ready is reproducible by a stranger handed only the spec — i.e., agent-autonomous quality.
- **`agents/task-quality-reviewer-agent.md`** (new). Independent reviewer subagent that scores a task spec along 5 axes (Goal clarity, Boundary clarity, Verifiability, Reproducibility, Hidden context) from a new-colleague perspective. Returns PASS / NEEDS_REFINEMENT / REJECT plus per-axis findings and concrete suggested fixes. Pinned to `claude-sonnet-4-6` for cost predictability; `maxTurns: 4` with a 3-file / 10K-token read budget.
- **`skills/reviewing-quality/`** (new, `user-invocable: false`). Single integration point for the Quality Verdict pipeline. Owns: Reviewer agent spawn, content-hash verdict cache (sha256 of Title|Description|AC|EP), 7-day same-axis-failure suppression, batch fan-out, Rubric pre-filter, worthiness-tag skip. Modes: `live`, `cache-only`, `live cache-aware`.
- **`Quality Verdict` core field** (16th Core field) auto-repaired into the Notion DB on the first session after upgrade. Stores `<verdict> hash=<8hex> @<iso8601> v1 [suppressed-until=<iso8601>]`.
- **Layer 0 worthiness classifier** in `skills/ingesting-messages/` Phase A. Extends the existing Category A/B/C classifier output schema to also emit `worthiness ∈ {task, calendar-like, info-only}` in a single LLM call (no new pass). Worthiness ≠ task items skip Phase A.5 Reviewer entirely (cost saved) and surface in Phase B's confirmation table with a `[Skip] / [Create as task] / [Convert to note] / [Discard]` user prompt — never silently discarded.
- **`running-daily-tasks` Step 2.6 — Ready Quality Health Check**. Inserted between Blocked Task Review and Dispatch. Catches tasks that reached Ready or beyond without going through the v2.8.0 gates (typically Notion UI direct edits, legacy tasks). Batch-invokes `reviewing-quality` in live cache-aware mode; most tasks return from cache.
- **`monitoring-tasks --deep`** flag (opt-in, default OFF). Adds Reviewer-based debt analysis on top of the default Rubric-only debt categories.
- **8 new Quality Debt categories** in `monitoring-tasks`: `EMPTY_AC_READY_PLUS`, `EMPTY_EP_READY_PLUS`, `SHALLOW_AC`, `SHALLOW_EP_STEPS`, `MISSING_CONCRETE_ARTIFACT_EP`, `STUB_INGEST_AGED`, `LIKELY_NON_TASK` (calendar-like leakage detection via title regex), and a top-level `Ready Health Score` percentage.
- **`docs/quality-calibration.md`** documenting the ship-blocker calibration procedure (30 hand-labeled tasks, ≥80% agreement required, with fallback configurations if the gate fails).
- **`docs/quality-gates.html`** visualizing the 3-layer gate system across all task creation paths (gate-by-path table, typical-flow SVG, layered skills/agents dependency graph).
- **Self-reflection 1-line note** added to `agents/code-planning-agent.md` and `agents/knowledge-planning-agent.md` before Round 1 of the brainstorming protocol. Catches obvious gaps before the user sees them.

### Changed

- **`agents/code-planning-agent.md` / `agents/knowledge-planning-agent.md`** now use `[NEEDS-REFINE]` instead of the legacy `[LOW CONFIDENCE]` prefix when the user disengages mid-brainstorm. Aligns with the protocol's 2 reserved prefixes.
- **`skills/planning-tasks/`** Quality Gate (Step 5 / Phase 5) now invokes `reviewing-quality` after the user accepts the AC/EP. Branches on `PASS` (proceed) / `NEEDS_REFINEMENT` (apply suggested fixes or save anyway) / `REJECT` (save with `[NEEDS-REFINE]` and keep Backlog).
- **`skills/managing-tasks/`** task creation flow gains a "defer" shortcut: empty AC/EP fields are filled with `[DRAFT-AC]` / `[DRAFT-EP]` placeholders instead of being saved empty. Subtask decomposition no longer inherits parent AC/EP (which historically created misleading copy-paste specs); children are initialized with placeholders. Pre-Ready transitions invoke `reviewing-quality` in cache-only mode (hot path).
- **`skills/ingesting-messages/`** Phase A.5 now also invokes `reviewing-quality` (live) after the Rubric pass, for `worthiness=task` Category B messages. User edits in Phase B remain authoritative — they are NOT re-run through the Reviewer; only the Rubric applies on the next Ready transition.
- **`skills/executing-tasks/`** Dispatch Readiness gains a Quality Verdict cache-only check after the existing Rubric gate. Per the protocol, live Reviewer invocation is forbidden at dispatch (hot path); cache miss surfaces `[Refine via /planning-tasks] [Dispatch anyway]` to the user.
- **`skills/delegating-tasks/`** + **`skills/assigning-to-others/`** invoke `reviewing-quality` in live cache-aware mode (default-on). Delegation is the bypass-catch chokepoint where a 10–20s live Reviewer wait is the right trade-off because delegation is rare and high-impact.
- **`skills/validating-fields/`** documents the canonical Rubric (4 AC rules + 4 EP rules) in `references/quality-rubric.md`. The skill remains LLM-free; Rubric evaluation is regex/length heuristics only. Adds a `find_quality_debt` shared API contract consumed by `monitoring-tasks` and `running-daily-tasks`.
- **`providers/notion/skills/notion-provider/SKILL.md`** schema validation list bumped to 16 Core fields (adds `Quality Verdict`). Auto-repair runs once at session bootstrap; per-call repair is not introduced.

### Telemetry

- Waggle does not implement its own telemetry. Cost and latency observation for the new Reviewer invocations rely on the platform's (Claude Code / Cowork) OpenTelemetry integration. No plugin-side log files, span emission, or metric counters were added.

## [2.7.3] - 2026-05-16

### Fixed

- **Cowork Live Artifact dashboard is now visible again** (`skills/viewing-tasks/server/static/shared.js`, `skills/viewing-tasks/scripts/generate-cowork-artifact.sh`). Two viewing-tasks bugs were silently breaking the bundled Live Artifact, both masked by the larger 400 error (see Changed below). First, the Cowork fetch adapter calls `window.Waggle.updateData({ tasks, updatedAt, currentTeam })` after every successful Notion query, but `updateData` was defined locally inside `shared.js`'s IIFE and never exported on the `window.Waggle` surface — so the guard `typeof window.Waggle.updateData === 'function'` was always false and data silently never reached the renderers. Added `updateData: updateData` to the export object. Second, `generate-cowork-artifact.sh`'s `strip_init_keyboard` awk function terminated on the first `})` + `;` line it saw, but that pattern also occurs inside nested function expressions (`getTaskElement: function (taskId) { ... }`), so the stripper cut mid-block in every per-view template (`kanban.html` / `list.html` / `calendar.html` / `gantt.html`). The bundle ended up with orphaned `getTaskElement: function (...)` property fragments that raised SyntaxError, killing each view's IIFE before its `render` could register on `W._renderers` — leaving the dashboard with zero renderers attached even when data did arrive. `strip_init_keyboard` is now a brace-depth tracker that ends stripping only when depth returns to 0 on a line containing the closing `);`. Added a self-test that fails the build if any `^[[:space:]]+getTaskElement:[[:space:]]+function` line survives in the bundled output.

### Changed

- **`Notion Extension for Waggle` v0.4.0 → v0.5.0** (`providers/notion/extension`). Removed the `display_name` field from `manifest.json`. The MCP tool prefix is generated from `display_name` when present and falls back to `name` otherwise — under v0.4.x the prefix was `mcp__Notion_Extension_for_Waggle__...`, which Cowork's Live Artifact bridge rejected with HTTP 400. Follow-up isolation testing pinned the trigger to **underscores in the prefix** specifically (a single-extension control with `display_name: "EchoUpper"` → `mcp__EchoUpper__...` succeeds; a single-extension control with `display_name: "echo lower only"` → `mcp__echo_lower_only__...` fails). The underscores in `Notion_Extension_for_Waggle` came from whitespace-to-underscore normalization of the `display_name` string. Dropping `display_name` causes Cowork to derive the prefix from `name`, yielding the hyphenated `mcp__notion-extension__...` prefix that the bridge accepts. Verified end-to-end against the production-equivalent debug extension `experiments/mcpb-debug/06-notion-extension-clone/` (removed in #54; restorable from PR #53 history). Existing v0.4.x installs keep working from chat without re-installation; only Cowork Live Artifact usage requires upgrading to v0.5.0.
- **MCP tool name is no longer hardcoded** in `skills/viewing-tasks/SKILL.md`, `skills/managing-views/SKILL.md`, `skills/viewing-tasks/scripts/generate-cowork-artifact.sh`, or `skills/managing-views/scripts/generate-cowork-custom-artifact.sh`. Both generator scripts now require the full MCP tool name as a positional argument (5th for `generate-cowork-artifact.sh`, 6th for `generate-cowork-custom-artifact.sh`); the bundled adapter reads it from `window.__COWORK_QUERY_CONFIG__.mcpToolName` rather than calling a hardcoded string. Both SKILL.md files instruct the agent to resolve the notion-query tool name from its own available MCP tools at generation time. This makes the skills resilient to extension-manifest changes (display_name additions/removals, version bumps) and lets v0.4.x users keep working through the SKILL.md flow without touching their installation. The change is internal to the SKILL.md → generator → adapter pipeline; user-facing behavior is identical when the resolved name is valid.
- **Cold-start 400 banner copy** (`skills/viewing-tasks/SKILL.md`). The Troubleshooting entry that previously said "Windows only (Mac unaffected)" was updated — the cold-start race reproduces on macOS as well. The mitigation (invoke any Notion MCP tool from chat once before opening the artifact) is unchanged.

## [2.7.2] - 2026-05-15

### Fixed

- **Cowork Live Artifacts no longer fetch the entire workspace** (`skills/viewing-tasks/scripts/generate-cowork-artifact.sh`, `skills/managing-views/scripts/generate-cowork-custom-artifact.sh`). The bundled fetch adapter previously called `mcp__Notion_Extension_for_Waggle__notion-query` with only `{ database_id, page_size, start_cursor }` — no Notion `filter` — so the artifact pulled every task in the database (capped at 1000) and left all narrowing to the client-side `filter-bar.js`. On a multi-person workspace that meant opening the dashboard surfaced everyone's backlog and finished work, swamping the user's actual open items. The adapter now applies a server-side filter: `Assignee contains <assigneeUserId>` (when configured, baked at generation time) AND `Status != Done` AND `Status != Cancelled`. The `__COWORK_QUERY_CONFIG__` block gains an `assigneeUserId` field; both generators accept a new optional positional arg for it (`viewing-tasks` 4th, `managing-views` 5th). Both SKILL.md flows now default to `current_user.id` and document an explicit "show another person's view" override via the `looking-up-members` skill. Empty assignee degrades to status-only filtering with an informational banner rather than silently going blank.

## [2.7.1] - 2026-05-15

### Fixed

- **Intake Log load no longer stalls `running-daily-tasks` Step 1 for ~12 minutes** (`skills/ingesting-messages`, `providers/notion/extension`). Step 0 previously did `notion-query` on the Intake Log with no `page_size` or date filter, asking the server to aggregate every record server-side. Once the log grew past ~200 records (~250KB of full-page JSON) the MCP host's token cap kicked in and spilled the response to a host-side file (`/var/folders/.../tool-results/*.txt` on macOS). On Cowork — where the agent runs inside a Linux VM that cannot reach host paths — recovery via Read / Grep / a subagent went nowhere; one reported session burned 74 tool calls over 719 seconds before giving up and proceeding without dedup. Step 0 now performs a date-windowed paginated load: `filter: Processed At >= now - 30d`, `page_size: 50`, iterating `start_cursor` / `has_more` until exhausted. The dedup set stays correct because messaging-MCP searches never surface anything older than the retention window anyway.
- **Intake Log FIFO replaced with TTL** (`skills/ingesting-messages` Step 4). The old "if > 1000 entries, delete the oldest" rule required knowing the total record count, which is incompatible with paginated date-windowed loads. Step 4 now archives records whose `Processed At` is older than `intake_log_retention_days` — the same window Step 0 uses for the load — so retention and dedup never drift apart within a run. The 1000-entry cap was also calibrated wrong for the actual payload size: at ~1,255 chars per Notion page object, 1000 entries was already ~1.25 MB, far past the MCP cap.
- **Retention window scales with `lookback_period`** (`skills/ingesting-messages` Steps 0 and 4). The dedup window must always cover what the messaging MCP can re-surface in the current run, so `intake_log_retention_days` is now derived as `max(30, ceil(lookback_period_in_days) + 7)` rather than a flat 30. The `+ 7` buffer absorbs Step 4's exclusive `before:` cutoff and the off-by-one day adjustments in the Slack date filter. A documented cross-run edge case remains: if a single run uses a `lookback_period` materially longer than recent prior runs, prior runs' TTL cleanups may already have archived rows in the extended window and those messages can re-classify as new — surface this as a known trade-off rather than silently producing duplicates.
- **Pagination-version detection** (`providers/notion/skills/notion-provider`, `skills/health-checking`). The tool name `mcp__notion-extension__notion-query` did not change between v0.3.x and v0.4.0, so its presence does not imply pagination support; v0.3.x silently ignores `page_size` and returns the aggregated full result set, which would defeat the new intake load path. The provider skill now documents a runtime probe (check for `has_more` in the response after passing `page_size`) and halts the calling step rather than continuing with a possibly-truncated aggregate. The health-checking skill's Check 4 was updated to a v0.4.0 floor and now actively probes pagination support against a small DB rather than only checking tool name availability.
- **`notion-query` MCP gains real pagination support** (`providers/notion/extension`, v0.4.0). The server's `handleQuery` previously hard-coded an internal `while (has_more)` loop and always returned the aggregated full result set, ignoring `page_size` / `start_cursor` even when callers passed them (the Cowork view-artifact generators in `viewing-tasks` / `managing-views` were already written to drive pagination, so their `if (!data.has_more) break;` branch was always taken after the first iteration — they silently fetched everything in one shot and were prone to the same overflow). The server now branches: when `page_size` is supplied, it returns one Notion API page along with `has_more` and `next_cursor` and lets the caller iterate; when omitted, legacy aggregate behavior is preserved so existing callers are unaffected. Also accepts the Notion API's `filter_properties` parameter to project a subset of columns (note: only the `properties` object shrinks; Notion still returns per-page metadata).

### Changed

- **`Notion Extension for Waggle` v0.3.0 → v0.4.0** (`providers/notion/extension`). New optional input fields on `notion-query`: `page_size`, `start_cursor`, `filter_properties`. No breaking change — calls that omit these run on the legacy aggregate path.
- **Provider docs** (`providers/notion/skills/notion-provider/SKILL.md`). The Path 2 description now lists the new pagination parameters and recommends paginating any query against databases that may grow past ~200 rows.

## [2.7.0] - 2026-05-14

### Added

- **Cowork Live Artifact mode for the Tasks Dashboard** (`skills/viewing-tasks`): In Cowork `/viewing-tasks` no longer attempts to boot a localhost view server (Cowork browsers cannot reach `localhost:3456`). Instead it registers a single self-contained Live Artifact via `mcp__cowork__create_artifact({ id: "waggle-tasks", ... })` that bundles all four view renderers (Kanban / List / Calendar / Gantt) with a tab strip at the top, persists the active tab in `localStorage` (`waggle-tasks-active-tab-v1`), and fetches Notion data via `window.cowork.callMcpTool("mcp__Notion_Extension_for_Waggle__notion-query", ...)` directly. Subsequent `/viewing-tasks` invocations check `mcp__cowork__list_artifacts()` and instruct the user to open the existing panel rather than re-registering. The user-visible interface (4 views in one dashboard) is identical to the localhost selector flow — only the transport differs.
- **Cowork Live Artifact mode for custom views** (`skills/managing-views`): `/managing-views` Create / List / Regenerate operations now branch on `execution_environment`. In Cowork each custom view becomes its own artifact (`id = "waggle-view-<slug>"`) registered via `mcp__cowork__create_artifact`. List operations filter `mcp__cowork__list_artifacts()` results by `id == "waggle-tasks" || id.startsWith("waggle-view-")` because Cowork's `list_artifacts` does not return the `description` or `mcp_tools` fields passed on create — all retrievable metadata must be encoded in the `id`. The local file at `~/.waggle/views/<slug>.html` remains the canonical source of truth in every environment.
- **Cowork Reference Template marker** (`skills/managing-views/SKILL.md`): the reference custom-view template gains a `<!-- COWORK_BOOT -->` HTML comment marker inside `<head>`. The Cowork generator (`scripts/generate-cowork-custom-artifact.sh`) replaces it with `window.__COWORK_QUERY_CONFIG__` + `window.__coworkFetch` adapter at registration time. In cli / claude-desktop the marker is a harmless comment, so the same source file works in both modes.
- **`scripts/generate-cowork-artifact.sh`** (`skills/viewing-tasks/scripts/`): bundler that fuses kanban / list / calendar / gantt HTMLs into a single Cowork-ready artifact. Wraps each view's inline `<script>` in an IIFE with a defensive preamble (`var W = window.Waggle = window.Waggle || {}; W._renderers = W._renderers || [];`) to prevent the four views' top-level `function render()` declarations from colliding in shared global scope (HTML `<script>` tags share one scope; this was a critical correctness issue confirmed in pre-flight review with the Cowork team). Rewrites each `W.onDataUpdate = render` into a multiplex push, strips per-view `W.initData()` calls, and triggers `initData()` once at the bundle tail. Includes strict self-tests: ≥4 IIFE openings, ≥4 defensive preambles, exactly 4 `function render(` declarations, ≥4 multiplex pushes, no leftover `W.onDataUpdate = render`, plus DOCTYPE + charset assertions on every input.
- **`scripts/generate-cowork-custom-artifact.sh`** (`skills/managing-views/scripts/`): single-view variant of the bundler for custom views. Validates DOCTYPE / charset / marker presence then injects the live-fetch adapter via the `<!-- COWORK_BOOT -->` marker substitution.

### Changed

- **`shared.js` data layer hooks** (`skills/viewing-tasks/server/static/shared.js`): `updateData()` now also fans out to a `W._renderers` array (after the existing single-callback `W.onDataUpdate`) so the bundled Cowork artifact can subscribe four renderers to one data update. `initData()` short-circuits to `window.__coworkFetch()` when present, otherwise runs the existing `fetchTasks() + connectSSE()` pair. `refreshTasks()` similarly delegates to `__coworkFetch` when present. All three hooks are no-ops in cli / claude-desktop where neither `W._renderers` nor `__coworkFetch` is defined.
- **`viewing-tasks/SKILL.md` structure**: top-level branch on `execution_environment` (Mode Selection) replaces the prior single-mode flow. The existing localhost flow is renamed under "Localhost Server Mode" with no behavioral change; the new "Cowork Live Artifact Mode" section sits alongside it. Frontmatter description rewritten to match both transports.
- **`managing-views/SKILL.md` operations**: each of Create / List / Delete / Regenerate now has parallel cli/desktop and cowork branches. The Reference Template's data plumbing (formerly checking `window.__STATIC_DATA__`) is rewritten to check `window.__coworkFetch` first, falling back to `fetch('/api/tasks') + SSE` for localhost. Adds a unified `setStatus()` helper and a Loading / Empty / Error state triad so custom views render consistently across modes.

### Removed

- **Static HTML Export branch** (`skills/viewing-tasks/SKILL.md`, `skills/viewing-tasks/scripts/generate-static-html.sh`, `skills/viewing-tasks/server/static/shared.js`): the `CLOUD_SHELL`-gated standalone-HTML branch and its supporting script are removed. Static export was a stopgap for remote/sandboxed environments where localhost was unreachable; the new Cowork Live Artifact mode supersedes it for the only documented use case (Cowork). The `window.__STATIC_DATA__` branch in `shared.js initData()` is also dropped — it was dead code once the generator script went. Non-Cowork remote sandboxes (raw Google Cloud Shell, GitPod, etc.) lose visualization as a consequence; can be restored as a separate fallback if a user reports the gap.

### Notes

- **Cowork artifact `id` naming scheme**: `waggle-tasks` is the primary dashboard (singleton); `waggle-view-<slug>` is a user-defined custom view. The `id` is the only stable retrievable metadata Cowork exposes via `list_artifacts`, and is immutable across `update_artifact` calls.
- **Deletion semantics in Cowork**: Cowork provides no `delete_artifact` API. `/managing-views delete <slug>` degrades to (1) removing the local source file under `~/.waggle/views/` and (2) calling `update_artifact` with a stub HTML body and `update_summary: "[DELETED] <slug>"`. The artifact panel persists in the Cowork sidebar until the user dismisses it manually. Documented as a known limitation; can be revisited if Cowork adds delete.
- **Windows cold-start (GitHub Issue #55788)**: the artifact's first `callMcpTool` invocation may fail with HTTP 400 on Windows in a cold-start state. The adapter polls `window.cowork?.callMcpTool` for up to 3 seconds and surfaces a friendly "Cowork runtime unavailable" banner on timeout. Documented workaround: have the user invoke any Notion MCP tool from the Cowork chat once before opening the artifact. Mac is unaffected.
- **Cowork adapter duplication**: `generate-cowork-artifact.sh` and `generate-cowork-custom-artifact.sh` each carry their own copy of the `extractJson` / `parseNotionPageToTask` / `paginatedQuery` / `coworkFetch` adapter. Per the project's skill-independence rule, scripts owned by one skill cannot source files from another skill's directory. The duplication is documented at the top of both scripts so future changes are applied in both places.

## [2.6.1] - 2026-05-11

### Fixed

- **Slack `after:` date filter off-by-one wiped boundary-day messages** (`skills/ingesting-messages`): the skill translated `lookback_period` (e.g., "24 hours") into `after:YYYY-MM-DD` without compensating for Slack's exclusive-date semantics. A 24-hour lookback from 2026-05-08 14:25 JST computed `after:2026-05-07`, which Slack interprets as "5/8 onwards" — silently dropping the entire 5/7 from all three intake queries. The skill now documents the exclusive behavior and instructs either using the MCP tool's Unix-timestamp `after` argument (inclusive) or subtracting an additional day from the query-string `after:` filter when only the string form is available. `before:YYYY-MM-DD` is documented as symmetrically exclusive. Empirical verification against the affected user's workspace confirmed `from:<@USER> after:2026-05-06` returns 5/7 messages while `after:2026-05-07` does not.
- **Bot-posted messages dropped by `slack_search_*` default** (`skills/ingesting-messages`): the MCP default `include_bots: false` filtered out messages from automation bots (meeting-notifier bots, action-item posters, intake bots) at the search layer, before Step 1c-1's Block Kit body refetch could trigger. Combined with the date-filter off-by-one above, the 2026-05-08 user run silently missed all three meeting-notifier bot action-item posts from `#meeting-actions` on 5/7, each of which @-mentioned the user via Block Kit. The Slack Query Example now mandates `include_bots: true` (or the MCP's equivalent parameter) on all three queries.
- **`slack_read_thread(oldest=...)` exclusive bound dropped boundary-ts replies** (`skills/ingesting-messages` Step 1b-2 Active Threads Check): passing `oldest = Last Checked` skipped a reply posted at exactly that timestamp. Step 1b-2 now subtracts 1 microsecond from `Last Checked` before passing it as `oldest` so replies at the boundary are included.

## [2.6.0] - 2026-05-08

### Added

- **Cowork DB ID caching via `<waggle-config>` Global Instructions XML tag** (`providers/notion/skills/notion-provider`, `providers/notion/skills/notion-setup`): Cowork sessions can now persist resolved Notion DB IDs across sessions by pasting a `<waggle-config>{json}</waggle-config>` block into Global Instructions, mirroring the existing `<waggle-custom-intake>` / `<waggle-custom-task-creation>` pattern. `notion-provider` Config Retrieval Step 1 (cache fast path) now reads this tag on Cowork as the equivalent of the env-var fast path on CLI / Claude Desktop. After a successful search-based resolve, Step 3 (Cache Populate) prompts the Cowork user once per session with a paste-ready block; the user can dismiss with "Later" to defer until the next session. Previously Cowork users had no cache mechanism — `setup-guide.md` Step 5c explicitly skipped env-var writes on Cowork — so every session re-ran `notion-search` and was vulnerable to the partial-match bug fixed below.
- **Full-set DB ID caching** (`providers/notion/skills/notion-provider`, `providers/notion/skills/notion-setup`, `skills/provider-contract`, `skills/health-checking`): the env-var cache and the Cowork `<waggle-config>` JSON now cover all five resolved IDs (`tasksDatabaseId`, `teamsDatabaseId`, `intakeLogDatabaseId`, `sprintsDatabaseId`, `activeThreadsDatabaseId`), not just tasks/teams. Adds env vars `WAGGLE_NOTION_INTAKE_LOG_DB_ID`, `WAGGLE_NOTION_SPRINTS_DB_ID`, `WAGGLE_NOTION_ACTIVE_THREADS_DB_ID`. Previously the fast path populated `headless_config` with only `tasksDatabaseId` / `teamsDatabaseId`, leaving downstream skills (e.g. `ingesting-messages` needing `intakeLogDatabaseId`) to silently re-fetch the Config page each session — Step 3's new auto-write would have made this gap more common after upgrade. The `~/.waggle/config.json` migration flow in `health-checking` is updated to migrate all five keys.
- **Auto-cache on resolve for CLI / Claude Desktop** (`providers/notion/skills/notion-provider` Config Retrieval Step 3): when bootstrap resolves the Config page via search (cache miss), it now silently writes/merges every resolved ID into `~/.claude/settings.json` so subsequent sessions hit the env-var fast path. Previously only the initial `notion-setup` flow wrote these vars — users who completed setup before env-var caching existed (or under a different mechanism) re-ran search every session forever.
- **Stale-cache recovery with explicit precedence** (`providers/notion/skills/notion-provider` Config Retrieval, Error Handling): if a cached `tasksDatabaseId` fails Schema Validation with a "database not found" error, the cache is discarded, search is re-run, and Step 3 re-populates the cache. The recovery path includes an explicit precedence note over the `Database access denied → Terminal` row in the Error Handling table, plus a corresponding exception in that table, so the two directives no longer conflict for cached-value origins. If Schema Validation fails a second time with the freshly-resolved ID (i.e., the Config page itself is stale), that second failure is terminal — the user is instructed to update the Config page or re-run `setting-up-tasks`.

### Fixed

- **Notion config discovery picked member-specific databases as the Config page** (`providers/notion/skills/notion-provider`, `providers/notion/skills/notion-setup/references/setup-guide.md`): `notion-search "Waggle Config"` returns partial-match / semantic results, so member-scoped databases like `Waggle:Alice`, `Waggle:Bob`, and parent pages like `メンバー別：Waggle` ranked alongside the actual Config page. The previous logic relied on a parent-relationship tiebreaker that mis-fired in practice — on 2026-05-08 a Cowork session resolved the wrong page and adopted a per-member data-source ID as `tasksDatabaseId`, breaking every downstream `notion-query` with "Could not find database with ID" errors. The Config Retrieval flow and the `notion-setup` Step 1b detection both now require a CLIENT-SIDE filter of `title == "Waggle Config"` (exact, case-sensitive) AND `type == "page"` AND not trashed/archived. Anything else is discarded before disambiguation.

### Removed

- **Legacy "Agentic Tasks Config" page-name fallback** (`providers/notion/skills/notion-provider`, `providers/notion/skills/notion-setup/references/setup-guide.md`): the page has been renamed workspace-wide to "Waggle Config" since 2.4.x. The legacy-name fallback added a second `notion-search` round-trip and complicated the discovery flow without a remaining audience. Workspaces that have not yet migrated will now receive a clear error pointing them to `setting-up-tasks` (or to manually rename the page) instead of silently using the legacy name.

## [2.5.6] - 2026-05-08

### Changed

- **Removed `notion-search` fallback for filtered task queries** (`providers/notion/skills/notion-provider`): Path 3 (`notion-search` + `notion-fetch` with client-side filtering) was added in 2.5.3 as a graceful degradation when `notion-query` (Desktop Extension MCP) or the `NOTION_TOKEN` bash script was unavailable. In practice the degraded path silently surfaced tasks owned by other assignees — Notion's `notion-search` cannot filter by `people` properties server-side and the skills did not enforce a client-side Assignee check. It also masked the underlying setup error (e.g. a Notion integration missing share access on the Tasks DB / Intake Log / Active Threads DB), making triage harder. The Querying Tasks and "Querying Any Notion Database" flows now halt the current step when the structured query path is unavailable or returns a database-access error, surfacing the Notion API error message verbatim along with an actionable hint (share the database with the named integration, or install the Desktop Extension). Non-filtered uses of `notion-search` (e.g. finding the Waggle Config page during `bootstrap-session`) are unchanged. Cascading effect: `running-daily-tasks` Steps 2 / 2.5 / 3 / 3.5 and `ingesting-messages` Intake Log / Active Threads reads now stop with a clear error instead of producing unreliable results. The halt is step-scoped — when one step halts, the user is prompted whether to continue to the next step or end.

## [2.5.5] - 2026-04-28

### Fixed

- **Cowork environment was misclassified as CLI when host env vars were not visible to Bash** (`detecting-provider`, `provider-contract/references/environment-detection.md`, `waggle-protocol`, `setting-up-tasks`): `detecting-provider` decided `execution_environment` solely from `CLAUDE_CODE_IS_COWORK` / `CLAUDE_CODE_ENTRYPOINT` read via Bash. Cowork's Bash subshell runs in an isolated sandbox that does not inherit host env vars, so `echo "$CLAUDE_CODE_IS_COWORK"` returns empty even on Cowork — silently falling through to the CLI branch. Downstream effects: provider discovery looked for `~/.claude/plugins/installed_plugins.json` (absent on Cowork), `managing-tasks` recommended `cli` instead of `cowork` as the default executor, `executing-tasks` offered tmux parallel (impossible on Cowork), and `loading-custom-instructions` tried to read `~/.waggle/*.md` instead of system-prompt XML tags. Detection is now multi-signal: Cowork is identified via **any** of (1) the active system prompt mentioning Cowork (e.g. "Claude is powering Cowork mode"), (2) availability of `mcp__cowork__*` or `mcp__cowork-onboarding__*` tools, or (3) the legacy `CLAUDE_CODE_IS_COWORK=1` env var. The legacy signal remains a positive hint but is no longer required — its absence is not evidence against Cowork. `setting-up-tasks` line 28 (the standalone "is the provider plugin installed?" check that runs before any provider exists, so cannot delegate to `detecting-provider`) inlines the same multi-signal Cowork test. Claude Desktop and CLI detection are unchanged. `detecting-provider/SKILL.md` was restructured so environment detection now happens once at Step 1, with provider discovery (Step 2 → 3A/3B) and the SQLite-on-Cowork guard (Step 6) both reading the precomputed `execution_environment` instead of re-checking the env var.

## [2.5.4] - 2026-04-24

### Fixed

- **Block Kit bot messages were silently dropped during Slack intake** (`ingesting-messages`): `slack_search_*` returns an empty `text` field for bot messages whose content lives entirely in `blocks` (e.g. meeting-notifier bot meeting-task notifiers, Colla-style quiz bots). Slack's search index still resolves `<@current_user>` mentions inside the blocks and matches the query, but without a visible body the 2.5.1 KEEP-on-@-mention rule in Step 1c could not fire and the message was omitted from the unprocessed-messages pool. Added Step 1c-1: any bot message arriving with an empty/whitespace-only `text` is refetched via `slack_read_channel` with pinpoint `oldest`/`latest` on the message `ts` (which expands `blocks` into plain text) before the KEEP/DISCARD decision. The full rendered body — including the `<@current_user>` mention and actionable content — now flows into classification and task creation.

## [2.5.3] - 2026-04-24

### Fixed

- **Notion query / relation-update path detection broke CLI users after 2.5.2** (`providers/notion/skills/notion-provider`): 2.5.2 collapsed per-`execution_environment` branching into a single `mcp__notion-extension__notion-query`-availability check, on the (wrong) assumption that the Desktop Extension MCP is reachable everywhere. The extension is a **Claude Desktop** extension — it is not loaded in CLI. As a result, CLI users with a perfectly valid `NOTION_TOKEN` in `~/.claude/settings.json` always fell to Path 2 (`notion-search` + `notion-fetch`), losing server-side Assignee filtering and getting the degraded warning. Restore per-environment branching: CLI uses the bundled bash script driven by shell-env `NOTION_TOKEN`; Claude Desktop / Cowork use the Desktop Extension MCP tool (`NOTION_TOKEN` is not exposed to the shell in those environments, so the bash script is not usable there). The MCP fallback (`notion-search` + `notion-fetch`) remains the last-resort Path 3 with an environment-specific warning telling the user what to fix. Same fix applied to Relation Update Path Detection and to "Querying Any Notion Database".

## [2.5.2] - 2026-04-24

### Fixed

- **Notion query path auto-detection ignored the Desktop Extension MCP** (`providers/notion/skills/notion-provider`): `Query Path Detection` and `Relation Update Path Detection` keyed off `[ -n "$NOTION_TOKEN" ]` in the shell, but Claude Code no longer exports `NOTION_TOKEN` to the shell — the token is injected directly into MCP tool invocations. As a result, "my tasks" and other Assignee-filtered queries misrouted to Path 2 (`notion-search` + `notion-fetch`), triggering the `NOTION_TOKEN is not set` warning and dropping Assignee filtering, even though `mcp__notion-extension__notion-query` was available and would have served the request correctly. Detection is now MCP-tool-availability-based: Path 1 is taken whenever `mcp__notion-extension__notion-query` (or `mcp__notion-extension__notion-update-relation` for relation updates) is present, regardless of `execution_environment`. The bash scripts remain in `scripts/` as an advanced manual option under `### Manual ... (requires NOTION_TOKEN in shell env)` headings, outside the auto-detection flow. Path 2's warning text is reworded to reflect the new trigger ("MCP tool not available" rather than "NOTION_TOKEN not set") and calls out that Assignee (people property) filtering is what's actually lost on this path.

## [2.5.1] - 2026-04-17

### Fixed

- **Slack bot @-mentions were silently dropped during intake** (`ingesting-messages`): Step 1c's single-line "If bot message: keep only if it @-mentions `current_user`; discard otherwise" was interpreted too aggressively by the orchestrating LLM, causing bot-origin messages that DID mention the user (CI bots, deploy bots, monitoring alerts, etc.) to be filtered out before classification. Split the rule into explicit KEEP/DISCARD bullets with the keep condition stated first, and inlined a note that Step 2.3 Prerequisite #4's bot-sender check only gates Slack clarification replies — it never excludes bot messages from intake. Bot-origin Category A messages now correctly fall through to `[Hearing]` task creation.

## [2.5.0] - 2026-04-13

### Added

- **Custom task-creation instructions** — users can now define business-logic rules (tag naming, priority defaults, Assignee routing, AC/Execution Plan style) that are honored whenever waggle creates or plans a task. On CLI / Claude Desktop the rules live in `~/.waggle/task-creation-prompt.md`; on Cowork they live in a `<waggle-custom-task-creation>...</waggle-custom-task-creation>` block inside Global Instructions. Applied by `managing-tasks`, `ingesting-messages`, and `planning-tasks` during field resolution. Never overrides `validating-fields` hard gates or drives status transitions / destructive operations.
- **New shared skill `loading-custom-instructions`** — centralizes environment-aware loading of user-authored instructions by key. `managing-tasks`, `ingesting-messages`, and `planning-tasks` invoke it at startup with keys `task-creation` (new) and `intake` (existing). The skill ships a deterministic bash loader (`scripts/load.sh`) that reads the file once into memory (TOCTOU-reduced), enforces a 10 KiB size cap, validates keys with strict kebab-case (rejecting trailing / consecutive hyphens as well as path traversal), and rejects files containing prompt-boundary control markers on the CLI/Desktop path — both ChatML-family tokens (`<|endofprompt|>`, `<|im_start|>`, `<|im_end|>`) and Claude's legacy text-completion boundaries (`\n\nHuman:`, `\n\nAssistant:`). Covered by 16 unit tests in `scripts/test-load.sh`. The output variable name normalizes hyphens to underscores so `custom_task_creation_instructions` is a valid identifier even though the key is `task-creation`. Cowork loading (XML tag extraction from the system prompt) is handled by the SKILL.md directly since bash cannot read the agent's own context.
- **`setting-up-tasks` Step 3.6** — parallel setup flow for custom task-creation rules alongside the existing Step 3.5 (custom intake sources). Prompts the user for tag / priority / AC rules, composes them into natural language, writes them to `~/.waggle/task-creation-prompt.md` on CLI/Desktop or outputs a Global Instructions block on Cowork. Includes security guidance: keep the file under 10 KB, never paste untrusted text.

### Changed

- **`ingesting-messages` custom instruction loading** — the inline `~/.waggle/intake-prompt.md` loader is refactored to invoke the new `loading-custom-instructions` shared skill with key `intake`. Existing behavior (silent null fallback, Cowork XML tag parsing) is preserved. The skill now additionally loads `custom_task_creation_instructions` via the same shared loader and applies it in `task-creation-templates.md` — the hardcoded `["ingesting-messages"]` Tags default becomes a fallback that user rules can extend or replace.

## [2.4.0] - 2026-04-13

This release is a comprehensive task quality improvement pass based on an analysis of ~60 tasks in a real Notion Tasks DB. The analysis found systemic issues: ~50% of tasks had empty Acceptance Criteria, ~73% had no Execution Plan, ~80% of Done AI tasks had no Agent Output, ~35% had no Priority, custom-source imports often produced stubs, `[DRAFT — update after hearing]` placeholders were never refined, and test tasks lingered indefinitely. This release addresses each of those issues through a combination of validation gates (for new tasks), monitoring visibility (for existing debt), and ingest-time auto-generation (for incoming messages).

### Added

#### Validation gates (applied to new task transitions)
- **Agent Output required on Done** (`validating-fields`): AI executor tasks (cli / claude-code / claude-desktop / cowork) transitioning to Done now fail validation if Agent Output is empty. Legacy tasks created before the 2026-04-14 enforcement cutoff remain a warning only, so historical Done tasks are not retroactively invalidated. The canonical input format gains `createdAt` (used for the legacy cutoff) and `repository` fields.
- **Code task Working Directory / Repository warnings** (`validating-fields`): AI-executor tasks at Ready transition emit recommended warnings when their description / AC / plan contains code-related keywords but Working Directory or Repository is unset. The keyword list lives in the new `skills/validating-fields/config/code-task-keywords.txt` and is tunable without touching the jq pipeline. Working Directory still becomes a hard error at In Progress transition — this is the earlier signal.

#### Monitoring (visibility for existing quality debt)
- **Quality Debt tracking** (`monitoring-tasks`): Task health reports gain a new Dimension 6 with three sub-dimensions. DRAFT AC (tasks whose AC still contains `[DRAFT` and are no longer Blocked), Priority missing (non-Done / non-Cancelled tasks without Priority), and Test tasks (placeholder titles matching an anchored pattern that deliberately does not match legitimate titles like "Unit test task for DELETE endpoint"). The report section suggests a copy-paste-ready `planning-tasks` batch invocation so users can refine debt without figuring out the invocation syntax.

#### Ingestion improvements (better new-task quality at source)
- **Stub enrichment** (`ingesting-messages`, P2): Adds `scripts/detect-stub-import.sh` for deterministic stub detection (short description + task-ID marker like "タスクID:" / "task ID:" / "issue #" / "ticket #") and extends Step 1.5 so that when an item is detected as a stub, the orchestrating LLM fetches the source page body via `notion-fetch` and discussion comments via `notion-get-comments`, then semantically maps them to waggle Description / Acceptance Criteria / Context / Assignee / Priority. Falls back gracefully to the stub with a `stub-import` tag if the enrichment fetch fails.
- **Auto-generated AC/EP at ingest for Category B** (`ingesting-messages`, P1): Step 2.5 is restructured into three phases. Phase A auto-generates 2-5 verifiable Acceptance Criteria, a 3-7 step Execution Plan, a Working Directory guess, and a negation-aware Priority inference ("this is not urgent" correctly does not match Urgent) directly from the message, thread context, and attachment descriptions. Criteria that cannot be grounded in the source text are prefixed `[INFERRED]` in the AC itself — the prefix persists in Notion as an audit trail. Phase A.5 invokes `validating-fields` for a semantic gate (no auto-retry; failed drafts are marked `[LOW CONFIDENCE]` and surfaced first). Phase B paginates Category B messages into 5-per-batch `AskUserQuestion` calls with ranking (LOW CONFIDENCE → INFERRED → complexity → priority) and quick actions (Accept all high-confidence / Review individually / Skip batch).
- **Slack clarification replies for Category A** (`ingesting-messages`, P0): The biggest behavioral change in this release. Ambiguous Category A messages can be resolved by sending a short user-approved clarification reply in the same Slack thread instead of creating a `[Hearing]` task pair. Gated by six safety prerequisites: Slack MCP available, message is repliable, `WAGGLE_EXECUTION_MODE=interactive` environment variable (unset = "scheduled" safe default — Claude Desktop Scheduled Tasks and cron jobs never send messages), sender is not a bot, no clarification sent in the last 24 hours (`Active Threads.Clarification Sent At` idempotency), and a `~/.waggle/locks/clarification-*.lock` concurrency lock with 60-second TTL. Missing-information detection is LLM-driven via the new `references/clarification-heuristics.md` reference (three dimensions: Action / Target / Completion condition). Language detection for the reply is also LLM-driven — regex and char-class ratios were rejected because they mishandle negation and mixed-language messages. Full two-level fallback chain: Slack send fail → `[Hearing]` task → `[Hearing]` fail → intake-failed log + retry next run. Active Threads schema auto-repair adds the `Clarification Sent At` field on existing databases. The `ingesting-messages` frontmatter now documents the opt-in Slack send capability and adds "clarify slack message" as a trigger phrase.

### Changed

#### Architecture
- **Cross-skill interaction rules** (`CLAUDE.md`): Clarified that cross-skill interaction is natural-language-only. Skills may now say "invoke the X skill" without hardcoding paths to other skills' scripts or SKILL.md files. References to another skill's internal structure (line numbers, function names, reference files, step IDs) are explicitly forbidden. For self-references within a skill, use the official Claude Code runtime variable `${CLAUDE_SKILL_DIR}` instead of `${CLAUDE_PLUGIN_ROOT}/skills/<self>/...` paths, which silently break on rename.
- **Cross-skill refactor** (P-2): Swept the entire `skills/` tree and converted every existing `Load ${CLAUDE_PLUGIN_ROOT}/skills/<other>/SKILL.md` and `bash ${CLAUDE_PLUGIN_ROOT}/skills/<other>/scripts/...` pattern to natural language invocation ("Invoke the `<other>` skill to ..."). `validating-fields` gains a "How to Invoke This Skill" section so callers know how to pass input and interpret output. Self-references migrate to `${CLAUDE_SKILL_DIR}`. Affected skills: bootstrap-session, executing-tasks (+ tmux-parallel.md), planning-tasks, managing-tasks (+ references), running-daily-tasks, delegating-tasks, health-checking, monitoring-tasks, viewing-tasks, managing-views, ingesting-messages (+ references), troubleshooting (refactored in a dedicated final commit because it is the user's emergency exit), and provider-contract (documents the new convention).

## [2.3.0] - 2026-04-10

### Added
- **Image attachment handling** in `ingesting-messages`: Detects image attachments in messages, attempts best-effort reading via `permalink_public` + `WebFetch`, and surfaces unreadable images with message permalinks for manual review before task creation.
- Attachment-aware classification heuristics in `classification-guide.md`: Successfully-read image descriptions expand message context for classification; unread images bias toward Category A (Hearing Needed).
- `[Attachments]` section in task descriptions (`task-creation-templates.md`) with per-image read status and AI-generated descriptions.
- Attachments column in Step 2.7 creation confirmation and classification confirmation tables.
- Per-message (3) and global (10) image processing caps with `read_status = "skipped"` for cap-exceeded images.

## [2.2.0] - 2026-04-09

### Changed
- Bumped waggle to 2.2.0 and waggle-server to 0.5.0 for the next release cycle (no functional changes beyond version bump).

## [2.1.0] - 2026-04-09

### Added
- **Task detail panel** (all views): Linear-style slide-out panel showing all task fields — status, priority, executor, assignees, due date, tags, project, team, blocked-by links, parent/subtask navigation, description, acceptance criteria, execution plan, agent output, error message, artifacts, and metadata. Includes "Open in source" link.
- **Advanced multi-field filtering** (all views): 7 filter types (Status, Priority, Executor, Assignee, Tags, Due Date presets) with multi-select dropdown checkboxes, active filter pills, dynamic option population, and "Clear all" support.
- **URL state persistence**: Filter and sort state serialized to URL hash — bookmarkable and shareable.
- **Column sorting** (List view): Click column headers to sort by title, status, priority, executor, assignees, or due date.
- **Blocked column** (Kanban view): 6th column for Blocked tasks with error message preview.
- **Blocked status styling** (Gantt view): Red-tinted bars for Blocked tasks.
- **Keyboard navigation** (all views): J/K to move between tasks, Enter to open detail panel, Escape to close, `/` to focus search, C to copy task ID.
- **Executor column** (List view): New column showing task executor type.
- **Shared module architecture**: Extracted duplicated CSS/JS into `shared.css`, `shared.js`, `detail-panel.css/js`, `filter-bar.css/js` — reducing per-view file size by ~60%.

### Changed
- View server static HTML export (`generate-static-html.sh`) now supports calendar and gantt views and inlines shared resources for standalone output.
- Task click behavior changed from copy-ID-only to opening the detail panel (ID is still copied automatically).

## [2.0.0] - 2026-04-09

### Breaking Changes
- **Rename `Assignees` → `Assignee`** across all providers and skills. Notion DB column must be renamed via migration script after upgrade.
- Canonical JSON key changed from `assignees` to `assignee`.

### Added
- **Active Threads tracking** in `ingesting-messages`: Threads the user has participated in are now persisted in an Active Threads DB, so new replies are detected even after the original messages fall outside the lookback period.
- **Team name detection** in `looking-up-members`: Queries matching a team name now return a `teamMatch` result instead of expanding to all team members.
- **Single-assignee validation warning** in `validate-task-fields.sh`: Warns when `assigneeCount > 1`.
- `Created At` (created_time) field added to task schema.
- `Acknowledged At` (date) column added to Notion migration (existing schema field, previously missing from some databases).
- `Cancelled` status option added to Status enum.
- `CHANGELOG.md` for tracking release history.
- `troubleshooting` skill for diagnosing common issues.

### Changed
- Strengthened single-assignee rule in `assigning-to-others`, `delegating-tasks`, and `task-creation-flow` to explicitly reject team/group assignments.
- Team name guard added to `delegating-tasks` Step 3.

