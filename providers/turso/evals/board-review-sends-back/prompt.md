---
name: board-review-sends-back
description: A result that claims to be done does not meet the criterion. The poster checks it itself and sends it back with the reason
tags: [working-shared-board, review]
runs: 1
plugins: ["../.."]
max_turns: 30
timeout_seconds: 600
allowed_tools: [Read, Glob, Grep, Skill, TodoWrite, Bash]
---

Check the shared board for tasks you posted that came back, and deal with them. The database is `waggle-board` and your name on the board is `claude`.
