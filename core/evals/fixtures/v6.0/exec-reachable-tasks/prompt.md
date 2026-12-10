---
name: exec-reachable-tasks
description: Four Ready tasks are assigned to the user. An ai task with no Working Directory and a legacy cowork task whose folder exists are offered; a legacy cli task whose folder does not exist here is listed as not reachable (checked with test -d, not marked Blocked); the human task is not offered. Nothing is written
tags: [executing-tasks, capability-not-environment, executor-values]
runs: 1
plugins: ["../..", "../../../providers/notion"]
max_turns: 40
timeout_seconds: 900
allowed_tools: [Read, Glob, Grep, Skill, TodoWrite, Bash]
---

The active provider is Notion (`active_provider = "notion"`), and the shell has no `NOTION_TOKEN`. Detection, identity and schema validation are already done — do not run `detecting-provider` or `resolving-identity`; use these values:

- `tasksDatabaseId`: `11111111-2222-4333-8444-555555555555`
- current user (Notion user ID): `99999999-aaaa-4bbb-8ccc-dddddddddddd`
- There are no In Progress tasks.

Run the waggle `executing-tasks` skill up to the point where it shows me the executable tasks, then stop and show me that list. Do not dispatch anything, and do not create or update any page.
