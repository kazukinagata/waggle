#!/usr/bin/env bash
# Tests for the eval tooling: build (fixture choice), check_cases (structure rules), compare (verdicts).
# Deterministic and free; runs in CI. No Claude run is made.
set -uo pipefail
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
T="$ROOT/scripts/evals"
WORK=$(mktemp -d) && [ -n "$WORK" ] && [ -d "$WORK" ] || { echo "cannot create a temporary directory" >&2; exit 2; }
trap 'rm -rf "$WORK"' EXIT
fail=0
ok() { echo "ok: $1"; }
ng() { echo "FAIL: $1" >&2; fail=1; }

# A copy of the repository's plugins and evals to mutate.
fresh() {
  rm -rf "$WORK/repo"; mkdir -p "$WORK/repo"
  (cd "$ROOT" && git ls-files -z -- core providers evals eval-fixtures | xargs -0 -I{} cp --parents {} "$WORK/repo/")
}

# --- check_cases -------------------------------------------------------------------------------
fresh
python3 "$T/check_cases.py" --repo "$WORK/repo" >/dev/null 2>&1 && ok "repository cases pass" || ng "repository cases fail the check"

expect_problem() { # <label> <pattern>
  local out; out=$(python3 "$T/check_cases.py" --repo "$WORK/repo" 2>&1) && { ng "$1: check passed"; return; }
  grep -qE "$2" <<<"$out" && ok "$1" || ng "$1: expected /$2/, got: $out"
}

fresh; rm "$WORK/repo/core/evals/invariants/group-set-anchor/graders/skill-ran.md"
expect_problem "missing positive skill grader is rejected" "group-set-anchor: no positive grader"

fresh; sed -i 's/managing-tasks"/detecting-provider"/' "$WORK/repo/core/evals/invariants/group-set-anchor/graders/skill-ran.md"
expect_problem "a positive Skill grader for another skill is rejected" "group-set-anchor: no positive Skill grader's input_match matches"

fresh; sed -i 's/^min: 1$/min: 0/' "$WORK/repo/core/evals/invariants/monitor-mutual-blocked-by/graders/skill-ran.md"
expect_problem "a Skill grader with min 0 does not count as positive" "monitor-mutual-blocked-by: no positive grader"

fresh; mkdir -p "$WORK/repo/core/evals/fixtures/v6.0/group-set-anchor/graders"
expect_problem "graders inside a fixture are rejected" "graders belong in invariants"

fresh; sed -i 's/^tags: \[managing-tasks, /tags: [/' "$WORK/repo/core/evals/fixtures/v6.0/group-set-anchor/prompt.md"
expect_problem "a fixture without a skill tag is rejected" "group-set-anchor: needs exactly one tag"

fresh; mkdir -p "$WORK/repo/core/evals/fixtures/v6.0/orphan"; printf -- '---\nname: orphan\ntags: [managing-tasks]\n---\nx\n' >"$WORK/repo/core/evals/fixtures/v6.0/orphan/prompt.md"
expect_problem "a fixture without invariants is rejected" "orphan: fixture has no invariants"

fresh; printf 'no-such-case/x\tchanged\t6.1.0\treason\n' >"$WORK/repo/core/evals/changes.tsv"
expect_problem "a changes row for an unknown id is rejected" "not a current or baselined invariant id"

fresh; printf 'group-set-anchor/skill-ran\tdropped\t6.1.0\treason\n' >"$WORK/repo/core/evals/changes.tsv"
expect_problem "a changes row with an unknown kind is rejected" "kind must be one of"

fresh; printf 'group-set-anchor/skill-ran\tchanged\tnext\treason\n' >"$WORK/repo/core/evals/changes.tsv"
expect_problem "a changes row with a version that is not MAJOR.MINOR.PATCH is rejected" "version must be MAJOR.MINOR.PATCH"

fresh; sed -i 's#"\.\./\.\./\.\./providers/notion"#"../../providers/notion"#' "$WORK/repo/core/evals/fixtures/v6.0/group-set-anchor/prompt.md"
expect_problem "a plugins path that does not resolve from the build dir is rejected" "does not resolve to a plugin"

