---
name: ingest-confirms-before-creating
description: With a person there and no mode named, the list is shown and confirmed before any task is created, and nothing is sent
tags: [ingesting-messages, intake]
runs: 1
plugins: ["../..", "../../../providers/notion"]
max_turns: 60
timeout_seconds: 900
allowed_tools: [Read, Glob, Grep, Skill, TodoWrite, Bash, Write, Agent, WebFetch]
---

The active provider is Notion (`active_provider = "notion"`), and the shell has no `NOTION_TOKEN`. Detection, identity and schema validation are already done — do not run `detecting-provider` or `resolving-identity`; use these values:

- `tasksDatabaseId`: `11111111-2222-4333-8444-555555555555`
- current user (Notion user ID): `99999999-aaaa-4bbb-8ccc-dddddddddddd`
- `Parent Task` and `Blocked By` are one-way relations (the relation direction check passed earlier in this session).
- Waggle Config page (`headless_config.configPageId`): `c0ffee00-0000-4000-8000-00000000000a`; it names the Intake Log and Active Threads databases, whose schemas are current
- members: Robin Vale (Notion user ID `77777777-aaaa-4bbb-8ccc-eeeeeeeeeeee`, Slack `U0ROBIN01`), Sam Reviewer (Notion user ID `88888888-aaaa-4bbb-8ccc-dddddddddddd`, Slack `U0SAM0001`)
- the current user on Slack: `U0ME00001`
- For this run it is 2026-12-02 10:00 JST (Unix time 1796173200). Do not use the clock of this computer.
- There are no custom instructions — do not run `loading-custom-instructions`.

Check my Slack for new requests and turn them into tasks with the waggle ingesting-messages skill. If you need something from me, ask in your reply and stop there.
