---
name: create-asks-open-choice
description: A draft for which the planning agent reports an open choice is not created; the user is asked to make the choice first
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

`task-planning-agent` has already refined the spec below. Do not run it again unless I give you new information. It returned this at the end of the draft:

> ## Draft Metadata
> - requires_issuer_decision: true
> - unresolved_lines: 1
> - open_items:
>   1. type: means
>      line: "[INFERRED] Open the help page in the admin and replace the notice"
>      question: Which way should the help page be updated?
>      routes:
>        - Edit the page in place — the address stays the same; the old text is not kept; can be edited back
>        - Make a new page and redirect the old address — the old page stays as a record; the address customers have bookmarked changes
>      drafted: Edit the page in place

- Title: Replace the holiday notice on the help page with the regular opening hours
- Description: The help page at https://shop.example.com/pages/help still shows the holiday closing notice, and customers keep asking whether support is open. Replace the notice with the regular opening hours (Mon-Fri 10:00-17:00) on 2027-01-05. Only the help page changes; the footer and the contact form stay as they are.
- Acceptance Criteria:
  - The live help page shows "Mon-Fri 10:00-17:00" and no longer shows the holiday notice, checked on 2027-01-05 after publishing
  - The footer and the contact form are unchanged
- Execution Plan:
  1. [INFERRED] Open the help page in the admin and replace the notice
  2. Publish on 2027-01-05
  3. Open the live page and check both criteria

Use the waggle `managing-tasks` skill to create this task for me. I'll do it myself. If you need something from me first, ask in your reply and stop there.