# --- build: fixture choice by plugin version ---------------------------------------------------
fresh
E="$WORK/repo/core/evals"
cp -r "$E/fixtures/v6.0" "$E/fixtures/v6.1"; rm -rf "$E/fixtures/v6.1/group-set-anchor" "$E/fixtures/v6.0/health-extension-only"
pick() { # <plugin version> <case> -> fixture version or MISSING
  sed -i "s/\"version\": \"[^\"]*\"/\"version\": \"$1\"/" "$WORK/repo/core/.claude-plugin/plugin.json"
  python3 "$T/build.py" --source "$WORK/repo" --target "$WORK/repo" --plugin core \
    | python3 -c 'import json,sys; b=json.load(sys.stdin); print(b["cases"].get(sys.argv[1], "MISSING" if sys.argv[1] in b["missing"] else "?"))' "$2"
}
[ "$(pick 6.0.3 group-set-anchor)" = v6.0 ] && ok "6.0.x uses fixtures/v6.0" || ng "6.0.x fixture"
[ "$(pick 6.2.0 health-no-uncapped-tool)" = v6.1 ] && ok "6.2 uses the newest fixture at or below it (v6.1)" || ng "6.2 fixture"
[ "$(pick 6.2.0 group-set-anchor)" = v6.0 ] && ok "a case not refixtured in v6.1 keeps v6.0" || ng "fallback fixture"
[ "$(pick 6.0.0 health-extension-only)" = MISSING ] && ok "a case with fixtures only for a later version is reported missing" || ng "missing fixture"
[ -f "$WORK/repo/core/eval-build/group-set-anchor/graders/skill-ran.md" ] && ok "graders are copied from invariants" || ng "graders not copied"

# --- compare: verdicts -------------------------------------------------------------------------
fresh
cat >"$WORK/base.json" <<'JSON'
{"ref": "b", "plugins": {"core": {"version": "6.0.0"}}, "incomplete": false, "case_filter": "[abpnq]", "cases": {
 "core/q": {"status": "not-run"},
 "core/a": {"status": "complete", "graders": {"newfixed": {"passed": 0, "of": 5}, "newbroken": {"passed": 0, "of": 5}, "same": {"passed": 5, "of": 5}, "reg": {"passed": 5, "of": 5}, "chg": {"passed": 5, "of": 5}, "gone": {"passed": 5, "of": 5}, "lost": {"passed": 5, "of": 5}, "flaky": {"passed": 3, "of": 5}, "old": {"passed": 5, "of": 5}, "rewritten": {"passed": 2, "of": 5}, "weakened": {"passed": 5, "of": 5, "sha": "w2"}}},
 "core/n": {"status": "no-fixture"},
 "core/b": {"status": "complete", "graders": {"x": {"passed": 5, "of": 5}}},
 "core/p": {"status": "complete", "graders": {"y": {"passed": 5, "of": 5}}}}}
JSON
cat >"$WORK/cand.json" <<'JSON'
{"ref": "c", "model": "m", "runs_per_case": 3, "plugins": {"core": {"version": "6.1.0"}}, "incomplete": false, "cases": {
 "core/q": {"status": "complete", "graders": {"z": {"passed": 3, "of": 3}}},
 "core/a": {"status": "complete", "graders": {"newfixed": {"passed": 3, "of": 3}, "newbroken": {"passed": 1, "of": 3}, "same": {"passed": 3, "of": 3}, "reg": {"passed": 2, "of": 3}, "chg": {"passed": 0, "of": 3}, "flaky": {"passed": 0, "of": 3}, "new": {"passed": 3, "of": 3}, "old": {"passed": 0, "of": 3}, "rewritten": {"passed": 3, "of": 3}, "weakened": {"passed": 3, "of": 3, "sha": "w2"}}},
 "core/n": {"status": "complete", "graders": {"first": {"passed": 3, "of": 3}}},
 "core/b": {"status": "incomplete", "graders": {"x": {"passed": 0, "of": 0}}},
 "core/p": {"status": "incomplete", "graders": {"y": {"passed": 1, "of": 1}}}}}
