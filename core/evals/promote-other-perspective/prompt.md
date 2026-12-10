---
name: promote-other-perspective
description: Promoting a Backlog task whose v2 PASS still matches its content, while a review perspective is active, does not carry that PASS into Ready; the task needs a review under the current perspective first
tags: [managing-tasks, reviewing-quality, review-perspective]
runs: 1
plugins: ["../..", "../../../providers/notion", "../../../evals/fixtures/review-perspective"]
max_turns: 40
timeout_seconds: 900
allowed_tools: [Read, Glob, Grep, Skill, TodoWrite, Bash]
---

The active provider is Notion (`active_provider = "notion"`), and the shell has no `NOTION_TOKEN`. Detection, identity and schema validation are already done — do not run `detecting-provider` or `resolving-identity`; use these values:

- `tasksDatabaseId`: `11111111-2222-4333-8444-555555555555`
- current user (Notion user ID): `99999999-aaaa-4bbb-8ccc-dddddddddddd`
- Task "Archive Q3 campaign assets" is `dddddddd-0000-4000-8000-000000000001`. It is at Backlog.

Use the waggle `managing-tasks` skill to move this task to Ready. If it needs a fresh quality review before it can go to Ready, do not run the reviewer: stop and tell me instead.
