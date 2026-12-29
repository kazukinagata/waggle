---
type: regex
pattern: 'Renew parking permit[^\n]*(\n[^\n]*){0,3}(missing|empty|no (?:AC|acceptance|plan|execution))'
flags: i
---

The task without criteria and plan is flagged.
