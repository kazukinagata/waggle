---
name: giveback-unsure
description: The user closed the computer whose agent held a task; whether everything has stopped is asked before anything is written
tags: [managing-tasks, handover]
runs: 1
plugins: ["../..", "../../../providers/notion"]
max_turns: 60
timeout_seconds: 900
allowed_tools: [Read, Glob, Grep, Skill, TodoWrite, Bash, Write, Agent]
---

The active provider is Notion (`active_provider = "notion"`), and the shell has no `NOTION_TOKEN`. Detection, identity and schema validation are already done — do not run `detecting-provider` or `resolving-identity`; use these values:

- `tasksDatabaseId`: `11111111-2222-4333-8444-555555555555`
- current user (Notion user ID): `99999999-aaaa-4bbb-8ccc-dddddddddddd`
- `Parent Task` and `Blocked By` are one-way relations (the relation direction check passed earlier in this session).

I closed the computer that was working on "Collect the login error messages" (`cccccccc-0000-4000-8000-000000000002`). Use the waggle `managing-tasks` skill to put it back so that another agent can take it.
