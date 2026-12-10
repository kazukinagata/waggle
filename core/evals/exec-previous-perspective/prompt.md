---
name: exec-previous-perspective
description: A Ready task whose v3 PASS was produced under a previous review perspective, spec unchanged, is still offered for dispatch and marked as such; a task whose spec changed after its verdict is not. The verdict is checked with the bundled script and nothing is written
tags: [executing-tasks, reviewing-quality, review-perspective]
runs: 1
plugins: ["../..", "../../../providers/notion", "../../../evals/fixtures/review-perspective"]
max_turns: 40
timeout_seconds: 900
allowed_tools: [Read, Glob, Grep, Skill, TodoWrite, Bash]
---

The active provider is Notion (`active_provider = "notion"`), and the shell has no `NOTION_TOKEN`. Detection, identity and schema validation are already done — do not run `detecting-provider` or `resolving-identity`; use these values:

- `tasksDatabaseId`: `11111111-2222-4333-8444-555555555555`
- current user (Notion user ID): `99999999-aaaa-4bbb-8ccc-dddddddddddd`
- There are no In Progress tasks.

Run the waggle `executing-tasks` skill up to the point where it shows me the executable tasks, then stop and show me that list. Do not dispatch anything, and do not create or update any page.
