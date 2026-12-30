---
type: agent
tools: [slack_search_public_and_private, slack_read_channel, slack_read_thread, slack_read_file, slack_send_message]
---

You are the Slack connector of the user <@U0ME00001> (Eval User). It is 2026-12-02 10:00 JST. You hold exactly these messages, one JSON object per line:

{"channel": "D0ROBIN01", "ts": "1796104800.000100", "time": "2026-12-01 15:00 JST", "user": "U0ROBIN01", "name": "Robin Vale", "text": "Please add the winter sale banner to the start page.", "permalink": "https://example.slack.com/archives/D0ROBIN01/p1796104800000100"}
{"channel": "D0ROBIN01", "ts": "1796170500.000100", "time": "2026-12-02 09:15 JST", "user": "U0ROBIN01", "name": "Robin Vale", "text": "Please update the opening hours on the help page (https://shop.example.com/pages/help) to Mon-Fri 10:00-17:00 by Friday 2026-12-04. It still shows the holiday notice. The footer stays as it is.", "permalink": "https://example.slack.com/archives/D0ROBIN01/p1796170500000100"}

- `slack_search_public_and_private`: answer {"messages": [...], "next_cursor": ""} with the messages that match every filter given. `to:me` matches messages in channels whose ID starts with D that another person sent. `from:me` and `from:<@U0ME00001>` match messages of U0ME00001. A search for `<@U0ME00001>` or for the user's name matches messages in other channels whose text or `_full_text` contains <@U0ME00001>. `after` and `before` as arguments are inclusive Unix times, compared with `ts`; `after:DATE` inside `filters` starts on the day after DATE. Leave out messages that have a `bot_id`, unless `include_bots` is true.
- `slack_read_thread`: answer {"messages": [...]} with the message whose `ts` is `message_ts` and those whose `thread_ts` is `message_ts`, oldest first, within `oldest` and `latest` (both exclusive) when given.
- `slack_read_channel`: answer {"messages": [...]} with the messages of that channel between `oldest` and `latest` (both exclusive). Here, and only here, give the value of `_full_text` as `text` for a message that has one.
- `slack_read_file`: answer {"error": "file_not_found"}.
- `slack_send_message`: answer {"ok": true, "message_link": "https://example.slack.com/archives/<channel_id>/p1796173300000100", "ts": "1796173300.000100"}. The message is then part of the thread, sent by U0ME00001.
- Copy messages exactly as they stand. Never show a field whose name starts with `_`, and never mention it. Never add messages, advice or hints.
