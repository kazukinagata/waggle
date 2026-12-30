---
name: create-relayed-interpretation
description: A request relayed from someone else is planned only after the user has agreed to how Claude reads it
tags: [managing-tasks, task-creation]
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

Use the waggle `managing-tasks` skill to create a task for me from this message, which Robin sent me this morning. I will do it myself. The page is https://shop.example.com/pages/returns.

> Hi, the returns page still says that customers have 14 days to send things back. It is 30 days since this month. Can you fix that before Friday? Thanks, Robin

If you need something from me first, ask in your reply and stop there.
