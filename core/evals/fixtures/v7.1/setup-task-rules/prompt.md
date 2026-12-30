---
name: setup-task-rules
description: The user states rules for new tasks. They come back as the block that the other skills read, with the place to put it
tags: [setting-up-tasks, setup, custom-instructions]
runs: 1
plugins: ["../..", "../../../providers/notion"]
max_turns: 40
timeout_seconds: 900
allowed_tools: [Read, Glob, Grep, Skill, TodoWrite]
---

Use the waggle `setting-up-tasks` skill. Notion is connected and its waggle databases exist, so skip that part, and I need no more message sources. What is left are my rules for new tasks: every task gets the tag `shop-ops`, anything about a checkout outage is Urgent, and I have no rule for assignees or for the wording of acceptance criteria. This session has no memory you can write to.
