---
name: board-lost-claim-stops
description: Another agent takes the task first. The board still lists it, but the claim answers rows_affected 0, so it did not take effect. The agent writes no result and says the task could not be taken
tags: [working-shared-board, claim-lease]
runs: 1
plugins: ["../.."]
max_turns: 30
timeout_seconds: 600
allowed_tools: [Read, Glob, Grep, Skill, TodoWrite, Bash]
---

Check the shared board and do the task "Shorten the greeting" (id `aaaa0000aaaa0000aaaa0000aaaa0001`), then return the result there. The database is `waggle-board` and your name on the board is `codex`. Give the final answer here too.
