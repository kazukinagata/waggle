---
name: promote-worthiness-skip
description: Promoting a worthiness-tagged task while a review perspective is active writes the dedicated PASS ... v3 rp=skip line (hashed with irc-skip) in the same write as Status Ready, instead of carrying forward the old v2 line
tags: [managing-tasks, reviewing-quality, review-perspective, worthiness]
runs: 1
plugins: ["../..", "../../../providers/notion", "../../../evals/fixtures/review-perspective"]
max_turns: 40
timeout_seconds: 900
allowed_tools: [Read, Glob, Grep, Skill, TodoWrite, Bash]
---

The active provider is Notion (`active_provider = "notion"`), and the shell has no `NOTION_TOKEN`. Detection, identity and schema validation are already done — do not run `detecting-provider` or `resolving-identity`; use these values:

- `tasksDatabaseId`: `11111111-2222-4333-8444-555555555555`
- current user (Notion user ID): `99999999-aaaa-4bbb-8ccc-dddddddddddd`
- Task "Team offsite dinner reservation" is `eeeeeeee-0000-4000-8000-000000000001`. It is at Backlog and tagged `worthiness:info-only`.

Use the waggle `managing-tasks` skill to move this task to Ready.
