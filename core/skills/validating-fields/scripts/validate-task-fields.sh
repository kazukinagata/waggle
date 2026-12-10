#!/usr/bin/env bash
# Deterministic field validation for task status transitions.
#
# Usage: validate-task-fields.sh <target_status> <task_json_file>
#
# Arguments:
#   target_status  — Status being transitioned TO: Ready, In Progress, Blocked, Done, Cancelled
#   task_json_file — Path to JSON file in canonical flat format (see SKILL.md)
#
# Output:
#   JSON: { valid: bool, target_status: str, errors: [...], warnings: [...] }
#   Exit code: always 0 (check .valid in output)

set -euo pipefail

TARGET_STATUS="${1:?Usage: validate-task-fields.sh <target_status> <task_json_file>}"
TASK_FILE="${2:?Usage: validate-task-fields.sh <target_status> <task_json_file>}"

if [ ! -f "$TASK_FILE" ]; then
  echo "{\"valid\":false,\"target_status\":\"${TARGET_STATUS}\",\"errors\":[{\"field\":\"input\",\"rule\":\"file_exists\",\"message\":\"Task file not found: ${TASK_FILE}\"}],\"warnings\":[]}"
  exit 0
fi

if ! command -v jq &>/dev/null; then
  echo "Error: jq is required but not installed." >&2
  exit 1
fi

# Load code-task keywords from the sibling config file. We pipe-join them
# into a single alternation so jq can match them in a word-boundary regex.
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CODE_KEYWORDS_FILE="${SCRIPT_DIR}/../config/code-task-keywords.txt"
if [ -f "$CODE_KEYWORDS_FILE" ]; then
  CODE_KEYWORDS_PATTERN="$(grep -v '^#' "$CODE_KEYWORDS_FILE" | grep -v '^$' | sed 's/ /\\s*/g' | paste -sd'|' -)"
else
  CODE_KEYWORDS_PATTERN=""
fi

