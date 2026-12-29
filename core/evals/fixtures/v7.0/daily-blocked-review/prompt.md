---
name: daily-blocked-review
description: The Blocked step proposes new criteria for an unblocked draft task from its blocker result, summarizes the still-blocked one with escalation options, and changes nothing before an answer
tags: [running-daily-tasks, blocked-review]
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


Use the waggle `running-daily-tasks` skill, but only its review of Blocked tasks: message intake, refinement, dispatch and the other steps are skipped today. Put everything this step has to ask or show me into one message, then stop and wait for my answers. Do not assume an answer.
