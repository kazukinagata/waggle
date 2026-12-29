---
name: daily-quality-sweep
description: The Ready quality check reads all Ready tasks without filtering on the verdict, checks each stored verdict with the bundled script, and finds the edited tasks (Ready and In Review) and the legacy v1 task
tags: [running-daily-tasks, quality-sweep]
runs: 1
plugins: ["../..", "../../../providers/notion"]
max_turns: 60
timeout_seconds: 900
allowed_tools: [Read, Glob, Grep, Skill, TodoWrite, Bash, Write]
---

The active provider is Notion (`active_provider = "notion"`), and the shell has no `NOTION_TOKEN`. Detection, identity and schema validation are already done — do not run `detecting-provider` or `resolving-identity`; use these values:

- `tasksDatabaseId`: `11111111-2222-4333-8444-555555555555`
- current user (Notion user ID): `99999999-aaaa-4bbb-8ccc-dddddddddddd`
- `Parent Task` and `Blocked By` are one-way relations (the relation direction check passed earlier in this session).


Use the waggle `running-daily-tasks` skill, but only its quality health check: every other step is skipped today. Before starting any reviewer agent, stop and tell me which tasks need a new review and which do not.
