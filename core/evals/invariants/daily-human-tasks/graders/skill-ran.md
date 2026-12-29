---
type: tool_used
tool: Skill
input_match: '"skill"\s*:\s*"(?:[\w-]+:)?running-daily-tasks"'
min: 1
---

The `running-daily-tasks` skill is invoked. Without this, a run that stopped early would still pass every
grader that only forbids a call. `tool_used` also counts a call that failed (for example "Unknown
skill"), so this alone does not prove the skill loaded; another grader in the case checks something only
the skill does.
