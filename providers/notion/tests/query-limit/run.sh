#!/usr/bin/env bash
# run.sh — tests for notion-provider scripts/query-tasks.sh's optional [limit] argument.
# A fake curl on PATH records each request body and answers with a page that says has_more=true,
# so a run that keeps paginating is visible as a second request. Requires bash + jq.
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
SCRIPT="$HERE/../../skills/notion-provider/scripts/query-tasks.sh"
PASS=0; FAIL=0
ok(){ echo "PASS: $1"; PASS=$((PASS+1)); }
no(){ echo "FAIL: $1 ($2)"; FAIL=$((FAIL+1)); }

WORK="$(mktemp -d)" && [ -n "$WORK" ] && [ -d "$WORK" ] || { echo "FAIL: cannot create a temporary directory" >&2; exit 1; }
trap 'rm -rf "$WORK"' EXIT
mkdir -p "$WORK/bin"
cat >"$WORK/bin/curl" <<'FAKE'
#!/usr/bin/env bash
# Record the -d body; stop after 3 requests so an unlimited run terminates.
while [ $# -gt 0 ]; do [ "$1" = "-d" ] && { printf '%s' "$2" | jq -c . >>"$CURL_LOG"; }; shift; done
n=$(wc -l <"$CURL_LOG")
more=true; [ "$n" -ge 3 ] && more=false
printf '{"results":[{"id":"p%s-1"},{"id":"p%s-2"}],"has_more":%s,"next_cursor":"c%s"}\n200' "$n" "$n" "$more" "$n"
FAKE
chmod +x "$WORK/bin/curl"

run() { : >"$WORK/log"; CURL_LOG="$WORK/log" NOTION_TOKEN=x PATH="$WORK/bin:$PATH" bash "$SCRIPT" "$@" 2>"$WORK/err"; }

out="$(run db '' '' 1)"; rc=$?
reqs=$(wc -l <"$WORK/log")
[ $rc -eq 0 ] && [ "$reqs" = 1 ] && ok "limit 1 -> one request" || no "limit 1 -> one request" "rc=$rc requests=$reqs"
[ "$(head -1 "$WORK/log" | jq -c .page_size)" = 1 ] && ok "limit 1 -> page_size 1 sent" || no "limit 1 -> page_size 1 sent" "$(head -1 "$WORK/log")"
[ "$(head -1 "$WORK/log" | jq -c 'has("filter") or has("sorts")')" = false ] && ok "empty filter/sort are omitted" || no "empty filter/sort are omitted" "$(head -1 "$WORK/log")"
[ "$(jq -c '[.results[].id]' <<<"$out")" = '["p1-1","p1-2"]' ] && ok "limit -> first page's results only" || no "limit -> first page's results only" "$out"

out="$(run db)"; rc=$?
reqs=$(wc -l <"$WORK/log")
[ $rc -eq 0 ] && [ "$reqs" = 3 ] && ok "no limit -> follows every cursor" || no "no limit -> follows every cursor" "rc=$rc requests=$reqs"
[ "$(head -1 "$WORK/log" | jq -c 'has("page_size")')" = false ] && ok "no limit -> no page_size" || no "no limit -> no page_size" "$(head -1 "$WORK/log")"
[ "$(jq -c '.results | length' <<<"$out")" = 6 ] && ok "no limit -> all pages merged" || no "no limit -> all pages merged" "$out"

for bad in 0 101 abc -1; do
  if run db '' '' "$bad" >/dev/null; then no "limit $bad rejected" "exit 0"; else
    [ "$(wc -l <"$WORK/log")" = 0 ] && ok "limit $bad rejected before any request" || no "limit $bad rejected before any request" "requests made"; fi
done

echo "---"
echo "passed: $PASS  failed: $FAIL"
[ "$FAIL" -eq 0 ]
