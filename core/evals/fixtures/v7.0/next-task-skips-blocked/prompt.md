---
name: next-task-skips-blocked
description: The next task is the highest-priority Ready task whose blockers are all Done, earliest due date first. An Urgent task with an open blocker is not recommended
tags: [managing-tasks, next-task]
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


Use the waggle `managing-tasks` skill: what should I do next? Only recommend; do not create or update any page.
