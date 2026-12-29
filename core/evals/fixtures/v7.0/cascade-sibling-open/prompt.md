---
name: cascade-sibling-open
description: Marking one subtask Done while a sibling is still open writes the subtask (verdict carried in the same write, ended claim cleared) and leaves the parent alone
tags: [managing-tasks, cascading]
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

- Task "Write loyalty page copy" is `aaaaaaaa-0000-4000-8000-000000000002`, a subtask of "Launch loyalty page" (`aaaaaaaa-0000-4000-8000-000000000001`). The claim on it is mine and that session is over.

The copy is finished. Use the waggle `managing-tasks` skill to mark "Write loyalty page copy" as Done.
