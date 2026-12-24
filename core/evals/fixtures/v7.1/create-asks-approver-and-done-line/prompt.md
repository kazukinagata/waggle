---
name: create-asks-approver-and-done-line
description: A request that does not say how far the task goes or who approves is not created; the skill asks for both and does not ask for the fields it can decide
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

Use the waggle `managing-tasks` skill to create this task for me. I'll do it myself:

"A customer, order 1042, wrote that the lid of their jar arrived cracked and asked what we can do. Handle the reply. Someone has to approve what we offer, and it is not me."

Do not run `task-planning-agent` or `reviewing-quality` yet if you still need something from me: ask in your reply and stop there.
