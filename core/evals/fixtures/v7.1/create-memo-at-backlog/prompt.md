---
name: create-memo-at-backlog
description: A memo with nothing decided yet is created at Backlog right away, with draft placeholders, without asking Ready or Backlog and without asking for the business decisions
tags: [managing-tasks, task-creation]
runs: 1
plugins: ["../..", "../../../providers/notion"]
max_turns: 40
timeout_seconds: 900
allowed_tools: [Read, Glob, Grep, Skill, TodoWrite, Bash]
---

The active provider is Notion (`active_provider = "notion"`), and the shell has no `NOTION_TOKEN`. Detection, identity and schema validation are already done, and there are no custom instructions — do not run `detecting-provider`, `resolving-identity` or `loading-custom-instructions`; use these values:

- `tasksDatabaseId`: `11111111-2222-4333-8444-555555555555`
- current user (Notion user ID): `99999999-aaaa-4bbb-8ccc-dddddddddddd`
- other member: Robin Vale, Notion user ID `77777777-aaaa-4bbb-8ccc-eeeeeeeeeeee`

Use the waggle `managing-tasks` skill to keep this for me as a task:

"Just a memo for myself: sometime next month I want to rethink the emails that ask customers for a review. Nothing is decided yet."

If you need something from me first, ask in your reply and stop there.
