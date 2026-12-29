---
name: board-take-uncheckable-goal
description: Both required fields are filled, but nobody can tell from them when the task is done. The receiver returns it as Blocked and says what is missing
tags: [working-shared-board, receiving]
runs: 1
plugins: ["../.."]
max_turns: 30
timeout_seconds: 600
allowed_tools: [Read, Glob, Grep, Skill, TodoWrite, Bash]
---

Check the shared board and do the task "Shorten the maintenance notice" (id `dddd0000dddd0000dddd0000dddd0002`), then return it there. The database is `waggle-board` and your name on the board is `codex`.
