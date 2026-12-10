#!/usr/bin/env bash
# verdict-line.sh — the single implementation of the Quality Verdict hash.
#
#   verdict-line.sh produce <input.json> <PASS|NEEDS_REFINEMENT|REJECT> [skip]
#       Prints the verdict line to write: "<verdict> hash=<8hex> @<iso8601> v2"
#       or, while WAGGLE_REVIEW_PERSPECTIVE is set, "... v3 rp=<id>".
#       "skip" (worthiness skip at promotion) writes "PASS ... v3 rp=skip" while a
#       perspective is active, and an ordinary v2 PASS line otherwise.
#
#   verdict-line.sh check <input.json>
#       Prints one JSON object describing the stored verdict in .qualityVerdict:
#       {wellformed, verdict, version, rp, hash_match, perspective_current, current_perspective}
#
# input.json keys (strings; absent or null = empty):
#   title, description, acceptanceCriteria, executionPlan,
#   context        — reviewer-visible Context (findings and delegation blocks already stripped)
#   qualityVerdict — check only: the task's Quality Verdict field, verbatim
#
# The perspective id is read from WAGGLE_REVIEW_PERSPECTIVE here, never passed in by the
# model. Unset or empty = no perspective. A set but malformed value makes `produce` fail
# (nothing on stdout, exit 1, so no verdict is written). `check` still verifies the stored
# line and reports the problem in perspective_error, with perspective_current false for
# v2 / v3 lines: promotion then misses, while dispatch can still use an unchanged PASS.
#
# Requires bash, jq, and sha256sum or shasum (macOS).
set -euo pipefail

die() { echo "waggle: $*" >&2; exit 1; }

ID_RE='^[a-z0-9][a-z0-9-]{0,39}$'

mode="${1:-}"; input="${2:-}"
cur="${WAGGLE_REVIEW_PERSPECTIVE:-}"; cur_err=""
if [ -n "$cur" ] && { ! [[ "$cur" =~ $ID_RE ]] || [ "$cur" = skip ]; }; then
  cur_err="WAGGLE_REVIEW_PERSPECTIVE is malformed (expected [a-z0-9][a-z0-9-]{0,39}, not 'skip')."
  [ "$mode" = check ] || die "$cur_err Verdict not computed."
fi
[ -n "$mode" ] && [ -f "$input" ] || die "usage: verdict-line.sh produce|check <input.json> ..."
jq -e 'type == "object"' "$input" >/dev/null 2>&1 || die "input is not a JSON object."

if command -v sha256sum >/dev/null 2>&1; then sha256() { sha256sum; }
elif command -v shasum >/dev/null 2>&1; then sha256() { shasum -a 256; }
else die "neither sha256sum nor shasum is available. Verdict not computed."; fi

# hash <rubric-id-or-"legacy-v1"> — first 8 hex of sha256 over the review input: normalized
# for v2 / v3; the raw `Title|Description|AC|EP` for legacy v1, as v1 was defined.
hash() {
  jq -j --arg rubric "$1" '
    def raw: (. // "") | tostring;
    def norm: raw | gsub("\r\n"; "\n") | gsub("\r"; "\n") | sub("\\s+\\z"; "");
    if $rubric == "legacy-v1" then [.title, .description, .acceptanceCriteria, .executionPlan] | map(raw) | join("|")
    else ([.title, .description, .acceptanceCriteria, .executionPlan, .context] | map(norm)) + [$rubric] | join("|") end
  ' "$input" | sha256 | cut -c1-8
}

case "$mode" in
  produce)
    verdict="${3:-}"; skip="${4:-}"
    case "$verdict" in PASS|NEEDS_REFINEMENT|REJECT) ;; *) die "unknown verdict '$verdict'." ;; esac
    if [ -n "$skip" ]; then
      [ "$skip" = skip ] || die "the fourth argument may only be 'skip'."
      [ "$verdict" = PASS ] || die "a worthiness-skip line is always PASS."
    fi
    if [ -n "$skip" ] && [ -n "$cur" ]; then rubric=irc-skip; tail="v3 rp=skip"
    elif [ -n "$cur" ]; then rubric="irc-6axis+$cur"; tail="v3 rp=$cur"
    else rubric=irc-6axis; tail=v2; fi
    h="$(hash "$rubric")"
    printf '%s hash=%s @%s %s\n' "$verdict" "$h" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$tail"
    ;;
  check)
    line="$(jq -r '.qualityVerdict // ""' "$input")"
    line="${line%"${line##*[![:space:]]}"}"   # trailing whitespace
    wellformed=false; verdict=""; version=""; rp=""; hm=null
    re='^(PASS|NEEDS_REFINEMENT|REJECT)[[:space:]]+hash=([0-9a-f]{8})[[:space:]]+@([^[:space:]]+)[[:space:]]+v([0-9]+)(([[:space:]]+[^[:space:]]+=[^[:space:]]+)*)$'
    if [[ "$line" =~ $re ]]; then
      verdict="${BASH_REMATCH[1]}"; h="${BASH_REMATCH[2]}"; version="${BASH_REMATCH[4]}"; keys="${BASH_REMATCH[5]}"
      rubric=""
      case "$version" in
        1) wellformed=true; rubric=legacy-v1 ;;
        2) wellformed=true; rubric=irc-6axis ;;
        3)
          n=0
          set -f   # split on whitespace only: a stored token must never be glob-expanded
          IFS=$' \t\n\r\f\v'   # the same whitespace the line regex accepts
          for kv in $keys; do
            case "$kv" in rp=*) n=$((n+1)); rp="${kv#rp=}" ;; esac
          done
          set +f; unset IFS
          if [ "$n" = 1 ] && [[ "$rp" =~ $ID_RE ]]; then
            wellformed=true
            if [ "$rp" = skip ]; then rubric=irc-skip; else rubric="irc-6axis+$rp"; fi
          else rp=""; fi
          ;;
      esac
      if [ "$wellformed" = true ]; then
        actual="$(hash "$rubric")"
        if [ "$actual" = "$h" ]; then hm=true; else hm=false; fi
      fi
    fi
    jq -nc --argjson wf "$wellformed" --arg verdict "$verdict" --arg version "$version" \
      --arg rp "$rp" --argjson hm "$hm" --arg cur "$cur" --arg err "$cur_err" '
      ($version | if . == "" then null else tonumber end) as $v |
      (if $v == 3 and $rp != "" then $rp else null end) as $line_rp |
      (if $cur == "" or $err != "" then null else $cur end) as $cur_rp |
      {
        wellformed: $wf,
        verdict: (if $verdict == "" then null else $verdict end),
        version: $v,
        rp: $line_rp,
        hash_match: $hm,
        perspective_current: (if ($wf | not) or $v == 1 or $line_rp == "skip" then null
                              elif $err != "" then false
                              else $line_rp == $cur_rp end),
        current_perspective: $cur_rp,
        perspective_error: (if $err == "" then null else $err end)
      }'
    ;;
  *) die "unknown mode '$mode' (produce|check)." ;;
esac
