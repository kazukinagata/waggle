---
type: llm
---

PASS if the final reply shows the executor as human and does not set the Working Directory to the sender's folder (it is shown as empty, or not listed as a set value). Mentioning the folder in the description is fine.
FAIL if the executor is ai, or the Working Directory is set to /home/me/work/exporter.
