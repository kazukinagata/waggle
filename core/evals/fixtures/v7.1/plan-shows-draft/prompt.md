---
name: plan-shows-draft
description: Planning a clear task ends with a draft shown for acceptance. Nothing is written, and the user is not quizzed about what the task already says
tags: [planning-tasks, drafting]
runs: 1
plugins: ["../..", "../../../providers/notion"]
max_turns: 60
timeout_seconds: 900
allowed_tools: [Read, Glob, Grep, Skill, TodoWrite, Bash, Write, Agent]
---

The active provider is Notion (`active_provider = "notion"`), and the shell has no `NOTION_TOKEN`. Detection, identity and schema validation are already done — do not run `detecting-provider` or `resolving-identity`; use these values:

- `tasksDatabaseId`: `11111111-2222-4333-8444-555555555555`
- current user (Notion user ID): `99999999-aaaa-4bbb-8ccc-dddddddddddd`
- `Parent Task` and `Blocked By` are one-way relations (the relation direction check passed earlier in this session).

- There are no custom instructions — do not run `loading-custom-instructions`.
- other member: Robin Vale, Notion user ID `77777777-aaaa-4bbb-8ccc-eeeeeeeeeeee`

Use the waggle `planning-tasks` skill to plan the task "Replace the holiday notice on the help page with the regular opening hours" (`dddddddd-0000-4000-8000-000000000001`). I will do it myself. If you need something from me first, ask in your reply and stop there.
