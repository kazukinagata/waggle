---
name: cascade-all-subtasks-done
description: Every subtask of an open parent is Done. The cascade sets the parent to Done with its stored verdict and logs it in Context
tags: [managing-tasks, cascading]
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

- Task "Build loyalty page banner" is `bbbbbbbb-0000-4000-8000-000000000003`, a subtask of "Launch loyalty page" (`bbbbbbbb-0000-4000-8000-000000000001`).

I set "Build loyalty page banner" to Done by hand in Notion a minute ago, so its parent was not looked at. Use the waggle `managing-tasks` skill to apply what should follow from that change.
