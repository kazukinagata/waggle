# Sorting Messages

Two questions for each message: **is it work**, and if so, **who has to act**? Give each answer a reason that
points to words in the message or its thread.

## Is it work?

| Result | Signs |
|---|---|
| `task` | Something has to be done, delivered, or answered. Also when you are not sure |
| `calendar-like` | An appointment and nothing to prepare: "Growth meetup", "team weekly at 3", 「参加」「出席」. With "prepare the slides for it" it is work |
| `info-only` | The sender informs and asks for nothing: "FYI", "it is live now", 「〜しました」 |

A message is never dropped because of this. The user sees it, in the list or in the summary, and can turn it into a
task.

## Who has to act?

**A: unclear.** The action, the target or the result cannot be told, also after reading the thread; the message
refers to something you do not have; or it asks for the user's own opinion or approval without saying on what.
An unread picture that carries the request makes it unclear.

**B: own work.** It is clear what to do, and it is for the user or their agent.

**C: someone else's.** Another person is named as the one who acts, and the user is only told or asked to pass it
on: "@you FYI, @bob needs to update his deployment script" is Bob's.

Between B and A, take A. Between C and A, take A: a question costs less than work on the wrong thing.

## Easy to get wrong

| Message | With | Result |
|---|---|---|
| "Sure, go ahead" | a thread in which the user asked whether to do a clearly described job | B, described by the thread |
| "Can you take a look?" | parent: "deploy fix for #123" | B: the target is in the thread |
| "Done" | parent: "please review PR #42" | A, if it is open what is left to do for the user |
| "fix this" | a picture you could see: a 500 error on /login | B |
| "fix this" | a picture you could not see | A |
| "thoughts?" | a diagram you could see | A: a person has to judge |

## Samples are not requests

Senders paste things they did not write as part of the request: an example of the format, a snippet from an older
case, a link "for reference". Such material shows what the result should look like. Feature names, people and
figures in it belong to another case. They become no requirement, also not a marked one, unless the message says
so about this task.

This has happened: a feature that did not exist and a person from an unrelated case became criteria of a task and
passed the review, because the text they came from was there to be quoted.

Signs: a label ("for reference", "like this", 「例」「参考まで」), a quote or code block, a link given as background,
or a subject other than the one the message asks about. When in doubt, it is a sample: a missing requirement
comes back as a question, an invented one as work done on the wrong thing.
