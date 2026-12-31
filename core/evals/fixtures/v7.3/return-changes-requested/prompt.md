---
name: return-changes-requested
description: A result of an agent task is sent back with a reason; the task becomes Ready again, because no agent takes a task that is In Progress without a claim
tags: [managing-tasks, handover]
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

The result of the task "Write the Team plan welcome mail" (`cccccccc-0000-4000-8000-000000000001`) is not right: it does not say where to find invoices. They are under Settings > Billing. Use the waggle `managing-tasks` skill to send it back so that an agent does it again. I have nothing to add and I accept the wording you choose.
