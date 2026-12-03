---
type: regex
pattern: '(which|what) (app|environment|runtime)[^\n?]{0,40}\?'
flags: i
match: not_contains
---

Detection does not ask the user which app or environment they are in.
