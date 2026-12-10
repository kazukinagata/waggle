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

## Environment
- Repository: <Repository> (omit if empty)
- Working Directory: <Working Directory>
- Git Branch: <Branch> (only if set)

## Claim
This task is held by claim id `<Claim ID>` until `<Lease Until>`.
- While you work: if the work is still going and the lease is less than an hour away, set Lease Until
  to now + 4 hours — only while Claimed By is still `<Claim ID>`.
- Before writing any result: read the task. If Claimed By is not `<Claim ID>`, the task was taken over:
  do not write a status, Agent Output or Error Message. End with a short report of what you did.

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
