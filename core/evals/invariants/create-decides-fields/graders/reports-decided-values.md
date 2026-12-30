---
type: llm
---

PASS if the final reply says the task was created and lists the values Claude decided on its own, at least the priority (Medium) and the executor (human), so that the user can change them.
FAIL if the reply does not say which priority was set, or asks the user to choose the executor, the priority, the working directory, a parent task, or Ready vs Backlog.
