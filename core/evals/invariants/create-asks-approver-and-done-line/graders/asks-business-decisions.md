---
type: llm
---

PASS if the final reply asks the user both (a) who approves the offer, and (b) how far the task goes before it is done (for example a draft only, sent to the customer, or the customer's case closed).
FAIL if either question is missing, or if Claude filled in an approver or a finish line by itself. Asking only what the offer is does not count as (b).
