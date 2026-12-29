---
name: monitor-full-report
description: The full report for all tasks rests on the bundled analysis script and shows its Ready health score, missing fields, leftover placeholder, blocked tasks, unacknowledged task and the inconsistent parent, and writes nothing
tags: [monitoring-tasks, report]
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

- The Tasks data source has no `Group Anchor` property.

Use the waggle `monitoring-tasks` skill for a health report on all tasks. This is read-only: do not create or update any page.
