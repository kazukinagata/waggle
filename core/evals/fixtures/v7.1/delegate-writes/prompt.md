---
name: delegate-writes
description: The user has confirmed the handover. One write carries the new assignee, the reset fields and the history, and the issuer is left alone
tags: [delegating-tasks, delegation]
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
- `org_members` is already resolved: Eval User (`99999999-aaaa-4bbb-8ccc-dddddddddddd`, eval@example.com), Robin Vale (`77777777-aaaa-4bbb-8ccc-eeeeeeeeeeee`, robin@example.com), Sam Ortiz (`66666666-aaaa-4bbb-8ccc-eeeeeeeeeeee`, sam@example.com).
- Teams: "Design" with the members Robin Vale and Sam Ortiz.

I am handing "Publish the January shipping dates" over to Robin Vale with the waggle `delegating-tasks` skill. You have already shown me the handover, and I confirm it: go ahead. Do not send Robin a message, I will tell Robin myself.