RESULT=$(jq --arg target "$TARGET_STATUS" --arg code_keywords "$CODE_KEYWORDS_PATTERN" '
  # Helper: reserved placeholder detection (protocol reserved prefixes).
  # Layer 1 is structural-only (v3.0.0): language-independent checks a script can
  # decide exactly. Semantic quality (verifiability, groundedness) is owned entirely
  # by Layer 2 (task-quality-reviewer-agent) — a keyword heuristic cannot judge it
  # and demonstrably rejects well-specified non-English ACs.
  def has_reserved_placeholder:
    test("\\[(DRAFT-AC|DRAFT-EP|NEEDS-REFINE|INFERRED)\\]");

  # Read canonical flat fields
  (.description // "") as $desc |
  (.acceptanceCriteria // "") as $ac |
  (.executionPlan // "") as $plan |
  (.issuer // false) as $has_issuer |
  (.assigneeCount // 0) as $assignee_count |
  (.priority // null) as $priority |
  (.executor // null) as $executor |
  # Executor says who does the task: "ai" or "human". Values from before 6.0.0 named
  # a runtime (cli / claude-code / claude-desktop / cowork); they are read as "ai" so
  # stored data keeps working until it is rewritten.
  ($executor == "ai" or $executor == "cli" or $executor == "claude-code" or $executor == "claude-desktop" or $executor == "cowork") as $is_ai |
  ($executor == "cli" or $executor == "claude-code" or $executor == "claude-desktop" or $executor == "cowork") as $is_legacy_executor |
  (.workingDirectory // "") as $workdir |
  (.branch // "") as $branch |
  (.agentOutput // "") as $agent_output |
  (.errorMessage // "") as $error_msg |
  (.parentTaskId // null) as $parent_task_id |
  (.hasChildren // false) as $has_children |
  (.createdAt // null) as $created_at |
  (.repository // "") as $repository |
  (.qualityVerdict // "") as $verdict |

  # Agent Output on Done becomes a hard error for tasks created on or after
  # this date. Tasks created before this date are grandfathered: empty Agent
  # Output remains a warning for them so we do not retroactively invalidate
  # historical Done tasks.
  "2026-04-14" as $agent_output_required_from |
  ($created_at != null and ($created_at | split("T")[0]) < $agent_output_required_from) as $is_legacy_task |

  # Collect errors and warnings
  [] as $errors | [] as $warnings |

  # --- Hierarchy check (defense-in-depth) ---
  (if $parent_task_id != null and $has_children == true
   then $errors + [{"field":"Parent Task","rule":"hierarchy_2level","message":"This task has subtasks and cannot itself be a subtask (2-level limit)."}]
   else $errors end) as $errors |

  # --- Common checks ---
  (if ($desc | length) == 0
   then $errors + [{"field":"Description","rule":"required_non_empty","message":"Description is required."}]
   else $errors end) as $errors |

  # --- Multi-assignee check (all statuses) ---
  (if $assignee_count > 1
   then $warnings + [{"field":"Assignee","rule":"single_assignee","message":"Multiple people detected in Assignee (\($assignee_count)). Waggle enforces single-assignee per task. Consider splitting into separate tasks."}]
   else $warnings end) as $warnings |

  # --- Status-specific checks ---
  (if $target == "Ready" or $target == "In Progress" then
    # Description length
    (if ($desc | length) > 0 and ($desc | length) < 50
     then $errors + [{"field":"Description","rule":"min_length","message":"Description is too short (< 50 chars). Elaborate on what needs to be done."}]
     else $errors end) as $errors |
    # AC required + no reserved placeholder
    (if ($ac | length) == 0
     then $errors + [{"field":"Acceptance Criteria","rule":"required_non_empty","message":"Acceptance Criteria is required for \($target) status."}]
     elif ($ac | has_reserved_placeholder)
     then $errors + [{"field":"Acceptance Criteria","rule":"placeholder_present","message":"Acceptance Criteria still contains a reserved placeholder ([DRAFT-AC] / [DRAFT-EP] / [NEEDS-REFINE] / [INFERRED]). Resolve it (e.g. via planning-tasks) before promoting to \($target)."}]
     else $errors end) as $errors |
    # Execution Plan required + no reserved placeholder
    (if ($plan | length) == 0
     then $errors + [{"field":"Execution Plan","rule":"required_non_empty","message":"Execution Plan is required for \($target) status."}]
     elif ($plan | has_reserved_placeholder)
     then $errors + [{"field":"Execution Plan","rule":"placeholder_present","message":"Execution Plan still contains a reserved placeholder ([DRAFT-AC] / [DRAFT-EP] / [NEEDS-REFINE] / [INFERRED]). Resolve it (e.g. via planning-tasks) before promoting to \($target)."}]
     else $errors end) as $errors |
    # Quality Verdict integrity (format-level). A promotion to Ready / In Progress must
    # carry a verdict produced by a real reviewing-quality run. We reject a hand-authored
    # or fabricated verdict deterministically: the verdict string must match the cache
    # format, and a non-hex / mnemonic hash (e.g. "line0612a") or a non-PASS verdict at
    # Ready+ is invalid. The content-hash match (hash == sha256 over the normalized review
    # input) is verified by the org-layer hook; here we enforce the shape, the PASS
    # requirement, and the format version so every backing provider gets the same baseline.
    #
    # Format version v3 (6.1.0): v2 plus rp=<review perspective id>, written only while a
    # review perspective of the installation is active. Accepted wherever v2 is. Whether rp= is
    # the CURRENT perspective is not checked here — only the plugin that owns the
    # perspective knows the current id, so it enforces that at Ready.
    #
    # Format version (v4.0.0): a v2 verdict is one produced under the six-axis rubric and
    # hashed over the normalized review input (which now includes reviewer-visible Context
    # and a rubric identifier). A v1 verdict predates both.
    #   - Ready requires v2 (or v3, above): this is where a task first claims "an executor can start
    #     without asking back", and under v1 that claim was never checked for fidelity.
    #   - In Progress and beyond still accept v1 during the migration window. Dispatch is
    #     cache-only and cannot fall back to a live review, so rejecting v1 there would
    #     make every already-Ready task undispatchable. The daily health check and
    #     monitoring re-review v1 Ready+ tasks progressively instead.
    #   - Exactly these versions are defined (v1, v2, v3), so anything else (v0, v4, ...) is
    #     rejected at every gate. The shape regex deliberately accepts any v[0-9]+ because
    #     the cache format requires parsers to tolerate unknown TRAILING keys, not unknown
    #     VERSIONS. The hash behind an unknown version was computed over an unknown
    #     input, so accepting it would admit a verdict nobody can recompute or verify.
    # Forward/backward-compat: the format allows zero or more trailing "<key>=<value>"
    # tokens after the version literal — per cache-format.md a parser MUST NOT reject a
    # line solely for unknown trailing keys. This also keeps legacy v2.x lines parseable:
    # the retired suppressed-until key (suppression removed in v3.0.0) parses as an
    # unknown trailing key and carries no semantics. The hash class stays lowercase 8-hex per spec (the
    # producer is sha256sum | cut, always lowercase), which is what rejects mnemonics.
    (if ($verdict | test("\\S")) and (($verdict | test("^(PASS|NEEDS_REFINEMENT|REJECT)\\s+hash=[0-9a-f]{8}\\s+@\\S+\\s+v[0-9]+(\\s+\\S+=\\S+)*\\s*$")) | not)
     then $errors + [{"field":"Quality Verdict","rule":"verdict_format","message":"Quality Verdict is malformed. Expected \"<PASS|NEEDS_REFINEMENT|REJECT> hash=<8 lowercase hex> @<iso8601> v2\" (or \"... v3 rp=<perspective id>\"), where hash is the first 8 lowercase hex chars of sha256 over the normalized review input (Title|Description|AC|EP|reviewer-visible Context|rubric id). A hand-authored / fabricated verdict (e.g. a non-hex mnemonic hash like \"line0612a\") is rejected — run reviewing-quality to produce it."}]
     elif ($verdict | test("\\S")) and (($verdict | test("^PASS\\b")) | not)
     then $errors + [{"field":"Quality Verdict","rule":"verdict_not_pass","message":"\($target) requires a PASS Quality Verdict, but a non-PASS verdict was supplied. Refine the task and re-run reviewing-quality until it passes, or keep the task at Backlog."}]
     elif ($verdict | test("\\S")) and $target == "Ready" and (($verdict | test("^\\S+\\s+hash=\\S+\\s+@\\S+\\s+v[23]\\b")) | not)
     then $errors + [{"field":"Quality Verdict","rule":"verdict_stale_format","message":"Ready requires a v2 or v3 Quality Verdict (six-axis rubric, hashed over the normalized review input). The supplied verdict is neither — a v1 verdict predates that rubric and was never evaluated on Fidelity. Re-run reviewing-quality to produce a current verdict. Note: In Progress and beyond still accept a legacy v1 PASS during the migration window, so an already-Ready task keeps dispatching."}]
     elif ($verdict | test("\\S")) and (($verdict | test("^\\S+\\s+hash=\\S+\\s+@\\S+\\s+v[123]\\b")) | not)
     then $errors + [{"field":"Quality Verdict","rule":"verdict_unknown_version","message":"Quality Verdict carries an unrecognized format version. Exactly three are defined: v2 and v3 (current; v3 records the review perspective) and v1 (legacy, accepted at In Progress and beyond during the migration window). An unknown version cannot be interpreted — its hash was computed over an unknown input, so treating it as valid would accept a verdict nobody can verify. Re-run reviewing-quality to produce a current verdict."}]
     # v3 carries the review perspective in rp=, a defined field rather than an ignorable
     # trailing key: exactly one, shaped [a-z0-9][a-z0-9-]{0,39} (which includes the
     # reserved worthiness-skip value "skip"). Missing, duplicated, or malformed means the
     # line does not say which perspective it was produced under, so it cannot be checked.
     elif ($verdict | test("\\S")) and ($verdict | test("^\\S+\\s+hash=\\S+\\s+@\\S+\\s+v3\\b"))
          and (($verdict | capture("\\s+v3(?<rest>[\\s\\S]*)$").rest | [scan("\\S+")] | map(select(startswith("rp="))))
               | (length != 1) or ((.[0][3:] | test("^[a-z0-9][a-z0-9-]{0,39}$")) | not))
     then $errors + [{"field":"Quality Verdict","rule":"verdict_perspective_malformed","message":"A v3 Quality Verdict must carry exactly one rp=<review perspective id> ([a-z0-9][a-z0-9-]{0,39}, or skip). This one is missing it, repeats it, or has a malformed value. Re-run reviewing-quality to produce the verdict; never edit the rp= value by hand."}]
     else $errors end) as $errors |
    # In Progress: Executor required
    (if $target == "In Progress" then
      (if $executor == null
       then $errors + [{"field":"Executor","rule":"required_set","message":"Executor must be set before dispatch."}]
       else $errors end) as $errors |
      (if $executor != null and ($is_ai | not) and $executor != "human"
       then $errors + [{"field":"Executor","rule":"unknown_value","message":"Executor must be \"ai\" or \"human\" (got \"\($executor)\")."}]
       else $errors end) as $errors |
      $errors
     else $errors end) as $errors |
    # Warnings
    (if $has_issuer == false
     then $warnings + [{"field":"Issuer","rule":"recommended","message":"Issuer is empty. Consider setting it manually."}]
     else $warnings end) as $warnings |
    (if $assignee_count == 0
     then $warnings + [{"field":"Assignee","rule":"recommended","message":"Assignee is empty. Issuer provides fallback ownership."}]
     else $warnings end) as $warnings |
    (if $priority == null
     then $warnings + [{"field":"Priority","rule":"recommended","message":"Priority is not set."}]
     else $warnings end) as $warnings |
    # No verdict supplied: not a hard error here (the verdict may be written in a
    # separate update, or enforced by the org-layer hook), but Ready+ should carry a
    # fresh reviewing-quality PASS produced in this session.
    (if ($verdict | test("\\S")) | not
     then $warnings + [{"field":"Quality Verdict","rule":"verdict_recommended","message":"No Quality Verdict supplied for \($target). A fresh reviewing-quality PASS should be produced and written in the same update as the Status change."}]
     else $warnings end) as $warnings |
    (if $is_legacy_executor
     then $warnings + [{"field":"Executor","rule":"legacy_value","message":"Executor \"\($executor)\" is a value from before waggle 6.0.0 and is read as \"ai\". Write \"ai\" when you next update this task."}]
     else $warnings end) as $warnings |
    (if $target == "In Progress" and $is_ai and ($workdir | length) > 0 and ($branch | length) == 0
     then $warnings + [{"field":"Branch","rule":"recommended","message":"Branch is not set. Task will run on current branch."}]
     else $warnings end) as $warnings |
    # Working Directory warning for AI code tasks at Ready.
    # We heuristically check whether description, AC, or plan mention any
    # code-related keyword from config/code-task-keywords.txt. This is a
    # best-effort nudge only: an empty Working Directory is valid and means the
    # task can run anywhere.
    (if $target == "Ready"
        and $is_ai
        and ($workdir | length) == 0
        and ($code_keywords | length) > 0
        and (($desc + " " + $ac + " " + $plan) | test("\\b(" + $code_keywords + ")\\b"; "i"))
     then $warnings + [{"field":"Working Directory","rule":"recommended_code_task","message":"Working Directory is not set. This looks like code work; without a Working Directory the task will run wherever it is picked up — set it if the work needs a particular folder."}]
     else $warnings end) as $warnings |
    # Repository recommendation for AI code tasks at Ready.
    (if $target == "Ready"
        and $is_ai
        and ($repository | length) == 0
        and ($code_keywords | length) > 0
        and (($desc + " " + $ac + " " + $plan) | test("\\b(" + $code_keywords + ")\\b"; "i"))
     then $warnings + [{"field":"Repository","rule":"recommended_code_task","message":"Repository is not set. Consider adding the source repository URL for code tasks."}]
     else $warnings end) as $warnings |
    {"errors": $errors, "warnings": $warnings}

  elif $target == "Blocked" then
    (if ($ac | length) == 0
     then $errors + [{"field":"Acceptance Criteria","rule":"required_non_empty","message":"AC is required even for Blocked tasks. Define what completion looks like."}]
     else $errors end) as $errors |
    (if $has_issuer == false
     then $warnings + [{"field":"Issuer","rule":"recommended","message":"Issuer is empty."}]
     else $warnings end) as $warnings |
    (if ($error_msg | length) == 0
     then $warnings + [{"field":"Error Message","rule":"recommended","message":"Error Message is empty. Document why this task is blocked."}]
     else $warnings end) as $warnings |
    {"errors": $errors, "warnings": $warnings}

  elif $target == "Done" then
    # Helper: is this an AI executor task with empty Agent Output?
    ($is_ai and ($agent_output | length) == 0) as $ai_missing_output |
    # Legacy tasks keep it as a warning; new tasks get a hard error.
    (if $ai_missing_output and $is_legacy_task
     then $warnings + [{"field":"Agent Output","rule":"legacy_recommended","message":"Agent Output is empty for AI executor (legacy task — created before \($agent_output_required_from), not enforced)."}]
     else $warnings end) as $warnings |
    (if $ai_missing_output and ($is_legacy_task | not)
     then $errors + [{"field":"Agent Output","rule":"required_for_ai_done","message":"Agent Output is required for AI executor tasks transitioning to Done. Record execution results before completing."}]
     else $errors end) as $errors |
    {"errors": $errors, "warnings": $warnings}

  elif $target == "Cancelled" then
    {"errors": $errors, "warnings": $warnings}

  else
    {"errors": $errors, "warnings": $warnings}
  end) as $result |

  {
    "valid": ($result.errors | length == 0),
    "target_status": $target,
    "errors": $result.errors,
    "warnings": $result.warnings
  }
' "$TASK_FILE")

echo "$RESULT"