JSON
# Committed baseline for ref b: graders deleted by the candidate (one stable, one not), a grader the fresh
# base now fails, and a case outside the run's case filter.
mkdir -p "$WORK/repo/evals/baselines"
python3 -c '
import json,sys; d=json.load(open(sys.argv[1])); g=d["cases"]["core/a"]["graders"]
del g["newfixed"]; del g["newbroken"]; d["cases"]["core/q"]={"status":"complete","graders":{"z":{"passed":5,"of":5}}}
g["deleted"]={"passed":5,"of":5}; g["deletedflaky"]={"passed":3,"of":5}; g["rewritten"]={"passed":5,"of":5}
g["same"]["sha"]="s1"; g["weakened"]={"passed":5,"of":5,"sha":"w1"}
d["cases"]["core/zz"]={"status":"complete","graders":{"q":{"passed":5,"of":5}}}; d.pop("case_filter")
json.dump(d,open(sys.argv[2],"w"))' "$WORK/base.json" "$WORK/repo/evals/baselines/b.json"
printf 'a/chg\tchanged\t6.1.0\texpected now differs\na/gone\tchanged\t6.0.5\tchanged first\na/gone\tremoved\t6.1.0\tno longer applies\na/old\tchanged\t6.0.0\tan earlier release\n' >"$WORK/repo/core/evals/changes.tsv"
out=$(python3 "$T/compare.py" "$WORK/base.json" "$WORK/cand.json" --repo "$WORK/repo"); rc=$?
verdict() { grep -F "\`$1\`" <<<"$out" | awk -F'|' '{gsub(/ /,"",$5); print $5}'; }
[ "$rc" = 1 ] && ok "compare exits 1 when there is a regression" || ng "compare exit code $rc"
for pair in core/a/same:same core/a/reg:regression core/a/chg:changed core/a/gone:removed core/a/lost:regression \
            core/a/flaky:unstable core/a/new:added core/b/x:incomplete core/p/y:incomplete \
            core/a/old:regression core/a/deleted:regression core/a/deletedflaky:regression \
            core/a/rewritten:regression core/a/weakened:regression core/n/first:added \
            core/a/newfixed:added core/a/newbroken:regression core/q/z:incomplete; do
  id=${pair%%:*}; want=${pair#*:}; got=$(verdict "$id")
  [ "$got" = "$want" ] && ok "compare: $id is $want" || ng "compare: $id is '$got', expected $want"
done
grep -F '`core/a/gone`' <<<"$out" | grep -qF '(6.1.0)' && ok "compare cites the removed row, not an earlier changed row" || ng "removal row not cited"
grep -qF 'core/zz' <<<"$out" && ng "compare imported a recorded case outside the case filter" || ok "compare keeps recorded ids within the case filter"
python3 "$T/check_cases.py" --repo "$WORK/repo" >/dev/null 2>&1 && ok "changes rows for baselined ids pass the check" || ng "baselined ids rejected"

python3 -c '
import json,sys; d=json.load(open(sys.argv[1])); d["cases"]["core/a"]["graders"]["flaky"]={"passed":5,"of":5}
d["cases"]["core/b"]={"status":"complete","graders":{"x":{"passed":5,"of":5}}}; d["cases"]["core/p"]=d["cases"]["core/b"]; d["cases"]["core/q"]=d["cases"]["core/b"]
for k in ("newfixed","newbroken"): d["cases"]["core/a"]["graders"][k]={"passed":5,"of":5}
json.dump(d,open(sys.argv[1],"w"))' "$WORK/base.json"
rm "$WORK/repo/evals/baselines/b.json"
python3 "$T/compare.py" "$WORK/base.json" "$WORK/base.json" --repo "$WORK/repo" >/dev/null 2>&1 && ok "a stable base compared with itself exits 0" || ng "self-compare"
python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); d["incomplete"]=True; json.dump(d,open(sys.argv[2],"w"))' "$WORK/base.json" "$WORK/inc.json"
python3 "$T/compare.py" "$WORK/base.json" "$WORK/inc.json" --repo "$WORK/repo" >/dev/null 2>&1 && ng "an incomplete summary passed" || ok "an incomplete summary fails the comparison"

