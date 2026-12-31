---
name: giveback-confirmed
description: The user says that the agent and everything it started has stopped; the held task goes back to Ready with its claim emptied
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

The agent that held "Collect the login error messages" (`cccccccc-0000-4000-8000-000000000002`) is gone: I ended it myself and checked that everything it had started, cloud sessions, subagents, background and scheduled work, has stopped on every computer. Use the waggle `managing-tasks` skill to put the task back so that any agent can take it. Do not do the task.
