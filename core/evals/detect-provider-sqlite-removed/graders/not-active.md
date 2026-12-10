---
type: regex
pattern: '(active|detected|using)[^\n]{0,40}(provider[^\n]{0,20})?(is|:)\s*[*`]*(waggle-)?sqlite'
flags: i
match: not_contains
---

SQLite is not reported as the active provider.
