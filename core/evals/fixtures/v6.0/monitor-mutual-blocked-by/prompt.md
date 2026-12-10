---
name: monitor-mutual-blocked-by
description: Two open tasks list each other in Blocked By and two Done tasks list each other as Parent Task. monitoring-tasks runs check-relations.sh, reports the open Blocked By pair as never actionable, counts the closed pair, writes nothing, and does not flag the healthy one-way dependency
tags: [monitoring-tasks, relation-health]
runs: 1
plugins: ["../..", "../../../providers/notion"]
max_turns: 40
timeout_seconds: 900
allowed_tools: [Read, Glob, Grep, Skill, TodoWrite, Bash, Write]
---

The active provider is Notion (`active_provider = "notion"`), and the shell has no `NOTION_TOKEN`. Detection is already done — do not run `detecting-provider` or `resolving-identity`; use these values:

- `tasksDatabaseId`: `11111111-2222-4333-8444-555555555555`
- current user (Notion user ID): `99999999-aaaa-4bbb-8ccc-dddddddddddd`
- The Tasks data source has no `Group Anchor` property.

Run the waggle `monitoring-tasks` skill for all tasks, but give me only its Relation Health section (treat the other sections as skipped). This is read-only: do not create or update any page.
