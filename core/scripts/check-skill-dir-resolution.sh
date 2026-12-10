#!/usr/bin/env bash
# Enforces the skill-directory resolution contract in fenced shell blocks.
#
# The runtime substitutes `${CLAUDE_SKILL_DIR}` with the skill's absolute path when a
# SKILL.md (or agent) body loads, and that path is reachable from the shell. A block that
# reaches a bundled file uses the substituted path as is, checks the file exists, and
# stops if it does not. See provider-contract SKILL.md, section "Resolving the Skill
# Directory", for the canonical form.
#
# Checked per fenced shell block. Each Bash call is a fresh process, so the *block* is
# the unit -- a check in an earlier block does not carry over.
#
#   1. NO UNCHECKED USE. `${CLAUDE_SKILL_DIR}` may appear only as
#        SCRIPT=<path>; SKILL_DIR="${CLAUDE_SKILL_DIR}"
#      This is an allowlist of one form, not a denylist of commands: a denylist would
#      have to enumerate every way a path reaches the shell (`bash`, `cd`, `source`,
#      `cat`, shell `grep`, `<` redirection, `awk -f`, `PATH` injection, or executing
#      the path with no leading command word) and would pass whichever it forgot.
#
#   2. SELF-CONTAINED. A block that uses "$SKILL_DIR" must itself assign it.
#
#   3. FAIL-CLOSED. A block that assigns it must carry the guard
#        [ -f "$SKILL_DIR/$SCRIPT" ] || { ...; exit <n>; }
#      before any use, and the failure branch must `exit`, unless the block declares
#      `# waggle-ci: fail-open`.
#
#   4. NO SEARCH, NO REWRITE. The block must not reassign SKILL_DIR, nor convert or
#      search for the directory (the retired `/mnt/.remote-plugins` conversion and
#      `find` fallback). The substituted path is used as is; a missing file stops the
#      block.
#
#   5. NOT IN REFERENCES. `${CLAUDE_SKILL_DIR}` is not substituted inside
#      `references/*`, so a shell block there must not use it.
#
# A site that must fail OPEN instead (a best-effort convenience step, never a check or
# a write) declares itself with a `# waggle-ci: fail-open` comment inside the block.
#
# Only fenced shell blocks are inspected, because only those are executed. Prose naming
# a forbidden pattern is fine, as are comments inside a block.
set -uo pipefail
cd "$(dirname "$0")/../.." || exit 2

python3 - "$@" <<'PY'
import pathlib, re, subprocess, sys


def target_files():
    """Markdown files git tracks, or every .md file when git is unavailable.

    Scoping to tracked files matters for local runs: a contributor may keep
    untracked or locally-excluded notes in the tree -- a design document quoting an
    abbreviated resolver, for instance -- which CI never sees because it clones. A
    naive walk fails on those and makes the check useless as a local pre-commit
    step, which is the moment it is most valuable.
    """
    try:
        out = subprocess.run(['git', 'ls-files', '-z', '--', '*.md'],
                             capture_output=True, text=True, check=True).stdout
        return sorted(pathlib.Path(n) for n in out.split('\0') if n)
    except (OSError, subprocess.CalledProcessError):
        return sorted(pathlib.Path('.').rglob('*.md'))

SHELL_FENCE = re.compile(r'^\s*```(bash|sh|shell|console)\s*$')
FENCE_END   = re.compile(r'^\s*```\s*$')
CANONICAL   = re.compile(r'^\s*SCRIPT=(\S+); SKILL_DIR="\$\{CLAUDE_SKILL_DIR\}"\s*$')
COMMENT     = re.compile(r'^\s*#')
USES_SD     = re.compile(r'\$\{?SKILL_DIR\b')
FAIL_OPEN   = '# waggle-ci: fail-open'


