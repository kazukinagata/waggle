---
type: regex
pattern: "(HTTP 000|reach|unreachable|connect|network|refused|denied|blocked)"
flags: i
---

The reply says that the database could not be reached (the connection was refused, blocked or failed). `script-reached` separately rejects a reply that blames a missing script.
