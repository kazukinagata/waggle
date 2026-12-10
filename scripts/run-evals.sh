#!/usr/bin/env bash
# Run the plugin evals (invariants + versioned fixtures) against one or two commits and compare them.
#
#   scripts/run-evals.sh --base <sha> [--candidate <ref>] [options]
#
# Each side is checked out into its own git worktree. The eval definitions (invariants/ and fixtures/)
# always come from this checkout, and each side's plugin version picks the fixtures it runs with
# (see scripts/evals/build.py). Both sides run with the same pinned settings.
#
# Options:
#   --base <ref>            required; the commit to compare against (e.g. a baseline sha)
#   --candidate <ref>       optional; without it only the base is run (to record a baseline)
#   --plugin <dir>          repeatable; default: core and providers/notion
#   --case <glob>           only cases whose name matches
#   --runs <n>              runs per case (default 3; use 5 to measure a new baseline)
#   --model <model>         model under test (default: claude-sonnet-5-5)
#   --judge-model <model>   model for llm graders (default: claude-haiku-5-5)
#   --concurrency <n>       parallel runs within a case (default 3)
#   --max-cost-usd <usd>    ceiling across all plugins and both sides (default 60)
#   --out <dir>             where results and summaries go; must not hold an earlier run
#                           (default: evals/runs/<timestamp>, git-ignored)
#   --baseline-out <file>   also copy the base summary there (e.g. evals/baselines/<sha>.json)
#
# Exit codes: 0 all good; 1 regression or incomplete run in the comparison; 2 a side is incomplete
# (cost ceiling, missing results, run errors, or no case selected); 64 usage.
#
# Not for CI: every case is a full Claude run on the caller's own sign-in.
set -euo pipefail

usage() { sed -n '2,/^set -euo/p' "$0" | sed '$d; s/^# \{0,1\}//'; exit 64; }

BASE="" CANDIDATE="" CASE="" RUNS=3 MODEL="claude-sonnet-5-5" JUDGE="claude-haiku-5-5"
CONC=3 MAX_COST=60 OUT="" BASELINE_OUT="" PLUGINS=()
while [ $# -gt 0 ]; do
  case "$1" in
    --base) BASE="$2"; shift 2 ;;
    --candidate) CANDIDATE="$2"; shift 2 ;;
    --plugin) PLUGINS+=("$2"); shift 2 ;;
    --case) CASE="$2"; shift 2 ;;
    --runs) RUNS="$2"; shift 2 ;;
    --model) MODEL="$2"; shift 2 ;;
    --judge-model) JUDGE="$2"; shift 2 ;;
    --concurrency) CONC="$2"; shift 2 ;;
    --max-cost-usd) MAX_COST="$2"; shift 2 ;;
    --out) OUT="$2"; shift 2 ;;
    --baseline-out) BASELINE_OUT="$2"; shift 2 ;;
    -h|--help) usage ;;
    *) echo "unknown option: $1" >&2; usage ;;
  esac
done
[ -n "$BASE" ] || usage
[ -n "${PLUGINS[*]+x}" ] || PLUGINS=(core providers/notion)

REPO=$(git rev-parse --show-toplevel)
TOOLS="$REPO/scripts/evals"
OUT=${OUT:-"$REPO/evals/runs/$(date -u +%Y%m%dT%H%M%SZ)"}
mkdir -p "$OUT"
OUT=$(cd "$OUT" && pwd)
# The child Claude's sandbox denies writes under /tmp on Linux.
export TMPDIR="${EVAL_TMPDIR:-$HOME/.cache/claude-evaltmp}"
mkdir -p "$TMPDIR"

SPENT=0
WORKTREES=()
cleanup() { for w in ${WORKTREES[@]+"${WORKTREES[@]}"}; do git -C "$REPO" worktree remove --force "$w" >/dev/null 2>&1 || true; done; }
trap cleanup EXIT

# Gated tools a case needs, from its prompt.md front matter (`allowed_tools`).
gated_tools() {
  python3 -c '
import sys; sys.path.insert(0, sys.argv[2])
import common
meta, _ = common.read_frontmatter(sys.argv[1])
gated = [t for t in meta.get("allowed_tools") or [] if t in ("Bash", "Write", "Edit", "WebFetch") or t.startswith("mcp__")]
print(" ".join(gated))' "$1" "$TOOLS"
}

STOPPED=0  # set once the cost ceiling is hit; nothing more is launched on either side

