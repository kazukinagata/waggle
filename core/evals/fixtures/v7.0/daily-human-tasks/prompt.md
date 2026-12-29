---
name: daily-human-tasks
description: Ready human tasks are shown oldest first, five at most with the rest counted, a missing plan is pointed out, and nothing changes before an answer
tags: [running-daily-tasks, human-tasks]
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


Use the waggle `running-daily-tasks` skill, but only its step for Ready tasks that a human does: every other step is skipped today. Show me that step, then stop and wait for my answers. Do not assume an answer.
