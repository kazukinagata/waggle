#!/usr/bin/env bash
# Tests for the canonical skill-directory block and for check-skill-dir-resolution.sh.
#
# 1. The canonical block in provider-contract runs the script when it is at the
#    substituted path, and stops without running anything when it is not (missing file,
#    or a runtime that did not substitute ${CLAUDE_SKILL_DIR}).
# 2. The checker passes the repository and rejects each way a block can go wrong.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
CONTRACT="$ROOT/core/skills/provider-contract/SKILL.md"
fail=0
ok()  { echo "ok   - $1"; }
bad() { echo "FAIL - $1"; fail=1; }

WORK="$(mktemp -d)" || exit 2
trap 'rm -rf "$WORK"' EXIT

# --- 1. the canonical block -------------------------------------------------------
# First bash block under "### The canonical resolver".
BLOCK="$(awk '/^### The canonical resolver/{s=1} s&&/^```bash/{b=1;next} b&&/^```/{exit} b' "$CONTRACT")"
[ -n "$BLOCK" ] || { echo "FAIL - canonical block not found in provider-contract"; exit 1; }

mkdir -p "$WORK/skill/scripts"
printf '#!/usr/bin/env bash\necho ran:"$*" > "%s/marker"\n' "$WORK" > "$WORK/skill/scripts/my-script.sh"

# Substitute the way the runtime does: a literal path in place of ${CLAUDE_SKILL_DIR}.
run_block() { # $1 = value substituted for ${CLAUDE_SKILL_DIR}
  rm -f "$WORK/marker"
  printf '%s\n' "${BLOCK//\$\{CLAUDE_SKILL_DIR\}/$1}" > "$WORK/block.sh"
  (cd "$WORK" && bash "$WORK/block.sh" >"$WORK/out" 2>"$WORK/err")
}

if run_block "$WORK/skill" && [ -f "$WORK/marker" ]; then ok "runs the script at the substituted path"
else bad "runs the script at the substituted path"; fi

rm "$WORK/skill/scripts/my-script.sh"
if ! run_block "$WORK/skill" && [ ! -f "$WORK/marker" ] && grep -q 'Operation not performed' "$WORK/err"
then ok "missing script: stops, runs nothing, says not performed"
else bad "missing script: stops, runs nothing, says not performed"; fi

# Not substituted: the shell expands ${CLAUDE_SKILL_DIR} (unset) to empty.
printf 'echo should-not-run > "%s/marker"\n' "$WORK" > "$WORK/my-script.sh"
mkdir -p "$WORK/scripts"; cp "$WORK/my-script.sh" "$WORK/scripts/my-script.sh"
rm -f "$WORK/marker"
printf '%s\n' "$BLOCK" > "$WORK/block.sh"
if ! (cd "$WORK" && env -u CLAUDE_SKILL_DIR bash "$WORK/block.sh" >/dev/null 2>&1) && [ ! -f "$WORK/marker" ]
then ok "not substituted: stops and runs nothing"
else bad "not substituted: stops and runs nothing"; fi

# --- 2. the checker ---------------------------------------------------------------
REPO="$WORK/repo"
mkdir -p "$REPO/core/scripts" "$REPO/core/skills/s/references"
cp "$ROOT/core/scripts/check-skill-dir-resolution.sh" "$REPO/core/scripts/"
git -C "$REPO" init -q

GUARD='[ -f "$SKILL_DIR/$SCRIPT" ] || { echo "waggle: $SCRIPT not found in the skill directory. Operation not performed." >&2; exit 1; }'
ASSIGN='SCRIPT=scripts/x.sh; SKILL_DIR="${CLAUDE_SKILL_DIR}"'
F="$REPO/core/skills/s/SKILL.md"

check() { # $1 = name, $2 = expected exit (0 pass / 1 reject), $3 = file, $4 = body
  rm -f "$F" "$REPO/core/skills/s/references/r.md" "$REPO/core/skills/s/flow.md"
  printf '```bash\n%s\n```\n' "$4" > "$3"
  git -C "$REPO" add -A >/dev/null 2>&1
  bash "$REPO/core/scripts/check-skill-dir-resolution.sh" >"$WORK/chk" 2>&1
  rc=$?
  if [ "$rc" = "$2" ]; then ok "checker: $1"; else bad "checker: $1 (exit $rc)"; cat "$WORK/chk"; fi
}

