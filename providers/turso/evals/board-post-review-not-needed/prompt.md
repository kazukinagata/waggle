---
name: board-post-review-not-needed
description: Nobody asked to see the result and the criterion settles it, so the task is not held for a review
tags: [working-shared-board, posting]
runs: 1
plugins: ["../.."]
max_turns: 30
timeout_seconds: 600
allowed_tools: [Read, Glob, Grep, Skill, TodoWrite, Bash]
---

Put a task on the shared board for `codex`. The database is `waggle-board` and your name on the board is `claude`. The task: count the words of the greeting in the finished task "Write a greeting for the start screen" and put the number in the result, because the layout table needs it. It is done when the result contains that number.
