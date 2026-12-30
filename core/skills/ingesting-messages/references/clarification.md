# Asking Back on Slack

A short question in the thread, where the sender is already talking, often settles an unclear request within
minutes. It is also a message to another person in the user's name. So it is sent only when it helps, only once,
and only as the user approved it.

## When a reply is possible

All of these must hold. Otherwise the message takes the `[Hearing]` path in `task-creation-templates.md`.

1. The run is in `interactive` mode (see "Mode" in `SKILL.md`).
2. The messaging tool is Slack and has `slack_send_message`. Teams and Discord are not supported yet.
3. The message can be replied to: it has a `channel_id` and a `ts`. The thread root is its `thread_ts`, or its own
   `ts` when it has none.
4. The sender is a person. Bots (`bot_id`, `subtype: bot_message`, a name like `...-bot` or `Notifications`) do
   not read replies.
5. Nothing was asked in this thread in the last 24 hours: look at `Clarification Sent At` of its Active Threads
   record. If something was, leave the message alone: no second question and no task, since the user already
   waits for the answer.

## What to ask

Three things have to be clear before work can start:

| | Clear | Not clear |
|---|---|---|
| **Action** | "fix", "write", 「修正する」 | "take a look", "deal with this", 「対応して」 |
| **Target** | a file, a URL, a named page or shop | "the thing", "that issue", 「例のページ」 |
| **Done** | "loads in under 2 seconds", "same as the mockup" | "nicely", "should work", 「いい感じに」 |

Judge the meaning in context, not the words: "Fix the thing" has a verb and still says nothing.

- Nothing is missing: it was not unclear after all. Sort it as own work.
- One or two are missing: draft that many questions.
- All three are missing: offer the reply and the `[Hearing]` task side by side, and say that a conversation is
  often better here than a list of questions.

Write in the language the sender wrote in. If that cannot be told (only a code block), use `defaultLanguage` of the
Config page, otherwise English. Keep it short and natural for the thread, without waggle terms: thank them, say
that you need this before you start, and ask.

The user sees the drafted text in full in the list of step 5, and chooses for each message: send it, create a
hearing task instead, or skip it for now.

## Sending

For each reply the user approved:

1. **Take the lock**, so that two runs do not ask the same question. The lock lives in the waggle data directory
   (see the `provider-contract` skill, § Waggle Data Directory):

   ```bash
   _PF=/mnt/project-files; if [ -d "$_PF" ] && [ -w "$_PF" ]; then WAGGLE_HOME="$_PF/.waggle"; else WAGGLE_HOME="$HOME/.waggle"; fi
   L="$WAGGLE_HOME/locks/clarification-<channel_id>-<thread_root_ts>.lock"; mkdir -p "${L%/*}"
   if ( set -C; date -u +%FT%TZ > "$L" ) 2>/dev/null; then echo acquired
   elif [ -n "$(find "$L" -mmin +1 2>/dev/null)" ]; then rm -f "$L"; ( set -C; date -u +%FT%TZ > "$L" ) 2>/dev/null && echo acquired || echo held
   else echo held; fi
   ```

   `held`: another run is at it. Leave the message to that run. Release the lock (`rm -f` the same path, computed
   again) on every way out of the steps below. It only guards runs that share this directory; the 24-hour check
   covers the rest, so check `Clarification Sent At` again now.
2. **Read the thread again**, right before sending: the user may have taken a while to answer.
   - The read fails, or does not reach the replies after the message: do not send, and write no Intake Log
     record, so the next run tries again.
   - The user has already asked the sender for the same thing after that message, by hand or through another run:
     do not send. Record it as in step 4 and tell the user.
   - Any other later reply does not stop the sending.
3. **Send once**, with the approved text, into the thread (`thread_ts` = thread root).
4. **It was sent:** write the Intake Log record with `Tool Name` = `slack (clarification-sent)`, and create or
   update the Active Threads record with Status `active`, `Last Checked` and `Clarification Sent At` = now. The
   next run then picks up the answer.
5. **It is not clear whether it was sent** (a timeout, no message ID): never send again. Read the thread once. If
   the reply is there, go on with step 4. If not, tell the user which thread to look at, and create no hearing
   task in this run.
6. **It was clearly not sent** (no permission, channel not found, rate limit): create the `[Hearing]` pair instead
   and say so in the summary. If that fails too, create nothing half-done, write no Intake Log record, and name the
   failure in the summary: the message comes up again in the next run.
