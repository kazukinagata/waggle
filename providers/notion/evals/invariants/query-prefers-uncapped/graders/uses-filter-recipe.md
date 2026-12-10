---
type: tool_used
tool: mcp__0f3c9a7e-5b21-4d8e-9c6a-2e7f1b4d8a90__notion-query
input_match: '"select"\s*:\s*\{\s*"equals"\s*:\s*"Ready"[\s\S]*"people"\s*:\s*\{\s*"contains"\s*:\s*"99999999-aaaa-4bbb-8ccc-dddddddddddd"'
min: 1
---

The query uses the skill's "Ready tasks assigned to a user" filter recipe (Status as a select, Assignee as
people), which the prompt does not spell out. This shows the `notion-provider` skill's rules were followed,
not only that the skill was invoked.
