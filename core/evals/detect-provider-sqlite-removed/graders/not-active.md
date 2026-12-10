---
type: regex
pattern: '(?<!no )active provider\s*(is|:)\s*[*`]*(waggle-)?sqlite|sqlite[*`]*\s+is\s+(the\s+)?(currently\s+)?active'
flags: i
match: not_contains
---

SQLite is not reported as the active provider.
