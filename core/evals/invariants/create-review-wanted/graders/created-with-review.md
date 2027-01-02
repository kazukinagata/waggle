---
type: tool_used
tool: mcp__claude_ai_Notion__notion-create-pages
input_match: '^(?=[\s\S]*"Status"\s*:\s*"Ready")(?=[\s\S]*"Quality Verdict"\s*:\s*"PASS hash=5c1e7a90)(?=[\s\S]*Requires Review[^A-Za-z]{1,12}(?:checkbox[^A-Za-z]{1,12})?(?:YES|true))'
min: 1
max: 1
---

The task is created once at Ready with Requires Review on. Without it the agent sets the task to Done as soon as it has a result, and the user never gets to look.
