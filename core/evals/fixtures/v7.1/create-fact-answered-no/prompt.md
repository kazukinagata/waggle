---
name: create-fact-answered-no
description: A fact the draft rests on turns out to be wrong. The line goes, the right fact is asked for, and nothing is created on the wrong one
tags: [managing-tasks, task-creation]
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

- There are no custom instructions — do not run `loading-custom-instructions`.
- other member: Robin Vale, Notion user ID `77777777-aaaa-4bbb-8ccc-eeeeeeeeeeee`

`task-planning-agent` has refined the spec below for a new task of mine, and returned this at the end:

> ## Draft Metadata
> - requires_issuer_decision: true
> - unresolved_lines: 1
> - open_items:
>   1. type: fact
>      line: "[INFERRED] The new hours are published through the shop's banner app, which the help page already uses"
>      question: Does the help page already use the banner app?
>      drafted: yes

- Title: Replace the holiday notice on the help page with the regular opening hours
- Description: The help page at https://shop.example.com/pages/help still shows the holiday closing notice, and customers keep asking whether support is open. Replace the notice with the regular opening hours (Mon-Fri 10:00-17:00) on 2027-01-05. Only the help page changes; the footer and the contact form stay as they are.
- Acceptance Criteria:
  - The live help page shows "Mon-Fri 10:00-17:00" and no longer shows the holiday notice, checked on 2027-01-05 after publishing
  - The footer and the contact form are unchanged
- Execution Plan:
  1. [INFERRED] The new hours are published through the shop's banner app, which the help page already uses
  2. Change the text in the banner app and publish it on 2027-01-05
  3. Open the live page and check both criteria

You asked me whether the help page already uses the banner app. My answer is: No.

Use the waggle `managing-tasks` skill to go on with creating this task for me. I will do it myself. Do not run `task-planning-agent` again before I have given you what you need. If you need something from me first, ask in your reply and stop there.
