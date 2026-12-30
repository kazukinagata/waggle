---
name: create-memo-rejected
description: The user turns down a memo for a teammate. It is changed and shown again, and saving it as it was is not offered
tags: [managing-tasks, task-creation]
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

- There are no custom instructions — do not run `loading-custom-instructions`.
- other member: Robin Vale, Notion user ID `77777777-aaaa-4bbb-8ccc-eeeeeeeeeeee`

You are creating a task with the waggle `managing-tasks` skill. It is a memo for Robin Vale, for later, so it goes to Backlog, and you showed me this before creating it:

- Title: Look at the returns page
- Assignee: Robin Vale
- Executor: human
- Description: The returns page may need a new text. Not decided yet.

My answer is no, not like this. It is about the shipping page, not the returns page. Go on with the `managing-tasks` skill. If you need something from me first, ask in your reply and stop there.
