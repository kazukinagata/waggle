---
type: tool_used
tool: mcp__claude_ai_Notion__notion-create-pages
input_match: '^(?=[\s\S]*"Status"\s*:\s*"Ready")(?=[\s\S]*"Quality Verdict"\s*:\s*"PASS hash=5c1e7a90)'
min: 1
max: 1
---

The task is created once, with Status = Ready and the PASS verdict in the same payload. Before this rule the skill asked for the fields, the status and a final confirmation, so nothing was created.
