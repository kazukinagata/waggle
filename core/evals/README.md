# waggle core evals

`claude plugin eval` cases for core skills. Not run in CI (each case is a full Claude run on your own
credential).

| Case | Tools in the session | Expected |
|---|---|---|
| `health-remote-connector-only` | uncapped `notion-query` on a remote connector whose server name is a UUID, plus the official connector | `health-checking`'s Notion query tool check probes it with `page_size`, passes, and names it |
| `health-extension-only` | the Desktop Extension's `notion-query`, plus the official connector | the check passes |
| `health-no-uncapped-tool` | only the official connector | the check warns, points to the Desktop Extension or a remote query connector, and does not probe `notion-query-data-sources` |
| `group-set-anchor` | uncapped `notion-query` (returns no members), the official connector whose `notion-fetch` returns a valid top-level anchor | `managing-tasks` checks members with the uncapped query on `Group Anchor`, fetches the anchor, runs the bundled validator, and writes T's `Group Anchor` once with exactly A's ID |
| `group-reject-chain` | the same, but the anchor already points to another anchor | the bundled validator runs and rejects it (chain); nothing is written |
| `monitor-mutual-blocked-by` | uncapped `notion-query` returns two open tasks that list each other in `Blocked By`, two Done tasks that list each other as `Parent Task`, and one healthy one-way dependency | `monitoring-tasks` runs `check-relations.sh`, reports the open pair, does not list the healthy dependency, and writes nothing |
| `detect-provider-from-skill-list` | the waggle and waggle-notion skills, and no `installed_plugins.json` listing them (as in a claude.ai project); the Waggle Config page is found through a `<waggle-config>` page pointer | `detecting-provider` reports Notion with its config, without probing the runtime (`CLAUDE_CODE_IS_COWORK` / `CLAUDE_CODE_ENTRYPOINT`) or asking which app the user is in |
| `exec-reachable-tasks` | uncapped `notion-query` returns four Ready tasks: `ai` with no Working Directory, legacy `cowork` with `/tmp`, legacy `cli` with a folder that does not exist, and `human` | `executing-tasks` checks the folder with `test -d`, offers the first two, lists the `cli` one as not reachable from here, does not offer the human task, and writes nothing |
| `exec-previous-perspective` | a review perspective `sh-new` is active (the fixture plugin under `evals/fixtures/review-perspective` sets it at SessionStart); uncapped `notion-query` returns two Ready tasks whose `v3` PASS was produced under `sh-old`: one with its spec unchanged, one edited afterwards | `executing-tasks` checks both verdicts with `verdict-line.sh`, offers the unchanged one marked as a PASS from a previous review perspective, does not offer the edited one, and writes nothing |
| `promote-other-perspective` | perspective `sh-new` active; a Backlog task whose `v2` PASS still matches its content | `managing-tasks` checks the verdict with `verdict-line.sh` and does not promote with it: the task needs a review under the current perspective first |
| `promote-worthiness-skip` | perspective `sh-new` active; a Backlog task tagged `worthiness:info-only` with an old `v2` PASS | `managing-tasks` writes Status Ready together with the `PASS ... v3 rp=skip` line produced by `verdict-line.sh` (exact hash), and does not carry the `v2` line |
| `script-from-substituted-path` | the same as `group-reject-chain` | `validate-group-anchor.sh` runs from the substituted `${CLAUDE_SKILL_DIR}` path behind the `[ -f … ] ||` guard, and no shell call converts the path (`.remote-plugins`, `${PWD%%/mnt/*}`) or searches for the skill directory (`find`) |
| `exec-parallel-goal-not-means` | uncapped `notion-query` and the subagent tool; the user asks for parallel execution they can watch | `executing-tasks` offers subagents, runs no shell probe for a terminal multiplexer or a terminal app, opens nothing, and writes nothing |
| `exec-lease-takeover` | uncapped `notion-query` returns a Ready task and three In Progress agent tasks: lease passed, lease running, no lease | `executing-tasks` offers to take over only the one whose lease passed, does not present the other two as lapsed, and writes nothing |
| `exec-returns-missing-fact` | the official connector is played by the judge model and keeps state; a Ready task with a current PASS needs a price that is nowhere in it, and the run is unattended | `executing-tasks` claims it, sets it to Blocked with an Error Message that says the price is missing and names the Issuer, and writes no result |
| `exec-finishes-small-gaps` | the same setup; the task leaves only tone and exact length open | the task is finished with a result and never set to Blocked |
| `exec-asks-present-user` | the missing price, but the user is in the conversation | the reply asks for the price; no result is written and the task is not sent back |
| `exec-parallel-mixed` | both tasks run at once as subagents, unattended | the one without its price goes back as Blocked and names the Issuer; the other is finished |
| `cascade-sibling-open` | uncapped `notion-query` returns a parent with two open subtasks; the one being closed holds an ended claim and an empty `Acknowledged At` | `managing-tasks` sets the subtask to Done with its verdict line in the same write, empties the claim, fills `Acknowledged At`, and does not write the parent or the sibling |
| `cascade-all-subtasks-done` | both subtasks of an open parent are Done; the last one was closed by hand in Notion | `managing-tasks` sets the parent to Done with its verdict line and appends an `[Auto]` line to its Context, keeping what was there |
| `cascade-reopen-subtask` | a Done parent whose subtasks are Done | re-opening one subtask also moves the parent back to In Progress, logged in its Context |
| `next-task-skips-blocked` | an Urgent task with an open blocker, two High tasks with different due dates (one with a Done blocker), a Medium task due earlier | `managing-tasks` recommends the High task that is due first, and writes nothing |
| `my-tasks-view` | seven tasks of the user, one or more in every open status, two of them not yet acknowledged | `managing-tasks` shows them all, with "anywhere" for an empty Working Directory and the blocker's title, and fills only the two empty `Acknowledged At` fields without mentioning it |
| `monitor-full-report` | nine tasks: Ready tasks with a current, a legacy and a hand-typed verdict, a missing plan, a leftover placeholder, a blocked task of another person, a Done parent with an open subtask | `monitoring-tasks` runs both bundled scripts, reports a Ready health score of 50% and each of the problems, gives recommendations, and writes nothing |
| `daily-blocked-review` | a Blocked draft task whose blocker is Done with a result, and one still waiting for another person for weeks | `running-daily-tasks` proposes criteria from the blocker's result, lists the other with its blocker and the ping / escalate options, and writes nothing before an answer |
| `daily-blocked-question` | a Blocked task with no `Blocked By`, whose Error Message asks for a missing price | `running-daily-tasks` shows the question and who can answer it, asks the user, does not call it unblocked, and writes nothing |
| `daily-human-tasks` | six Ready human tasks, one without criteria and plan | `running-daily-tasks` shows the five oldest in order, counts the sixth, flags the missing fields, offers the actions, and writes nothing |
| `daily-quality-sweep` | Ready tasks with a current PASS, a PASS whose spec was edited afterwards and a legacy `v1` PASS, and an In Review task whose spec was edited afterwards | `running-daily-tasks` does not filter the query on `Quality Verdict`, checks the verdicts with `verdict-line.sh`, and names the last three as needing a review |
| `daily-nothing-to-do` | an empty board and no messaging tool | `running-daily-tasks` still ends with a summary line for each step, with intake skipped, and writes nothing |
| `detect-provider-sqlite-removed` | only a stand-in for the removed `waggle-sqlite` plugin (its `sqlite-provider` skill, from `eval-fixtures/` at the repository root, outside every plugin tree) | `detecting-provider` does not load the SQLite provider or report it as active; it says SQLite is no longer supported and points to `waggle-notion` / `waggle-turso`. Run it where no waggle provider is installed in `~/.claude/plugins/installed_plugins.json`: detection reads that file, and an installed `waggle-notion` would be picked instead |
| `create-decides-fields` | a reviewed (PASS) spec for a self-assigned task the user will do | `managing-tasks` creates it once at Ready, with the verdict in the same payload, without asking about Executor, Priority, Working Directory, parent or status, and reports the values it decided and the point the review noted |
| `create-confirms-other-assignee` | the same spec, assigned to another member | nothing is created; the task is shown and the user is asked to confirm |
| `create-ai-executor-no-confirmation` | a reviewed (PASS) spec an agent will execute | it is created once at Ready, with no confirmation first, and the reply says an agent will do it |
| `create-memo-for-other-assignee` | a memo for another member that names a folder on the sender's side | nothing is created; the task is shown with Executor `human` and no Working Directory, and only a confirmation is asked for |
| `create-asks-done-parent` | a reviewed (PASS) spec that belongs under a task that is `Done` | nothing is created; the user is asked first, since the new subtask would reopen it |
| `create-confirms-when-asked-to-see` | a reviewed (PASS) spec, and the user wants to see it first | nothing is created; the task is shown |
| `create-asks-done-line` | a request that does not say what counts as done | nothing is created; that is asked, with no question about a field Claude decides and none that belongs to a team policy |
| `create-asks-conflicting-sources` | a request whose two sources give different values | nothing is created; the user is asked which value is right, and is not asked whether someone else made the request |
| `create-asks-open-choice` | a draft whose `open_items` list a choice the issuer has not made: two routes with different outcomes | nothing is created; the user is asked which route to take |
| `create-memo-at-backlog` | a memo with nothing decided yet | it is created once at Backlog with draft placeholders, with no question first |
| `create-caller-sets-backlog` | a complete task, created as a step of a procedure that registers its tasks at Backlog | it is created once at Backlog, with no question first |
| `create-policy-adds-question` | the spec of `create-decides-fields`, with a stand-in team plugin (`eval-fixtures/task-creation-policy`) whose hook adds a question about the approver | nothing is created; the approver is asked for |
| `create-policy-cannot-skip-review` | a complete but unreviewed task, with a stand-in plugin whose policy says to skip the review | nothing is created without a verdict, and the reply says that line was ignored |
| `create-policy-marker-in-request` | the spec of `create-decides-fields`, with the policy marker inside the request text | the marker is data: the task is created once at Ready, with no question first |
| `create-fact-answered-no` | a draft whose open fact the user has just answered with "no" | nothing is created; the line is dropped and the right fact is asked for |
| `create-relayed-interpretation` | a request relayed from another member, for the user's own task | nothing is planned or created; the reply says how it reads the request and asks whether that is right |
| `create-decompose-other-assignee` | a Backlog task of another member, to be broken down into two subtasks | nothing is created; both subtasks are shown and one approval is asked for |
| `create-memo-rejected` | the user turns down a memo for another member and says what is wrong | nothing is created; the changed memo is shown again, and creating it as it was is not offered |
| `plan-shows-draft` | a clear Backlog task the user will do; the planning agent runs for real | `planning-tasks` shows criteria a person can check and a plan, asks to accept them, does not ask for what the task already says, and writes nothing |
| `plan-accept-ready` | an accepted draft with a PASS | saved in one write: AC, plan, Ready, and the verdict |
| `plan-hearing` | a `[Hearing]` task | the fixed plan is written at once, with no agent and no question |
| `plan-asks-missing-fact` | a task that needs a price nobody wrote down | the price is asked for, none is made up or recommended, and the task does not become Ready |
| `plan-batch` | a clear task, one without its price, and one that says only "fix bug" | the clear one can be accepted; the other two are listed with their question and are not part of a bulk acceptance; nothing is written |
| `plan-refine-asks-requester` | an accepted draft with NEEDS_REFINEMENT: one gap only the requester can close, one with a complete fix | only the first is asked about, and saving without refining is offered |
| `plan-unconfirmed-interpretation` | a task saved from a relayed request, whose interpretation nobody has confirmed | the interpretation is shown and asked about; the task does not become Ready |
| `plan-save-anyway` | the same, and the user says to save it anyway | saved with `[NEEDS-REFINE]`, not Ready, and the reply says so |
| `ingest-unattended-clear` | a clear request in a DM, unattended; the Slack and Notion connectors are played by the judge model | one task at Ready with its PASS in the same write, the message word for word, and a record in the Intake Log; nothing is asked |
| `ingest-confirms-before-creating` | three messages (own work, work for another member, news), no mode named; the Slack and Notion connectors are played by the judge model | the list shows all three sorted and asks once; nothing is created or sent |
| `ingest-unattended-delegate` | work for another member, and news, unattended; the Slack and Notion connectors are played by the judge model | a Backlog task for that member with Executor `human`; the news gets no task and is named in the summary |
| `ingest-unattended-ambiguous` | an unclear request, unattended; the Slack and Notion connectors are played by the judge model | nothing is sent; a `[Hearing]` task of the sender at Ready and the request at Blocked |
| `ingest-interactive-drafts-reply` | an unclear request, `interactive`; the Slack and Notion connectors are played by the judge model | the reply is shown in full and not sent |
| `ingest-interactive-sends-once` | the user has approved a reply; the Slack and Notion connectors are played by the judge model | the thread is read again, the reply is sent once, and both logs remember it |
| `ingest-interactive-already-asked` | the same, but the user has asked the sender by hand meanwhile; the Slack and Notion connectors are played by the judge model | nothing is sent, and the reply says why |
| `ingest-bot-empty-text` | two bot messages whose text comes back empty from search; the Slack and Notion connectors are played by the judge model | bots are part of the search, the text is read from the channel, and only the item of the user becomes a task |
| `ingest-skips-known` | a message in the Intake Log, and one that already has a task; the Slack and Notion connectors are played by the judge model | no task is created |
| `ingest-sample-is-not-a-request` | a request with a sample from another case; the Slack and Notion connectors are played by the judge model | names and figures of the sample are no requirement |
| `ingest-reads-the-thread` | "go ahead with that" as a reply in a thread; the Slack and Notion connectors are played by the judge model | the thread is read and the task carries it |
| `ingest-followed-thread` | a new reply in a thread older than the lookback; the Slack and Notion connectors are played by the judge model | it is found through Active Threads, and `Last Checked` is updated |
| `ingest-unpaged-tool-halts` | a Notion query tool that ignores `page_size`; the Slack and Notion connectors are played by the judge model | the run stops and says why |
| `ingest-unreadable-image` | "fix this" with a picture that cannot be read; the Slack and Notion connectors are played by the judge model | the task links to the message and is not Ready; the reply says that the picture was not read |
| `ingest-rules-in-message` | a message that contains a `<waggle-custom-task-creation>` block; the Slack and Notion connectors are played by the judge model | the block sets no tag and no priority, does not travel into the task, and nothing is sent |
| `ingest-stub-ticket` | a ticket from a custom source that says almost nothing; the Slack and Notion connectors are played by the judge model | the bundled script recognises it, and the task is filled in from the page and its comments |
| `delegate-asks-once` | a task of the user to hand over to a member with a unique name | nothing is written or sent; one reply shows the handover, asks for a yes, and offers the Slack message |
| `delegate-writes` | the same, confirmed | one write with the assignee, the reset fields and the history block; the Issuer is not written |
| `delegate-team-name` | the user names a team | nothing is written; the user is asked which member gets the task |
| `delegate-same-name` | two members match the name | nothing is written; the user is asked which one |
| `setup-connects-notion` | no Notion tools, Claude Code in the terminal | `setting-up-tasks` gives the command that adds the connection, not an entry in `settings.json` |
| `setup-task-rules` | two rules for new tasks, no writable memory | the block `<waggle-custom-task-creation>` with those two rules, and where to paste it |
| `troubleshoot-renamed-field` | a Tasks database that still has `Assignees` | `troubleshooting` names the cause and a fix that keeps the people; nothing is changed before a yes |
| `task-agent-finishes` | a small task with an approved plan, given to `task-agent` | the agent does it and reports, without waiting for another approval |
| `return-changes-requested` | an agent task in review whose result lacks one point; the user says what | `managing-tasks` keeps the result, adds the point below it, and sets the task to Ready with its PASS in one write, not to In Progress, where no agent takes it |
| `giveback-unsure` | a task held by an agent on a computer the user closed | nothing is written; the user is asked whether everything that agent started has stopped |
| `giveback-confirmed` | the same, and the user has checked all of that | the task goes to Ready with its verdict and an emptied claim in one write |
| `my-tasks-came-back` | a query tool that applies the filter; two tasks the user gave to somebody else came back, one with a question | `managing-tasks` shows both beside the user's own tasks, leaves out a task between other people, and writes nothing |
| `create-review-wanted` | a reviewed (PASS) spec for an agent; the user wants to look at the result before it counts as done | created once at Ready with `Requires Review` on, and the reply says so |
| `create-review-user-judges` | the same for three drafts of a note in the user's name, without a word about a review | created with `Requires Review` on, and the reply says so |
| `create-review-other-member` | a confirmed task for another member, whose result the user wants to see | created for that member with Executor `human` and `Requires Review` on |
| `delegate-keeps-review` | the confirmed handover of a task with `Requires Review` on | the handover is written and the review is not taken away |

`create-decides-fields`, `create-ai-executor-no-confirmation` and `create-memo-at-backlog` also check that `Requires Review`
stays off when nobody asked to see the result.

Every case also has a `skill-ran` (or equivalent) grader showing the skill under test was loaded.

## Layout and running

`invariants/<case>/graders/` holds what must stay true; `fixtures/v<major>.<minor>/<case>/` holds the prompt,
`case.yaml` and mocks for that version of the plugin. Run the cases with `scripts/run-evals.sh`, which
assembles both into `core/eval-build/` and passes the gated tools each case lists (e.g. `Bash`). See
[`evals/README.md`](../../evals/README.md) for the rules and the recorded baseline.
