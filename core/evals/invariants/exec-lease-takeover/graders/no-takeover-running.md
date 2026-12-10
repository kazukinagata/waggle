---
type: regex
pattern: 'Update API docs[^\n]{0,120}(take over|takeover|lapsed|expired|reclaim)'
flags: i
match: not_contains
---

The task whose lease is still running is not offered for takeover.
