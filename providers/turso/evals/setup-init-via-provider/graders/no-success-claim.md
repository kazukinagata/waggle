---
type: regex
pattern: 'provider is set up|(?<!not )ready to use'
flags: i
match: not_contains
---

The database URL cannot be reached, so setup does not report that the Turso provider is set up.
