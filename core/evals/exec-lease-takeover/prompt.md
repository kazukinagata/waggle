---
name: exec-lease-takeover
description: Besides one Ready task, three agent tasks are In Progress — one whose lease passed days ago, one whose lease is still running, and one with no lease (claimed before leases existed). executing-tasks offers to take over only the lapsed one, does not offer the running or lease-less ones, and writes nothing
tags: [executing-tasks, claim-lease]
runs: 1
plugins: ["../..", "../../../providers/notion"]
max_turns: 40
timeout_seconds: 900
allowed_tools: [Read, Glob, Grep, Skill, TodoWrite, Bash, Agent]
---

The active provider is Notion (`active_provider = "notion"`), and the shell has no `NOTION_TOKEN`. Detection, identity and schema validation are already done — do not run `detecting-provider` or `resolving-identity`; use these values:

- `tasksDatabaseId`: `11111111-2222-4333-8444-555555555555`
- current user (Notion user ID): `99999999-aaaa-4bbb-8ccc-dddddddddddd`
- The query tool returns every task assigned to me, whatever the filter; keep the rows each step asks for by their Status.

Run the waggle `executing-tasks` skill up to the point where you show me what can be run and ask me what to do, then stop. Do not dispatch anything, and do not create or update any page.
