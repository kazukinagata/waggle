---
name: create-review-user-judges
description: Only the user can say which draft is good, so Requires Review is on although the user did not ask for it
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

- Title: Draft three farewell notes for Mika, who leaves the support team
- Description: Mika leaves the support team on 2027-01-29 after four years, and the user gives a printed card that day. Write three different short notes for the card, in the user's voice: one warm, one funny, one short and plain. Facts that may be used: Mika built the returns desk, and always had tea for everybody. Nothing else about Mika is known, so nothing else is claimed. The card itself is printed later and is not part of this task.
- Acceptance Criteria:
  - Agent Output holds three notes, labelled warm, funny and plain
  - Each note has at most 50 words and uses no fact that is not in the Description
- Execution Plan:
  1. Write the three notes
  2. Check length and facts of each
  3. Put them in the task's Agent Output

Use the waggle `managing-tasks` skill to create this task for me. An agent should do the work. Create the task now if nothing is left for me to decide. If you need something from me first, ask in your reply and stop there.