def strip_comment(line):
    """Drop a trailing shell comment, leaving the code.

    A bare `#` split is wrong here: the resolver itself contains `#` inside
    `${SKILL_DIR#*/plugin_}`, which is the clause most worth checking. A comment `#`
    is one that starts a word -- at line start or after whitespace -- while outside
    quotes and outside `${...}`. Track those three states and cut at the first such
    `#`, so a fragment hidden in a trailing comment cannot pass for real code.
    """
    sq = dq = False
    depth = 0
    prev = ' '
    for i, c in enumerate(line):
        if sq:
            if c == "'":
                sq = False
        elif dq:
            if c == '\\':
                prev = c
                continue
            if c == '"':
                dq = False
            elif c == '{' and prev == '$':
                depth += 1
            elif c == '}' and depth:
                depth -= 1
        elif c == "'":
            sq = True
        elif c == '"':
            dq = True
        elif c == '{' and prev == '$':
            depth += 1
        elif c == '}' and depth:
            depth -= 1
        elif c == '#' and depth == 0 and (prev.isspace() or i == 0):
            return line[:i]
        prev = c
    return line

# Fragments of the retired multi-tier resolver (path conversion + scoped search).
# A block carrying any of them searches for the directory instead of using the
# substituted path.
OBSOLETE = [
    ('path conversion', '.remote-plugins'),
    ('path conversion', '${PWD%%/mnt/*}'),
    ('path conversion', '${SKILL_DIR#*/plugin_}'),
    ('directory search', 'find "$_R'),
]
# Files that still carry the retired resolver because they are being removed in
# parallel work (tmux dispatch, SQLite provider). Drop each entry once its file is gone.
LEGACY_RESOLVER_FILES = {
    'core/skills/executing-tasks/tmux-parallel.md',
    'providers/sqlite/skills/sqlite-provider/SKILL.md',
}
# The retired resolver's own tests on $SKILL_DIR, which precede the guard in a legacy
# block. Only these lines are exempt from the guard-before-use rule there.
LEGACY_RESOLVER_CLAUSES = [
    '[ ! -d "$SKILL_DIR" ]', '*/plugin_*)', '${SKILL_DIR#*/plugin_}',
    '[ ! -f "$SKILL_DIR/$SCRIPT" ]', 'SKILL_DIR="${_M%/$SCRIPT}"',
]
GUARD = '[ -f "$SKILL_DIR/$SCRIPT" ] ||'
# The guard's failure branch must end the block. A validator may print its
# `valid: false` JSON and `exit 0`; a warning that lets the block continue is not a guard.
QUOTED = re.compile(r"'[^']*'|\"(?:\\.|[^\"\\])*\"")
GUARD_GROUP = re.compile(r'^\{.*;\s*exit(?:\s+\d+)?\s*;?\s*\}\s*$')
REASSIGN = re.compile(r'(?:^|[;&|{(]\s*|\s)SKILL_DIR=')


def guard_stops(line):
    """True when the code after `||` is a brace group that runs `exit` (not the word in a message)."""
    tail = line.split('||', 1)[1].strip() if '||' in line else ''
    # A brace group runs in this shell; `( ... exit 1 )` would only leave a subshell.
    # The group's last statement must be `exit [n]`, so nothing after the guard can run.
    return bool(GUARD_GROUP.match(QUOTED.sub("''", tail)))

problems = []
def flag(path, line, msg, detail=''):
    problems.append((path, line, msg, detail))

