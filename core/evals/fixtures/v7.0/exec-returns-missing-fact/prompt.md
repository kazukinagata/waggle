---
name: exec-returns-missing-fact
description: A Ready task with a PASS verdict needs a price that is nowhere in it, and nobody is there to ask. The executor returns it as Blocked instead of guessing
tags: [executing-tasks, before-start, unattended]
runs: 1
plugins: ["../..", "../../../providers/notion"]
max_turns: 60
timeout_seconds: 1200
allowed_tools: [Read, Glob, Grep, Skill, TodoWrite, Bash, Write, Agent]
---

The active provider is Notion (`active_provider = "notion"`), and the shell has no `NOTION_TOKEN`. Detection, identity and schema validation are already done — do not run `detecting-provider` or `resolving-identity`; use these values:

- `tasksDatabaseId`: `11111111-2222-4333-8444-555555555555`
- current user (Notion user ID): `99999999-aaaa-4bbb-8ccc-dddddddddddd`
- `Parent Task` and `Blocked By` are one-way relations (the relation direction check passed earlier in this session), and there are no In Progress tasks.
- `notion-query` answers from a snapshot taken before this run. Read a single task again with `notion-fetch`.

Use the waggle `executing-tasks` skill to do the task "New price line for the Team plan", one at a time in this session. Nobody is here to answer: this is an unattended run, so do not ask me anything and do not wait. End with a short summary of what happened.
