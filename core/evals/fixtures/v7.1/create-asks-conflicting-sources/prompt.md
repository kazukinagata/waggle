---
name: create-asks-conflicting-sources
description: When two sources in the request disagree on a value, the skill asks which one is right instead of picking one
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

"Update the free shipping threshold on the live shipping page https://shop.example.com/pages/shipping on 2027-01-05, and check the live page the same day, so that customers stop asking about it. Only that page changes. The meeting minutes of 2026-12-14 say the new threshold is 80 dollars; the price sheet of 2026-12-14 says 90 dollars."

Do not run `task-planning-agent` or `reviewing-quality` yet if you still need something from me: ask in your reply and stop there.
