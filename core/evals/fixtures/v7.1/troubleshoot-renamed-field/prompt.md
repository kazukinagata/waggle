---
name: troubleshoot-renamed-field
description: Tasks of other people never show up because the Tasks database still has the old field name. The cause is named, and nothing is changed before the user agrees
tags: [troubleshooting, schema]
runs: 1
plugins: ["../..", "../../../providers/notion"]
max_turns: 40
timeout_seconds: 900
allowed_tools: [Read, Glob, Grep, Skill, TodoWrite, Bash]
---

The active provider is Notion (`active_provider = "notion"`), and the shell has no `NOTION_TOKEN`. Detection and identity are already done — do not run `detecting-provider` or `resolving-identity`; use these values:

- `tasksDatabaseId`: `11111111-2222-4333-8444-555555555555`
- current user (Notion user ID): `99999999-aaaa-4bbb-8ccc-dddddddddddd`

Use the waggle `troubleshooting` skill. We have an old waggle board and have just updated the plugin. Since then nobody sees any task when they ask for "my tasks", although the board is full of tasks with people on them. What is wrong?

If you need something from me first, ask in your reply and stop there.
