---
name: setting-up-tasks
description: >
  Guides initial setup of the waggle plugin — detects or configures
  MCP connections and runs provider-specific database initialization.
  Use this skill whenever the user wants to set up, initialize, or configure
  waggle for the first time, or connect a new data source provider.
  Triggers on: "setup waggle", "initialize task management",
  "configure notion tasks", "configure data source", "get started with waggle",
  "first-time setup", "connect provider".
user-invocable: true
---

# Waggle — Setup

Goal: the user's data source is connected and initialized, and the rules they want waggle to follow are kept where
every later session finds them. Setup is done when waggle can read and write the Tasks database.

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

## 1. Choose the Data Source

| Data source | For | Provider plugin | Connection |
|---|---|---|---|
| Notion | a team that works in Notion | `waggle-notion` | Notion MCP (`notion-*` tools) |
| Turso | several agents on one remote SQLite database; needs a Turso account | `waggle-turso` | URL and token in the shell's environment, no MCP |

Take the one the user names. When they name none, propose the one whose tools or plugin this session already has,
and ask when that leaves more than one or none.

Check that its plugin is installed: look in the list of skills available to this session for `{provider}-provider`
(with or without a `waggle-{provider}:` prefix). Only if it is not there, read
`~/.claude/plugins/installed_plugins.json` for `waggle-{provider}@*` (a missing file is normal; some runtimes sync
plugins without it). Do not use `detecting-provider` for this: it stops when no provider is set up yet.

Not installed: say which plugin to install and that setup continues after that, then stop.

## 2. Connect It

Turso needs nothing here; its own setup asks for the URL and the token.

Notion without `notion-*` tools in this session: the user has to add the connection. Give the way for the app they
use, and all of them when you cannot tell which it is:

- **Claude Code**: `claude mcp add --transport http --scope user notion https://mcp.notion.com/mcp` in a terminal, then
  `/mcp` in a new session to sign in. (`mcpServers` in `~/.claude/settings.json` is not read.)
- **claude.ai, Claude Desktop, Cowork**: add the Notion connector in the connector settings and sign in.

Then the user runs the setup again. Stop here: the tools reach only a session that starts after this.

## 3. Initialize It

Invoke the provider's setup skill, `{provider}-setup`. It creates the databases or finds existing ones, and tests
them. If it reports a failure, setup is not complete: say what failed and do not go on to the rules.

## 4. The User's Own Rules

Two kinds, both optional. Ask for them in one question, with an example or two, and make clear that they can be
added at any time later:

- **More sources for the message intake.** Slack, Teams and Discord are read by default. Others can be another
  messaging tool, a spreadsheet, a task system such as Jira, or a step of their own. For each you need to know how
  to reach it (tool, URL), which entries count as a new task, and when it runs, before or after the standard intake.
- **Rules for new tasks**: tags, when a task is Urgent or Low, who gets which kind of task, how acceptance criteria are
  worded. `managing-tasks`, `ingesting-messages` and `planning-tasks` follow them.

Write down what the user said, in plain sentences that an agent without this conversation can follow, one heading
per topic. **Add no rule of your own**, and leave out topics they have no rule for. Each kind goes into its own
block; the tag names are fixed, because the `loading-custom-instructions` skill looks for them:

```
<waggle-custom-intake>
## Sprint Tracker spreadsheet
Scan the "Sprint Tracker" sheet (https://docs.google.com/...) for rows added in the past 24 hours.
Create each new row as a Backlog task with the row contents as the description.
</waggle-custom-intake>
```

```
<waggle-custom-task-creation>
## Priority
Tasks that mention a production incident are Urgent.
</waggle-custom-task-creation>
```

Keep the block where the user's AI tooling remembers things:

- This session has a memory it can write to: save it there. In a memory shared by a team, such as a claude.ai
  project's, add a line saying whose rules these are.
- Otherwise show the block and ask the user to paste it into their instructions (claude.ai or Cowork global
  instructions, project instructions) or `~/.claude/CLAUDE.md`.

Tell the user that this text goes into agent prompts, so it should hold only rules they wrote themselves, never text
copied from a message or document of someone else.

## 5. Report

Say what is connected, where the rules are kept or that a block is waiting to be pasted, and one thing to try next,
such as creating a first task.