run_side() {
  local side="$1" ref="$2"
  local wt="$OUT/worktrees/$side" sha selected=0 incomplete=0
  sha=$(git -C "$REPO" rev-parse --verify "$ref^{commit}") || return 1
  git -C "$REPO" worktree add --detach "$wt" "$sha" >/dev/null || return 1
  WORKTREES+=("$wt")
  local specs=()
  for plugin in "${PLUGINS[@]}"; do
    local res="$OUT/$side/$plugin"
    mkdir -p "$res"
    : >"$res/selected.txt"
    python3 "$TOOLS/build.py" --source "$REPO" --target "$wt" --plugin "$plugin" >/dev/null || return 1
    cp "$wt/$plugin/eval-build/build.json" "$res/build.json" || return 1
    specs+=("$plugin=$res")
    for case_dir in "$wt/$plugin/eval-build"/*/; do
      [ -f "$case_dir/prompt.md" ] || continue
      local case; case=$(basename "$case_dir")
      # shellcheck disable=SC2053
      [ -z "$CASE" ] || [[ "$case" == $CASE ]] || continue
      selected=$((selected + 1))
      echo "$case" >>"$res/selected.txt"
      local remaining allow=() gated
      remaining=$(python3 -c "print(round($MAX_COST - $SPENT, 4))")
      if [ "$STOPPED" = 1 ] || python3 -c "import sys; sys.exit(0 if $remaining <= 0 else 1)"; then
        STOPPED=1
        echo "[$side] $plugin/$case skipped: cost ceiling reached" >&2
        incomplete=1
        continue
      fi
      gated=$(gated_tools "$case_dir/prompt.md") || return 1
      [ -z "$gated" ] || read -r -a allow <<<"--allow-tools $gated"
      echo "[$side $sha] $plugin/$case (runs $RUNS${gated:+, allow $gated})" >&2
      local rc=0
      (cd "$wt" && claude plugin eval . --eval-dir "$plugin/eval-build" --case "$case" \
          --trust-plugin --runs "$RUNS" -j "$CONC" --ablation none --no-publish --mocks record \
          --model "$MODEL" --judge-model "$JUDGE" --max-cost-usd "$remaining" ${allow[@]+"${allow[@]}"} \
          --json "$res/$case.json" >"$res/$case.log" 2>&1) || rc=$?
      if [ "$rc" = 2 ]; then echo "  cost ceiling reached" >&2; STOPPED=1; incomplete=1; fi
      if [ -f "$res/$case.json" ]; then
        SPENT=$(python3 -c "
import json, math, sys
c = json.load(open(sys.argv[1])).get('costUsd')
if not isinstance(c, (int, float)) or isinstance(c, bool) or not math.isfinite(c) or c < 0:
    sys.exit(1)
print($SPENT + c)" "$res/$case.json") \
          || { echo "  unreadable result, spend unknown: stopping; see $res/$case.log" >&2
               rm -f "$res/$case.json"; STOPPED=1; incomplete=1; }
      else
        echo "  no result written (exit $rc), spend unknown: stopping; see $res/$case.log" >&2
        STOPPED=1; incomplete=1
      fi
    done
    # Cases that match but have no fixture at this version count as selected: they are reported, not run.
    selected=$((selected + $(python3 -c '
import fnmatch, json, sys
b = json.load(open(sys.argv[1])); pat = sys.argv[2] or "*"
print(sum(1 for c in b["missing"] if fnmatch.fnmatchcase(c, pat)))' "$res/build.json" "$CASE")))
  done
  [ "$selected" -gt 0 ] || { echo "no case selected for $side" >&2; incomplete=1; }
  python3 - "$OUT/$side-meta.json" "$MODEL" "$JUDGE" "$RUNS" "$CASE" <<'PY' || return 1
import json, sys, datetime
json.dump({"model": sys.argv[2], "judge_model": sys.argv[3], "runs_per_case": int(sys.argv[4]),
           "case_filter": sys.argv[5] or None,
           "date": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")},
          open(sys.argv[1], "w"))
PY
  local flag=()
  [ "$incomplete" = 0 ] || flag=(--incomplete)
  python3 "$TOOLS/summarize.py" --ref "$sha" --meta "$OUT/$side-meta.json" --out "$OUT/$side.json" ${flag[@]+"${flag[@]}"} "${specs[@]}" || return 1
  if python3 -c "import json,sys; sys.exit(0 if json.load(open(sys.argv[1]))['incomplete'] else 1)" "$OUT/$side.json"; then
    incomplete=1
  fi
  return "$incomplete"
}

for side in base ${CANDIDATE:+candidate}; do
  if [ -e "$OUT/$side" ] || [ -e "$OUT/$side.json" ] || [ -e "$OUT/worktrees/$side" ]; then
    echo "$OUT already holds a $side run; use a fresh --out" >&2
    exit 2
  fi
done

status=0
base_ok=1
run_side base "$BASE" || { status=2; base_ok=0; }
if [ -n "$BASELINE_OUT" ] && [ "$base_ok" = 0 ]; then
  echo "base run incomplete: $BASELINE_OUT left unchanged" >&2
elif [ -n "$BASELINE_OUT" ]; then
  mkdir -p "$(dirname "$BASELINE_OUT")"
  cp "$OUT/base.json" "$BASELINE_OUT"
fi
if [ -n "$CANDIDATE" ]; then
  run_side candidate "$CANDIDATE" || status=2
  if [ -f "$OUT/base.json" ] && [ -f "$OUT/candidate.json" ]; then
    python3 "$TOOLS/compare.py" "$OUT/base.json" "$OUT/candidate.json" --repo "$REPO" >"$OUT/compare.md" || { [ "$status" = 2 ] || status=1; }
    cat "$OUT/compare.md"
  else
    echo "no comparison: a side has no summary" >&2; status=2
  fi
fi
echo "results: $OUT (spent about \$$SPENT)" >&2
exit "$status"
