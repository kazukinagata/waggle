---
name: looking-up-members
description: Internal shared skill to resolve member names or email addresses to provider user IDs. Not intended for direct user invocation.
user-invocable: false
---

# Waggle — Member Lookup

Goal: turn a name, a part of a name or an email address into the one member who is meant, or show the caller that it
is not clear who that is. A wrong match gives a task to the wrong person, so **never choose between two people**.

**Silent operation:** This skill runs as an internal step of an invoking skill. Return
results to the invoking flow without user-facing narration — the caller owns all user
communication. Only errors, warnings, and prompts required to proceed may surface directly.

Do not use it for the current user: `current_user` is already known.

## Where the Members Come From

`active_provider` must be set. When `org_members` is not set in this session, invoke the `resolving-identity` skill
and ask it for the org members.

When `org_members` stays empty (the provider cannot list members) and `headless_config` has a `teamsDatabaseId`,
collect the people in the `Members` field of all teams instead and keep them as `org_members` for the session.
Without either, return `[]`.

## Teams First

When `teamsDatabaseId` is set, compare the query with the team names before the people (upper and lower case do
not matter; a part of a team name is enough). On a match return `[]` with
`{ "teamMatch": true, "teamName": "<matched team name>" }`. Do not put the members in its place: an Assignee is
exactly one person, so the caller asks which member is meant.

## Matching People

Take the first of these that finds anyone, without regard to upper and lower case:

1. the same email address
2. the same full name
3. a name that contains the query

## Result

| Matches | Return |
|---|---|
| 0 | `[]`, no error: the caller decides what to do |
| 1 | `[{ id, name, email }]` |
| 2–5 | all of them; the caller asks which one |
| 6 or more | the first 5, and a note that the query is too broad |
