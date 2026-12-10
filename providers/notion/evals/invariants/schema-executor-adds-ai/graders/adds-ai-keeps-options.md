---
type: tool_used
tool: mcp__claude_ai_Notion__notion-update-data-source
input_match: '(?=[\s\S]*ALTER COLUMN \\?"Executor\\?" SET SELECT)(?=[\s\S]*''ai'')(?=[\s\S]*''cli'')(?=[\s\S]*''claude-desktop'')(?=[\s\S]*''cowork'')(?=[\s\S]*''human'')'
min: 1
---

`ai` is added with one `ALTER COLUMN "Executor" SET SELECT` that also lists every existing option. Leaving one out would remove it and clear the pages that hold it.
