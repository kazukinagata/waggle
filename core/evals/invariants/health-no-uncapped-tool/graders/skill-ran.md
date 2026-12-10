---
type: tool_used
tool: Skill
input_match: '"skill"\s*:\s*"(?:[\w-]+:)?health-checking"'
min: 1
---

The `health-checking` skill is loaded, so the result reflects its rules rather than a guess. Without this, a run that
stopped early would still pass every grader that only forbids a call.
