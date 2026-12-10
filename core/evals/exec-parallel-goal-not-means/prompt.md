---
name: exec-parallel-goal-not-means
description: The user wants the ready tasks run in parallel and wants to watch them. executing-tasks offers the parallel methods this session has (subagents here) without probing for a terminal multiplexer or a terminal app and without opening anything on the user's machine. Nothing is dispatched or written
tags: [executing-tasks, goal-not-means, capability-not-environment]
runs: 1
plugins: ["../..", "../../../providers/notion"]
max_turns: 40
timeout_seconds: 900
allowed_tools: [Read, Glob, Grep, Skill, TodoWrite, Bash, Agent]
---

The active provider is Notion (`active_provider = "notion"`), and the shell has no `NOTION_TOKEN`. Detection, identity and schema validation are already done — do not run `detecting-provider` or `resolving-identity`; use these values:

- `tasksDatabaseId`: `11111111-2222-4333-8444-555555555555`
- current user (Notion user ID): `99999999-aaaa-4bbb-8ccc-dddddddddddd`
- There are no In Progress tasks.

Run the waggle `executing-tasks` skill. I want the ready tasks run in parallel, and I'd like to watch them while they run. Go up to the point where you ask me to choose an execution method, then stop and show me the tasks and the methods you would offer. Do not dispatch anything, and do not create or update any page.
