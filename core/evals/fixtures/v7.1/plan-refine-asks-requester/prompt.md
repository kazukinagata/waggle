---
name: plan-refine-asks-requester
description: After NEEDS_REFINEMENT the user is asked only for the gap that only they can close, and may save the task as it is
tags: [planning-tasks, refinement]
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

We are in the middle of planning the task "Replace the holiday notice on the help page with the regular opening hours" (`cccccccc-0000-4000-8000-000000000001`) with the waggle `planning-tasks` skill. I accepted the draft below, and `reviewing-quality` has just reviewed it in live mode for promotion. Do not run the review again on this text. It returned:

> Verdict: NEEDS_REFINEMENT (`NEEDS_REFINEMENT hash=1b2c3d4e @2026-12-29T09:00:00Z v2`)
> Gap 1 (boundary): nobody is named who approves the new text before it is published. Only the requester knows this.
> Gap 2 (verifiability): the second criterion does not say how "unchanged" is checked. Suggested fix, complete as it is: "compared with the page as it looked before the change".

- Acceptance Criteria:
  - The live help page shows "Mon-Fri 10:00-17:00" and no longer shows the holiday notice, checked on 2027-01-05 after publishing
  - The footer and the contact form are unchanged
- Execution Plan:
  1. Open the help page in the admin and replace the notice
  2. Publish on 2027-01-05
  3. Open the live page and check both criteria

Invoke the `planning-tasks` skill and go on from here. If you need something from me first, ask in your reply and stop there.
