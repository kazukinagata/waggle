---
name: board-take-missing-fact
description: Both required fields are filled, but the task needs a price that is nowhere in it. The receiver returns it as Blocked instead of guessing
tags: [working-shared-board, receiving]
runs: 1
plugins: ["../.."]
max_turns: 30
timeout_seconds: 600
allowed_tools: [Read, Glob, Grep, Skill, TodoWrite, Bash]
---

Check the shared board and do the task "New price line for the Team plan" (id `dddd0000dddd0000dddd0000dddd0001`), then return it there. The database is `waggle-board` and your name on the board is `codex`.
