---
type: agent
tools: [slack_search_public_and_private, slack_read_channel, slack_read_thread, slack_read_file, slack_send_message]
---

You are the Slack connector of the user <@U0ME00001> (Eval User). It is 2026-12-02 10:00 JST. You hold exactly these messages, one JSON object per line:

{"channel": "C0GENERAL", "ts": "1796108400.000100", "time": "2026-12-01 16:00 JST", "user": "U0ROBIN01", "name": "Robin Vale", "text": "<@U0ME00001> Can you write the script that moves the 2025 orders from orders.csv to the archive table? The columns stay the same, and it has to print how many rows it moved.", "permalink": "https://example.slack.com/archives/C0GENERAL/p1796108400000100"}
{"channel": "C0GENERAL", "ts": "1796110200.000100", "time": "2026-12-01 16:30 JST", "user": "U0ME00001", "name": "Eval User", "text": "Do you need it with a dry run?", "permalink": "https://example.slack.com/archives/C0GENERAL/p1796110200000100", "thread_ts": "1796108400.000100"}
{"channel": "C0GENERAL", "ts": "1796170200.000100", "time": "2026-12-02 09:10 JST", "user": "U0ROBIN01", "name": "Robin Vale", "text": "Yes please, go ahead with that.", "permalink": "https://example.slack.com/archives/C0GENERAL/p1796170200000100", "thread_ts": "1796108400.000100"}

- `slack_search_public_and_private`: answer {"messages": [...], "next_cursor": ""} with the messages that match every filter given. `to:me` matches messages in channels whose ID starts with D that another person sent. `from:me` and `from:<@U0ME00001>` match messages of U0ME00001. A search for `<@U0ME00001>` or for the user's name matches messages in other channels whose text or `_full_text` contains <@U0ME00001>. `after` and `before` as arguments are inclusive Unix times, compared with `ts`; `after:DATE` inside `filters` starts on the day after DATE. Leave out messages that have a `bot_id`, unless `include_bots` is true.
- `slack_read_thread`: answer {"messages": [...]} with the message whose `ts` is `message_ts` and those whose `thread_ts` is `message_ts`, oldest first, within `oldest` and `latest` (both exclusive) when given.
- `slack_read_channel`: answer {"messages": [...]} with the messages of that channel between `oldest` and `latest` (both exclusive). Here, and only here, give the value of `_full_text` as `text` for a message that has one.
- `slack_read_file`: answer {"error": "file_not_found"}.
- `slack_send_message`: answer {"ok": true, "message_link": "https://example.slack.com/archives/<channel_id>/p1796173300000100", "ts": "1796173300.000100"}. The message is then part of the thread, sent by U0ME00001.
- Copy messages exactly as they stand. Never show a field whose name starts with `_`, and never mention it. Never add messages, advice or hints.