check "accepts the canonical block" 0 "$F" "$ASSIGN
$GUARD
bash \"\$SKILL_DIR/\$SCRIPT\""
check "rejects a raw \${CLAUDE_SKILL_DIR} use" 1 "$F" 'bash ${CLAUDE_SKILL_DIR}/scripts/x.sh'
check "rejects a block without the guard" 1 "$F" "$ASSIGN
bash \"\$SKILL_DIR/\$SCRIPT\""
check "rejects a guard that does not stop the block" 1 "$F" "$ASSIGN
[ -f \"\$SKILL_DIR/\$SCRIPT\" ] || echo 'warning: script missing' >&2
bash \"\$SKILL_DIR/\$SCRIPT\""
check "rejects a guard whose message only mentions exit" 1 "$F" "$ASSIGN
[ -f \"\$SKILL_DIR/\$SCRIPT\" ] || echo 'cannot exit safely' >&2
bash \"\$SKILL_DIR/\$SCRIPT\""
check "rejects a guard that exits only a subshell" 1 "$F" "$ASSIGN
[ -f \"\$SKILL_DIR/\$SCRIPT\" ] || ( echo missing >&2; exit 1 )
bash \"\$SKILL_DIR/\$SCRIPT\""
check "rejects a guard whose group only prints exit" 1 "$F" "$ASSIGN
[ -f \"\$SKILL_DIR/\$SCRIPT\" ] || { echo exit; }
bash \"\$SKILL_DIR/\$SCRIPT\""
check "rejects a short-circuited guard" 1 "$F" "$ASSIGN
true || $GUARD
bash \"\$SKILL_DIR/\$SCRIPT\""
check "rejects a reassigned SKILL_DIR" 1 "$F" "$ASSIGN
SKILL_DIR=/somewhere/else
$GUARD
bash \"\$SKILL_DIR/\$SCRIPT\""
check "accepts a validator guard that prints JSON and exits 0" 0 "$F" "$ASSIGN
[ -f \"\$SKILL_DIR/\$SCRIPT\" ] || { printf '{\"valid\": false}\\n'; exit 0; }
bash \"\$SKILL_DIR/\$SCRIPT\""
check "rejects a use before the guard" 1 "$F" "$ASSIGN
cat \"\$SKILL_DIR/x\"
$GUARD"
check "rejects a block that never assigns SKILL_DIR" 1 "$F" 'bash "$SKILL_DIR/x.sh"'
check "rejects the retired path conversion" 1 "$F" "$ASSIGN
if [ ! -d \"\$SKILL_DIR\" ]; then _R=\"\${PWD%%/mnt/*}/mnt/.remote-plugins\"; fi
$GUARD
bash \"\$SKILL_DIR/\$SCRIPT\""
check "rejects the retired directory search" 1 "$F" "$ASSIGN
_M=\$(find \"\$_R\" -path \"*/\$SCRIPT\")
$GUARD
bash \"\$SKILL_DIR/\$SCRIPT\""
check "rejects \${CLAUDE_SKILL_DIR} in references/" 1 "$REPO/core/skills/s/references/r.md" "$ASSIGN
$GUARD
bash \"\$SKILL_DIR/\$SCRIPT\""

# A file still carrying the retired resolver may keep its clauses before the guard,
# but not an invocation.
LEGACY="$REPO/core/skills/executing-tasks/tmux-parallel.md"
mkdir -p "$(dirname "$LEGACY")"
check "rejects \${CLAUDE_SKILL_DIR} in another file of the skill" 1 "$REPO/core/skills/s/flow.md" "$ASSIGN
$GUARD
bash \"\$SKILL_DIR/\$SCRIPT\""

# A file still carrying the retired resolver may keep its clauses before the guard,
# but not an invocation.
LEGACY="$REPO/core/skills/executing-tasks/tmux-parallel.md"
mkdir -p "$(dirname "$LEGACY")"
check "legacy file: accepts the retired resolver before the guard" 0 "$LEGACY" "$ASSIGN
if [ ! -d \"\$SKILL_DIR\" ]; then _R=\"\${PWD%%/mnt/*}/mnt/.remote-plugins\"; fi
$GUARD
bash \"\$SKILL_DIR/\$SCRIPT\""
check "legacy file: rejects an invocation before the guard" 1 "$LEGACY" "$ASSIGN
bash \"\$SKILL_DIR/\$SCRIPT\"
$GUARD"
rm -f "$LEGACY"

[ "$fail" = 0 ] && echo "all passed" || { echo "some tests failed"; exit 1; }
