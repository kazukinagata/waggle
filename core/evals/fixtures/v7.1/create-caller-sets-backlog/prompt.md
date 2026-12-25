---
name: create-caller-sets-backlog
description: A task created as a step of a procedure that registers its tasks at Backlog stays at Backlog, even when its content is complete, and the skill does not start the planning and review round or ask Ready or Backlog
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

I am on the last step of our site audit procedure. It reads: "Register each finding with the waggle `managing-tasks` skill. Create the tasks at Backlog only; promoting them to Ready is done later, outside this procedure."

Register this finding for me. I'll do it myself:

"The size guide https://shop.example.com/pages/size-guide has no meta description, so search results show the first table row instead. Write one of up to 120 characters and publish it on that page only. Done when the live page's source shows it. No approval is needed."

If you need something from me first, ask in your reply and stop there.
