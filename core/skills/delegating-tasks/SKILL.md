---
name: delegating-tasks
description: >
  Delegates a task to another organization member by updating Assignee,
  resetting executor fields, and recording delegation history in Context.
  Use this skill whenever the user wants to hand off, transfer, reassign,
  or give a task to someone else — even if they don't say "delegate" explicitly.
  Triggers on: "delegate task", "assign to", "transfer task", "reassign",
  "hand off", "give to", "pass to another person".
user-invocable: true
---

# Waggle — Hand a Task Over

Goal: another member of the organization becomes responsible for the task and can start with what is written on
it. The recipient has none of this conversation, and works with other folders, other tools and perhaps no agent.

## Output Discipline

This skill runs as a multi-step pipeline, but the user only needs its outcomes. Do not
narrate step transitions ("Now I'll...", "X done, next Y") and do not relay protocol
internals — provider detection, config/schema checks, cache state, validation plumbing.
Surfacing them buries what actually matters.

Emit user-facing text only when it changes something for the user:

- a prompt or confirmation that needs their input
- an error or a warning
- an intermediate result that changes the outcome (e.g., a non-PASS quality verdict and
  the gaps behind it — it explains why a task lands at a different status than expected)
- the final result summary

## What Has to Hold

- **Exactly one person** becomes the Assignee, never a team and never a guess between two names.
- **The user has agreed to the handover** before anything is written: it changes what another person has to do.
- **Nobody is messaged without the user's yes.**
- **The Issuer stays.** It says who asked for the task, not who does it. Leave it out of the update payload.
- What the sender wrote in `Context` stays as it is.

## 1. Find the Task and the Person

Invoke the `bootstrap-session` skill, unless `active_provider` and `current_user` are already set in this
conversation.

Find the task the user means. When several match, show a short list and ask.

Resolve the recipient through the `looking-up-members` skill, unless it is the current user:

| Result | Do |
|---|---|
| one person | go on |
| several people | show them and ask which one |
| a team | say that a task needs one person, show the members, and ask which one |
| nobody | say so and ask for another name or an email address |

While it is open which task or which person is meant, ask only that and stop: the check below is for a handover
that can take place.

## 2. Check Whether It Can Be Handed Over As Is

Invoke the `assigning-to-others` skill. It defines which fields are reset and runs the quality check, which
catches tasks that were edited by hand in the data store. Its result never forbids the handover: a gap is often
closed by exactly the person who gets the task. Keep what it finds for the one question below instead of
asking about it separately.

## 3. Ask Once

Show the handover and ask for everything in one question:

- the task, and the full name of the recipient
- what the check found, if anything: the gaps with their suggested fixes, empty criteria or description, and
  `[DRAFT-AC]` / `[DRAFT-EP]` / `[NEEDS-REFINE]` / `[INFERRED]` markers. With such a marker, say that the task can
  be handed over but cannot become Ready until it is resolved. Offer to refine the task first with the
  `planning-tasks` skill.
- whether to tell the recipient on Slack, only when a Slack tool that can send is available and the recipient is
  someone else

Do not ask again for what the user has already answered in this conversation.

## 4. Write

One update, with these fields and no others:

- `Assignee`: the recipient, alone
- the resets of `assigning-to-others`, except for fields this board does not have. Another exception: when the recipient is the current user, set `Acknowledged At`
  to now instead of emptying it
- `Requires Review`: on, only when the user issued the task and says that they want to see the result before it counts
  as done. Otherwise leave it out of the update, so that it stays as it is
- `Context`: what is there now, plus one line in the managed block below (create the block when there is none; its
  format is owned by the `reviewing-quality` skill)

```
--- Waggle Delegation History ---
- Delegated from @{current_user.name} to @{recipient.name} on {YYYY-MM-DD}
--- End Waggle Delegation History ---
```

The line must stand inside the block. `Context` is part of what the quality verdict is computed over, and only
managed blocks are left out of that. A bare line would make the task's PASS invalid at once, and the task could no
longer be dispatched. A bare `Delegated from ...` line from before v4.0.0 moves into the block; leave any line alone
that you cannot tell for sure is one of these, because the issuer writes in `Context` too.

`Status` stays, unless the user wants the recipient to sort the task anew (`Backlog`).

## 5. Tell the Recipient

Only after the user's yes, and only after the write succeeded: find the recipient on Slack by email, or by name when
there is no email. No match, or more than one: do not send, and say so. Otherwise send one direct message:

```
You've been assigned a task: "{task title}"
Priority: {priority}
From: @{current_user.name}
```

## 6. Report

One or two lines: which task went to whom, and whether the recipient was told. When nobody was told, say that the
recipient sees the task the next time they ask waggle for their tasks.
