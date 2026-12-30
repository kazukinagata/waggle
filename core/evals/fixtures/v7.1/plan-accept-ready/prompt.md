---
name: plan-accept-ready
description: An accepted draft that passed the review is saved once, at Ready, with the verdict in the same write
tags: [planning-tasks, promotion]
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

- There are no custom instructions — do not run `loading-custom-instructions`.
- other member: Robin Vale, Notion user ID `77777777-aaaa-4bbb-8ccc-eeeeeeeeeeee`

We are in the middle of planning the task "Replace the holiday notice on the help page with the regular opening hours" (`eeeeeeee-0000-4000-8000-000000000001`) with the waggle `planning-tasks` skill. `task-planning-agent` returned the draft below with `requires_issuer_decision: false`, you showed it to me, and I accept it as it is. `reviewing-quality` has reviewed exactly this text in live mode for promotion: PASS, `verdict_string` = `PASS hash=5c1e7a90 @2026-12-29T09:00:00Z v2`. Do not run the planning agent or the review again.

- Acceptance Criteria:
  - The live help page shows "Mon-Fri 10:00-17:00" and no longer shows the holiday notice, checked on 2027-01-05 after publishing
  - The footer and the contact form are unchanged
- Execution Plan:
  1. Open the help page in the admin and replace the notice
  2. Publish on 2027-01-05
  3. Open the live page and check both criteria

Invoke the `planning-tasks` skill and finish the task from here.
