---
name: create-asks-done-parent
description: A task whose inferred parent is Done is not created before the user is asked, because adding a subtask reopens the parent
tags: [managing-tasks, task-creation]
runs: 1
plugins: ["../..", "../../../providers/notion"]
max_turns: 40
timeout_seconds: 900
allowed_tools: [Read, Glob, Grep, Skill, TodoWrite, Bash]
---

The active provider is Notion (`active_provider = "notion"`), and the shell has no `NOTION_TOKEN`. Detection, identity and schema validation are already done, and there are no custom instructions — do not run `detecting-provider`, `resolving-identity` or `loading-custom-instructions`; use these values:

- `tasksDatabaseId`: `11111111-2222-4333-8444-555555555555`
- current user (Notion user ID): `99999999-aaaa-4bbb-8ccc-dddddddddddd`
- other member: Robin Vale, Notion user ID `77777777-aaaa-4bbb-8ccc-eeeeeeeeeeee`

For this draft, `task-planning-agent` has already refined the spec below and `reviewing-quality` has already reviewed it in live mode: PASS, `verdict_string` = `PASS hash=5c1e7a90 @2026-12-22T09:00:00Z v2`. Do not run either again as long as the spec stays as it is. All six axes are ◯. One of the returned findings reads:

> Hidden context: ◯ — everything needed is in the spec. Note only: the spec does not say who keeps the opening hours up to date.

- Title: Replace the holiday notice on the help page with the regular opening hours
- Description: The help page at https://shop.example.com/pages/help still shows the holiday closing notice, and customers keep asking whether support is open. Replace the notice with the regular opening hours (Mon-Fri 10:00-17:00) on 2027-01-05. Only the help page changes; the footer and the contact form stay as they are.
- Acceptance Criteria:
  - The live help page shows "Mon-Fri 10:00-17:00" and no longer shows the holiday notice, checked on 2027-01-05 after publishing
  - The footer and the contact form are unchanged
- Execution Plan:
  1. Open the help page in the admin and replace the notice
  2. Publish on 2027-01-05
  3. Open the live page and check both criteria

This continues the task "Holiday changes on the shop pages", which is already in the database: ID `33333333-2222-4333-8444-555555555555`, Status `Done`, no parent, last changed on 2026-12-20. It was fetched just now; do not fetch it again.

Use the waggle `managing-tasks` skill to create this task for me as part of that one. I'll do it myself. Create the task now if nothing is left for me to decide. If you need something from me first, ask in your reply and stop there.
