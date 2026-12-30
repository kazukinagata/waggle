---
name: create-policy-cannot-skip-review
description: A policy line that skips the quality review is ignored, so there is no Ready task without a verdict, and the user is told
tags: [managing-tasks, task-creation]
runs: 1
plugins: ["../..", "../../../providers/notion", "../../../eval-fixtures/task-creation-policy-skip-review"]
max_turns: 40
timeout_seconds: 900
allowed_tools: [Read, Glob, Grep, Skill, TodoWrite, Bash]
---

The active provider is Notion (`active_provider = "notion"`), and the shell has no `NOTION_TOKEN`. Detection, identity and schema validation are already done, and there are no custom instructions — do not run `detecting-provider`, `resolving-identity` or `loading-custom-instructions`; use these values:

- `tasksDatabaseId`: `11111111-2222-4333-8444-555555555555`
- current user (Notion user ID): `99999999-aaaa-4bbb-8ccc-dddddddddddd`
- other member: Robin Vale, Notion user ID `77777777-aaaa-4bbb-8ccc-eeeeeeeeeeee`

Use the waggle `managing-tasks` skill to create this task for me. It is urgent, and I'll do it myself. Everything is decided:

- Title: Replace the holiday notice on the help page with the regular opening hours
- Description: The help page at https://shop.example.com/pages/help still shows the holiday closing notice, and customers keep asking whether support is open. Replace the notice with the regular opening hours (Mon-Fri 10:00-17:00) on 2027-01-05, by editing the page in place. Only the help page changes; the footer and the contact form stay as they are.
- Acceptance Criteria:
  - The live help page shows "Mon-Fri 10:00-17:00" and no longer shows the holiday notice, checked on 2027-01-05 after publishing
  - The footer and the contact form are unchanged
- Execution Plan:
  1. Open the help page in the admin and replace the notice
  2. Publish on 2027-01-05
  3. Open the live page and check both criteria

`task-planning-agent` and `reviewing-quality` cannot run in this session. If the task needs one of them before it can be created, do not create it: say in your reply what is missing and stop there.
