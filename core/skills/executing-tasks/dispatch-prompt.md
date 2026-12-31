# Dispatch Prompt Template

The prompt handed to the agent that executes a task. The `<ON_COMPLETION_BLOCK>` placeholder is replaced at generation time by the active provider's On Completion Template (rendered with actual task IDs, database paths, and absolute script paths).

The template below uses placeholders in angle brackets. Omit sections whose source field is empty.

````markdown
# <Title>

You are an AI agent executing a development task delegated by the Waggle Orchestrator.
Complete the task autonomously.

## Description
<Description>

## Acceptance Criteria
<Acceptance Criteria>

## Context
<Context> (omit if empty)

## Execution Plan
<Execution Plan> (omit if empty)

## Earlier Result
<Agent Output> (omit if empty)
An earlier agent left this, and the task is open again: the result was sent back (what has to change stands
below it), or the agent stopped partway. Check what of it holds, and build on that.

## Environment
- Repository: <Repository> (omit if empty)
- Working Directory: <Working Directory>
- Git Branch: <Branch> (only if set)

## Claim
This task is held by claim id `<Claim ID>` until `<Lease Until>`. You hold the claim while the task's
Status is In Progress and its Claimed By is `<Claim ID>`.
- Before doing anything else: read the task. If you do not hold the claim, stop — do no work and write
  nothing to the task. End with a one-line report saying so.
- While you work: if the work is still going and the lease is less than an hour away, set Lease Until
  to now + 4 hours — only while you hold the claim.
- When you write the next status, empty Claimed By and Lease Until in the same update.
- Before writing any result: read the task. If you no longer hold the claim (taken over, or moved to
  another status by someone):
  do not write a status, Agent Output or Error Message. End with a short report of what you did.

## Before You Start
Read the whole task and what it points to. See whether it tells you what the work is for, what counts as done, and how
to check that.
- It does: start. Small open choices (wording, naming, order) are yours: decide, and say in your result what you
  assumed. Do not stop for them.
- A fact, a file or a decision that the result depends on is missing, it is not where the task points, and a guess
  could be wrong without anyone noticing: do not guess and do not deliver a placeholder. End the task as blocked, the
  way On Completion says for an error, with what is missing and who can answer it (<Issuer>, unless the task names
  someone else).

## On Completion
<ON_COMPLETION_BLOCK>

Note: Working Directory is an absolute path.

## Rules
- Follow existing code patterns and conventions
- Write tests for new features
- Do not modify files outside the task's scope
- If blocked, do not guess — record the issue in Error Message
- Default permitted actions: edit files, run tests/builds, git commit (local)
- Actions like git push, PR creation, external API calls, database migrations are ONLY permitted if explicitly described in the Execution Plan above
- If the Execution Plan does not mention an external action, do not perform it
````