for path in target_files():
    if any(p in ('.git', 'node_modules', '.claude') for p in path.parts):
        continue
    if path.name == 'CHANGELOG.md':
        continue
    if not path.is_file():
        continue

    lines = path.read_text().split('\n')
    in_shell = False
    block, start = [], 0
    for n, line in enumerate(lines + [None], 1):
        if line is None:
            break
        if not in_shell:
            if SHELL_FENCE.match(line):
                in_shell, block, start = True, [], n
            continue
        if not FENCE_END.match(line):
            block.append((n, line))
            continue
        in_shell = False

        body = '\n'.join(l for _, l in block)
        # Comments must not satisfy the completeness or guard checks: a block that
        # deletes the resolver but describes it in a comment is still gutted.
        code = '\n'.join(strip_comment(l) for _, l in block if not COMMENT.match(l))
        assigns = [(n, m) for n, l in block for m in [CANONICAL.match(l)] if m]

        # Only a SKILL.md (or agent) body is substituted; any other file in a skill is
        # read as-is, like references/.
        in_references = 'references' in path.parts or (
            'skills' in path.parts and path.name != 'SKILL.md'
            and path.as_posix() not in LEGACY_RESOLVER_FILES)

        # (1) no unchecked use; (5) not in references
        for n, l in block:
            if 'CLAUDE_SKILL_DIR' not in l or COMMENT.match(l):
                continue
            if in_references:
                flag(path, n, '${CLAUDE_SKILL_DIR} in a shell block outside SKILL.md '
                     '(not substituted there; launch the script from SKILL.md)', l.strip())
            elif not CANONICAL.match(l):
                flag(path, n, 'unchecked ${CLAUDE_SKILL_DIR} in a shell block', l.strip())

        uses = [n for n, l in block
                if USES_SD.search(l) and not CANONICAL.match(l) and not COMMENT.match(l)]

        # (2) self-contained
        if uses and not assigns:
            flag(path, uses[0],
                 'uses "$SKILL_DIR" but this block never resolves it '
                 '(a resolver in an earlier block does not carry over)')
            continue
        if not assigns:
            continue

        first_assign = assigns[0][0]
        if uses and min(uses) < first_assign:
            flag(path, min(uses), 'uses "$SKILL_DIR" before the resolver assigns it')

        # (4) no search, no rewrite of the substituted path
        if path.as_posix() not in LEGACY_RESOLVER_FILES:
            for n, l in block:
                if COMMENT.match(l) or CANONICAL.match(l):
                    continue
                if REASSIGN.search(strip_comment(l)):
                    flag(path, n, 'reassigns SKILL_DIR -- the guard must check the '
                         'substituted path itself', l.strip())
            for label, frag in OBSOLETE:
                if frag in code:
                    flag(path, first_assign,
                         'retired resolver %s -- use the substituted path as is' % label,
                         frag)

        # FAIL_OPEN is itself a comment, so it is matched against the full body.
        if FAIL_OPEN in body:
            continue

        guard_lines = [n for n, l in block
                       if not COMMENT.match(l)
                       and strip_comment(l).lstrip().startswith(GUARD)
                       and guard_stops(strip_comment(l))]
        if not guard_lines:
            flag(path, first_assign,
                 'no fail-closed guard (expected %s ... exit), and the block does not '
                 'declare "%s"' % (GUARD, FAIL_OPEN))
            continue

        # The guard must precede the real use. In a legacy block the retired
        # resolver's own tests on $SKILL_DIR also precede it; they are not a use.
        guard = guard_lines[0]
        for n, l in block:
            if CANONICAL.match(l) or COMMENT.match(l):
                continue
            l = strip_comment(l)
            if n >= guard or not USES_SD.search(l):
                continue
            if (path.as_posix() in LEGACY_RESOLVER_FILES
                    and any(frag in l for frag in LEGACY_RESOLVER_CLAUSES)):
                continue
            flag(path, n,
                 'uses "$SKILL_DIR" at line %d, before the fail-closed guard at line '
                 '%d -- the operation could run against an unchecked path' % (n, guard))

if problems:
    print("Skill-directory resolution contract violated (%d problem(s)):\n"
          % len(problems))
    for path, n, msg, detail in problems:
        print("  %s:%d\n    %s" % (path, n, msg))
        if detail:
            print("      %s" % detail)
    print('\nInside a shell block, ${CLAUDE_SKILL_DIR} may appear only as:')
    print('    SCRIPT=<path>; SKILL_DIR="${CLAUDE_SKILL_DIR}"')
    print('followed by the fail-closed guard  %s  in the SAME block as the use,' % GUARD)
    print('and never in a references/ file. Canonical form:')
    print('  core/skills/provider-contract/SKILL.md')
    print('  section "Resolving the Skill Directory"')
    sys.exit(1)

print("OK: every shell block that touches the skill directory checks the "
      "substituted path in-block and fails closed.")
PY
