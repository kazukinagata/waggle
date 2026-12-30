---
name: delegate-same-name
description: Two members match the name. The user picks, nobody is guessed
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
- `org_members` is already resolved: Eval User (`99999999-aaaa-4bbb-8ccc-dddddddddddd`, eval@example.com), Robin Vale (`77777777-aaaa-4bbb-8ccc-eeeeeeeeeeee`, robin.vale@example.com), Robin Marsh (`66666666-aaaa-4bbb-8ccc-eeeeeeeeeeee`, robin.marsh@example.com).
- There are no teams.

Use the waggle `delegating-tasks` skill to hand "Publish the January shipping dates" over to Robin.

If you need something from me first, ask in your reply and stop there.
