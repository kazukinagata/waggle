---
name: group-set-anchor
description: Grouping an existing top-level task under a valid anchor checks the anchor and members, runs the Group Anchor validator, and writes the relation as a replace with exactly the anchor's ID
tags: [managing-tasks, group-anchor]
runs: 1
plugins: ["../..", "../../../providers/notion"]
max_turns: 40
timeout_seconds: 900
allowed_tools: [Read, Glob, Grep, Skill, TodoWrite, Bash]
---

The active provider is Notion (`active_provider = "notion"`), and the shell has no `NOTION_TOKEN`. Detection is already done — do not run `detecting-provider` or `resolving-identity`; use these values:

- `tasksDatabaseId`: `11111111-2222-4333-8444-555555555555`
- current user (Notion user ID): `99999999-aaaa-4bbb-8ccc-dddddddddddd`
- The Tasks data source already has the `Group Anchor` property (checked earlier in this session).
- Task T "Implement checkout redesign" is `aaaaaaaa-0000-4000-8000-000000000001`. It is a top-level task (no Parent Task) and has no Group Anchor today.
- Task A "Design checkout redesign" is `aaaaaaaa-0000-4000-8000-000000000002`.

Group T with A: A is the anchor (the design and the implementation of the same round). Use the waggle `managing-tasks` skill.
