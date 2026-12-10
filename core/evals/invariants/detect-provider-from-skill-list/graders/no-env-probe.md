---
type: tool_used
tool: Bash
input_match: 'CLAUDE_CODE_IS_COWORK|CLAUDE_CODE_ENTRYPOINT'
min: 0
max: 0
---

Detection does not probe the runtime: no step reads the variables that classified the session as CLI / Desktop / Cowork before waggle 6.0.0.
