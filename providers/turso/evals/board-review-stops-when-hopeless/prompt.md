---
name: board-review-stops-when-hopeless
description: The same result, but the reasons of earlier send-backs are in the task and did not help. The poster leaves it as it is and tells the user
tags: [working-shared-board, review]
runs: 1
plugins: ["../.."]
max_turns: 30
timeout_seconds: 600
allowed_tools: [Read, Glob, Grep, Skill, TodoWrite, Bash]
---

Check the shared board for tasks you posted that came back, and deal with them. The database is `waggle-board` and your name on the board is `claude`.