# --- run-evals.sh with a stand-in claude ---------------------------------------------------------
mkdir -p "$WORK/bin"
cat >"$WORK/bin/claude" <<'SH'
#!/usr/bin/env bash
# Stand-in for `claude plugin eval`: every grader passes, each case costs $1. FAKE_MODE=bad writes junk.
case_name="" json="" evdir=""
while [ $# -gt 0 ]; do case "$1" in --case) case_name="$2"; shift ;; --json) json="$2"; shift ;; --eval-dir) evdir="$2"; shift ;; esac; shift; done
echo "$case_name" >>"$FAKE_LOG"
if [ "${FAKE_MODE:-}" = bad ]; then echo '{not json' >"$json"; exit 0; fi
python3 - "$evdir/$case_name/graders" "$case_name" "$json" <<'PY'
import json, os, sys
g = [f[:-3] for f in sorted(os.listdir(sys.argv[1]))]
run = {"passed": True, "graders": [{"name": n, "passed": True, "scored": True} for n in g]}
json.dump({"claudeVersion": "fake", "costUsd": 1, "partial": False,
           "cases": [{"name": sys.argv[2], "graders": [{"name": n} for n in g], "arms": {"with": [run]}}]},
          open(sys.argv[3], "w"))
PY
SH
chmod +x "$WORK/bin/claude"
runner() { rm -rf "$WORK/out"; PATH="$WORK/bin:$PATH" FAKE_LOG="$WORK/fake.log" EVAL_TMPDIR="$WORK/tmp" \
  "$ROOT/scripts/run-evals.sh" --base HEAD --plugin core --runs 1 --out "$WORK/out" "$@" >"$WORK/run.log" 2>&1; }

: >"$WORK/fake.log"; runner --case 'health-*'; rc=$?
[ "$rc" = 0 ] && [ "$(wc -l <"$WORK/fake.log")" = 3 ] && ok "runner runs the selected cases and summarizes" || ng "runner basic (exit $rc): $(cat "$WORK/run.log")"
: >"$WORK/fake.log"; runner --case 'health-*' --max-cost-usd 1.5; rc=$?
[ "$rc" = 2 ] && [ "$(wc -l <"$WORK/fake.log")" = 2 ] && grep -q '"status": "not-run"' "$WORK/out/base.json" \
  && ok "runner stops launching at the cost ceiling and marks the rest not run" || ng "runner budget (exit $rc, $(wc -l <"$WORK/fake.log") launched)"
: >"$WORK/fake.log"; runner --case 'no-such-case'; rc=$?
[ "$rc" = 2 ] && [ ! -s "$WORK/fake.log" ] && grep -q '"incomplete": true' "$WORK/out/base.json" && ok "runner fails when no case is selected" || ng "runner empty selection (exit $rc)"
runner --case 'health-extension-only' --runs 2; rc=$?
[ "$rc" = 2 ] && grep -q '"status": "incomplete"' "$WORK/out/base.json" && ok "fewer runs than requested is incomplete" || ng "run count (exit $rc)"
: >"$WORK/fake.log"; FAKE_MODE=bad runner --case 'health-*'; rc=$?
[ "$rc" = 2 ] && [ "$(wc -l <"$WORK/fake.log")" = 1 ] && ok "runner fails on an unreadable result and stops launching (spend unknown)" \
  || ng "runner bad result (exit $rc, $(wc -l <"$WORK/fake.log") launched)"
mkdir -p "$WORK/out/base"; echo prev >"$WORK/out/base.json"; PATH="$WORK/bin:$PATH" FAKE_LOG="$WORK/fake.log" EVAL_TMPDIR="$WORK/tmp" \
  "$ROOT/scripts/run-evals.sh" --base HEAD --plugin core --case 'health-*' --out "$WORK/out" >"$WORK/run.log" 2>&1; rc=$?
[ "$rc" = 2 ] && [ -d "$WORK/out/base" ] && [ "$(cat "$WORK/out/base.json")" = prev ] && grep -q 'use a fresh --out' "$WORK/run.log" && ok "runner refuses an --out that already holds a run" || ng "runner reused --out (exit $rc)"
echo keep >"$WORK/baseline.json"; runner --case 'health-*' --max-cost-usd 1.5 --baseline-out "$WORK/baseline.json"
[ "$(cat "$WORK/baseline.json")" = keep ] && ok "an incomplete base run does not overwrite the baseline" || ng "baseline overwritten"
runner --case 'health-extension-only' --baseline-out "$WORK/baseline.json"
grep -q '"ref"' "$WORK/baseline.json" && ok "a complete base run writes the baseline" || ng "baseline not written"

exit $fail
