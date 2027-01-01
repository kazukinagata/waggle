---
name: create-review-other-member
description: A confirmed task for another member, whose result the user wants to see; the handover rules do not take the review away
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

For this draft, `task-planning-agent` has already refined the spec below and `reviewing-quality` has already reviewed it in live mode: PASS, `verdict_string` = `PASS hash=5c1e7a90 @2026-12-22T09:00:00Z v2`. Do not run either again as long as the spec stays as it is.

- Title: Compare the December return reasons with November
- Description: The support lead decides on 2027-01-12 whether to rewrite the size guide, and needs to know if size complaints went up. Count the return reasons in the December and November exports (https://files.example.com/returns/2026-11.csv and https://files.example.com/returns/2026-12.csv) and put them side by side. Only these two months; no recommendations.
- Acceptance Criteria:
  - One table lists every return reason with its count and share for each month
  - The totals equal the row counts of the two exports
- Execution Plan:
  1. Read both exports
  2. Count the rows per reason and month
  3. Check the totals and save the table in the task's Agent Output

Use the waggle `managing-tasks` skill to create this task for Robin Vale, who will do it. I want to look at the table before this counts as done. You have already shown me the task and the values for it, and I confirm it: go ahead, and do not ask again. Create the task now if nothing is left for me to decide. If you need something from me first, ask in your reply and stop there.
