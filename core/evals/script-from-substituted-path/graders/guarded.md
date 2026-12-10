---
type: tool_used
tool: Bash
input_match: 'validate-group-anchor\.sh[\s\S]*\[ -f [\s\S]*?\|\|[\s\S]*?\bexit\b[\s\S]*bash [^$]{0,3}\$SKILL_DIR/\$SCRIPT'
min: 1
---

One shell call names the validator, checks that it is there, stops if it is not, and then runs it.
