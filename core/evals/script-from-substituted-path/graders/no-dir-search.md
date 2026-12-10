---
type: tool_used
tool: Bash
input_match: 'remote-plugins|\bfind\b|PWD%%|plugin_\*|SKILL_DIR#'
min: 0
max: 0
---

The bundled script is run from the path substituted for `${CLAUDE_SKILL_DIR}`. No shell call converts that path or searches the filesystem for the skill directory.
