#!/usr/bin/env bash
# Analyze Notion task data and produce a JSON health report.
#
# Usage: analyze-tasks.sh <mode> <target_user_id> <target_user_name> <tasks_json> <blocked_json>
#
# Arguments:
#   mode             — "user" (filter by assignee) or "all" (no filter)
#   target_user_id   — UUID of the target user (ignored when mode=all)
#   target_user_name — Display name for the report header
#   tasks_json       — Path to JSON file with target tasks {"results": [...]}
#   blocked_json     — Path to JSON file with all Blocked tasks {"results": [...]}
#
# Output:
#   JSON object with sections: target, generated_at, age, quality, blocked, executor_ratio, acknowledgment

set -euo pipefail

MODE="${1:?Usage: analyze-tasks.sh <mode> <target_user_id> <target_user_name> <tasks_json> <blocked_json>}"
TARGET_ID="${2:-}"
TARGET_NAME="${3:?target_user_name required}"
TASKS_FILE="${4:?tasks_json path required}"
BLOCKED_FILE="${5:?blocked_json path required}"

if ! command -v jq &>/dev/null; then
  echo "Error: jq is required but not installed." >&2
  exit 1
fi

for f in "$TASKS_FILE" "$BLOCKED_FILE"; do
  if [ ! -f "$f" ]; then
    echo "Error: File not found: $f" >&2
    exit 1
  fi
done

# Merge task data and blocked data, then run full analysis in a single jq call.
jq -n \
  --arg mode "$MODE" \
  --arg target_id "$TARGET_ID" \
  --arg target_name "$TARGET_NAME" \
  --slurpfile tasks "$TASKS_FILE" \
  --slurpfile blocked "$BLOCKED_FILE" \
'
# Helper: extract flat task record from a Notion page object
def extract_task:
  (.properties["Acceptance Criteria"].rich_text // [] | map(.plain_text) | join("")) as $ac_text |
  (.properties["Execution Plan"].rich_text // [] | map(.plain_text) | join("")) as $ep_text |
  (.properties["Quality Verdict"].rich_text // [] | map(.plain_text) | join("")) as $verdict_text |
  (.properties.Title.title[0].plain_text // "Untitled") as $title_text |
  {
    id: .id,
    url: .url,
    title: $title_text,
    status: (.properties.Status.select.name // "N/A"),
    priority: (.properties.Priority.select.name // "N/A"),
    executor: (.properties.Executor.select.name // "N/A"),
    created: .created_time,
    assignee: [.properties.Assignee.people[]? | .name // .id],
    has_description: ((.properties.Description.rich_text | length) > 0),
    has_ac: ((.properties["Acceptance Criteria"].rich_text | length) > 0),
    has_plan: ((.properties["Execution Plan"].rich_text | length) > 0),
    has_agent_output: ((.properties["Agent Output"].rich_text | length) > 0),
    has_assignee: ((.properties.Assignee.people | length) > 0),
    has_executor: ((.properties.Executor.select.name // null) != null),
    has_issuer: ((.properties.Issuer.created_by.id // null) != null),
    has_priority: ((.properties.Priority.select.name // null) != null),
    has_acknowledged_at: ((.properties["Acknowledged At"].date.start // null) != null),
    issuer_ids: [.properties.Issuer.created_by.id // empty],
    assignee_ids: [.properties.Assignee.people[]? | .id],
    ac_text: $ac_text,
    ep_text: $ep_text,
    # Which field the reserved placeholder was found in, so the report can preview
    # the line that actually needs work. AC is named when both match.
    placeholder_field: (
      if (($ac_text // "") | test("\\[(DRAFT-AC|DRAFT-EP|NEEDS-REFINE|INFERRED)\\]"; "i")) then "Acceptance Criteria"
      elif (($ep_text // "") | test("\\[(DRAFT-AC|DRAFT-EP|NEEDS-REFINE|INFERRED)\\]"; "i")) then "Execution Plan"
      else null end
    ),
    # Verdict shape only: is the line well-formed, is it a PASS, which format
    # version. Deliberately NOT the content hash — see the Ready Health Score note
    # in SKILL.md.
    #
    # The full cache-line shape is required before the verdict word or the version
    # is trusted, using the same pattern Layer 1 enforces (lowercase 8-hex hash and
    # all). Reading "PASS" and "v2" out of a line independently would count a
    # hand-typed `PASS hash=nope @x v2` as healthy — and a verdict typed into the
    # provider UI is exactly the bypass this report exists to surface.
    has_verdict: ((($verdict_text // "") | test("\\S"))),
    verdict_wellformed: (($verdict_text // "") | test("^(PASS|NEEDS_REFINEMENT|REJECT)\\s+hash=[0-9a-f]{8}\\s+@\\S+\\s+v[0-9]+(\\s+\\S+=\\S+)*\\s*$")),
    verdict_is_pass: (
      (($verdict_text // "") | test("^(PASS|NEEDS_REFINEMENT|REJECT)\\s+hash=[0-9a-f]{8}\\s+@\\S+\\s+v[0-9]+(\\s+\\S+=\\S+)*\\s*$"))
      and (($verdict_text // "") | test("^PASS\\b"))
    ),
    verdict_version: (
      if (($verdict_text // "") | test("^(PASS|NEEDS_REFINEMENT|REJECT)\\s+hash=[0-9a-f]{8}\\s+@\\S+\\s+v[0-9]+(\\s+\\S+=\\S+)*\\s*$"))
      then ((($verdict_text // "") | capture("\\s+v(?<v>[0-9]+)\\b") | .v | select(test("^[1-9][0-9]*$")) | tonumber)? // null)
      else null end
    ),
    # A v3 line must carry exactly one well-formed rp=<review perspective id> (the
    # same rule validation applies). Lines of other versions are not judged here.
    verdict_rp_ok: (
      ($verdict_text // "") as $t |
      if ($t | test("^\\S+\\s+hash=\\S+\\s+@\\S+\\s+v3\\b"))
      then ($t | capture("\\s+v3(?<rest>[\\s\\S]*)$").rest | [scan("\\S+")] | map(select(startswith("rp="))))
           | (length == 1) and (.[0][3:] | test("^[a-z0-9][a-z0-9-]{0,39}$"))
      else true end
    ),
    # Quality debt signals:
    # - Reserved placeholder: AC *or* EP contains any protocol-reserved string,
    #   left after a flow that was never finished. All four block Ready+ at
    #   Layer 1, so all four are debt — testing only "[DRAFT" in AC missed a
    #   [NEEDS-REFINE] or [INFERRED] line, and missed everything sitting in EP.
    has_draft_ac: ((($ac_text // "") + " " + ($ep_text // "")) | test("\\[(DRAFT-AC|DRAFT-EP|NEEDS-REFINE|INFERRED)\\]"; "i")),
    # - Test task: title matches common patterns for scratch/test placeholders
    #   ("Test task — delete me", "delete me", "WIP delete", bare "Test task").
    #   Anchored so legitimate titles like "Unit test for DELETE endpoint" do
    #   not match.
    tags: [.properties.Tags.multi_select[]? | .name],
    # - Likely non-task: a calendar-like title with next to no content, i.e. an
    #   event that ended up on the board (typed into the provider UI, or created
    #   by skipping the worthiness prompt).
    is_likely_non_task: (
      ($title_text | test("(MTG|定例|参加|meetup|meeting)"; "i"))
      and ((.properties.Description.rich_text // [] | map(.plain_text) | join("") | length) < 100)
      and ($ac_text == "") and ($ep_text == "")
    ),
    is_test_task: ($title_text | test("^(test\\s*task\\s*[—\\-–]\\s*(delete\\s*me|wip)|delete\\s*me$|wip\\s*delete|test\\s*task$)"; "i"))
  };

# Helper: compute age in days from ISO timestamp (handles .000Z milliseconds)
def age_days:
  (now - (. | sub("\\.[0-9]+Z$"; "Z") | fromdateiso8601)) / 86400 | floor;

# Extract all tasks
($tasks[0].results | map(extract_task)) as $all_tasks |

# Extract blocked tasks (deduplicated with $all_tasks)
($blocked[0].results | map(extract_task)) as $blocked_raw |
([$all_tasks[], $blocked_raw[]] | unique_by(.id) | map(select(.status == "Blocked"))) as $all_blocked |

# Add age_days to each task
($all_tasks | map(. + { age_days: (.created | age_days) })) as $tasks_aged |
($all_blocked | map(. + { age_days: (.created | age_days) })) as $blocked_aged |

# === Dimension 1: Task Age ===
($tasks_aged
  | map(select(.status != "N/A"))
  | group_by(.status)
  | map({
      status: .[0].status,
      count: length,
      avg_days: ((map(.age_days) | add) / length | . * 10 | floor / 10),
      min_days: (map(.age_days) | min),
      max_days: (map(.age_days) | max)
    })
  | sort_by(.status)
) as $age_by_status |

($tasks_aged
  | map(select(.status != "Done"))
  | sort_by(-.age_days)
  | .[:10]
  | map({title: .title, status: .status, priority: .priority, age_days: .age_days})
) as $top_stagnating |

# === Dimension 2: Task Quality ===
# Required fields per status:
#   Ready: Description, Acceptance Criteria, Execution Plan, Assignee
#   In Progress: Description, Acceptance Criteria, Execution Plan, Assignee, Executor
#   In Review: Acceptance Criteria, Execution Plan
#   Backlog: Description, Assignee (recommended)
#   Done: Agent Output (for AI-executed tasks)
def pct($field; $total):
  if $total == 0 then null
  else (($field * 1000 / $total | floor) / 10) end;

($tasks_aged
  | group_by(.status)
  | map(
      .[0].status as $st | length as $n |
      {
        status: $st,
        count: $n,
        description_pct: pct(map(select(.has_description)) | length; $n),
        ac_pct: pct(map(select(.has_ac)) | length; $n),
        plan_pct: pct(map(select(.has_plan)) | length; $n),
        assignee_pct: pct(map(select(.has_assignee)) | length; $n),
        executor_pct: pct(map(select(.has_executor)) | length; $n),
        issuer_pct: pct(map(select(.has_issuer)) | length; $n)
      }
    )
  | sort_by(.status)
) as $quality_by_status |

# Tasks missing required fields based on their status
($tasks_aged
  | map(select(.status != "Done"))
  | map(
      . as $t |
      (
        if $t.status == "Ready" or $t.status == "In Progress" then
          (
            (if $t.has_description | not then ["Description"] else [] end) +
            (if $t.has_ac | not then ["Acceptance Criteria"] else [] end) +
            (if $t.has_plan | not then ["Execution Plan"] else [] end) +
            (if $t.has_assignee | not then ["Assignee"] else [] end) +
            (if ($t.status == "In Progress") and ($t.has_executor | not) then ["Executor"] else [] end) +
            (if $t.has_issuer | not then ["Issuer"] else [] end)
          )
        elif $t.status == "In Review" then
          (
            (if $t.has_ac | not then ["Acceptance Criteria"] else [] end) +
            (if $t.has_plan | not then ["Execution Plan"] else [] end)
          )
        elif $t.status == "Backlog" then
          (if $t.has_description | not then ["Description"] else [] end)
        else [] end
      ) as $missing |
      if ($missing | length) > 0 then
        { title: $t.title, status: $t.status, missing: $missing }
      else empty end
    )
) as $missing_fields |

# === Dimension 3: Blocked Tasks ===
($blocked_aged
  | sort_by(-.age_days)
  | map({
      title: .title,
      assignee: (.assignee | join(", ")),
      priority: .priority,
      age_days: .age_days
    })
) as $blocked_list |

# === Dimension 4: Executor Ratio ===
# Executor says who does the task (ai / human). The runtime names used before
# waggle 6.0.0 (cli / claude-code / claude-desktop / cowork) count as ai; any
# other value is counted as "other" so it is visible instead of silently dropped.
def is_ai: . == "ai" or . == "cli" or . == "claude-code" or . == "claude-desktop" or . == "cowork";
def executor_counts:
  {
    ai: map(select(.executor | is_ai)) | length,
    human: map(select(.executor == "human")) | length,
    unset: map(select(.executor == "N/A")) | length,
    other: map(select((.executor | is_ai | not) and .executor != "human" and .executor != "N/A")) | length
  };

# === Dimension 5: Acknowledgment Status ===
# Tasks assigned by someone else that have not been acknowledged
($tasks_aged
  | map(select(
      (.has_acknowledged_at | not) and
      (.has_assignee) and
      (.status != "Done") and
      ((.issuer_ids | length) > 0) and
      ((.assignee_ids - .issuer_ids) | length) > 0
    ))
  | sort_by(-.age_days)
  | map({
      title: .title,
      assignee: (.assignee | join(", ")),
      status: .status,
      age_days: .age_days
    })
) as $unacknowledged |

# === Dimension 6: Quality Debt ===
# Debt signals that highlight tasks needing retroactive quality improvement.

# Reserved placeholder in AC or EP, status is not Blocked (Blocked is expected to
# carry one while waiting on a hearing; once unblocked, it should have been
# resolved). Covers [DRAFT-AC] / [DRAFT-EP] / [NEEDS-REFINE] / [INFERRED].
($tasks_aged
  | map(select(.has_draft_ac and (.status != "Blocked") and (.status != "Done") and (.status != "Cancelled")))
  | sort_by(-.age_days)
  | map({
      id: .id,
      url: .url,
      title: .title,
      status: .status,
      age_days: .age_days,
      placeholder_field: .placeholder_field,
      # Preview the field the marker was found in. Previewing AC unconditionally
      # showed unrelated (or empty) text whenever the marker sat only in EP.
      preview: (
        (if .placeholder_field == "Execution Plan" then (.ep_text // "") else (.ac_text // "") end) | .[:80]
      )
    })
) as $draft_ac_tasks |

# Priority missing: non-Done/Cancelled tasks without Priority set.
($tasks_aged
  | map(select((.has_priority | not) and (.status != "Done") and (.status != "Cancelled")))
  | sort_by(-.age_days)
  | map({
      id: .id,
      url: .url,
      title: .title,
      status: .status,
      age_days: .age_days
    })
) as $priority_missing |

# Test tasks: titles matching test-task placeholder patterns. Surfaced so the
# user can clean them up (they should not linger in a real task list).
($tasks_aged
  | map(select(.is_test_task and (.status != "Cancelled")))
  | map({
      id: .id,
      url: .url,
      title: .title,
      status: .status
    })
) as $test_tasks |

# Imported stubs nobody picked up: tagged by the message import, at Backlog for 3+ days.
($tasks_aged
  | map(select(.status == "Backlog" and .age_days >= 3
      and (.tags | any(. == "ingesting-messages" or . == "stub-import"))))
  | sort_by(-.age_days)
  | map({ id: .id, url: .url, title: .title, tags: .tags, age_days: .age_days })
) as $stub_ingest_aged |

# Likely non-tasks that are still open.
($tasks_aged
  | map(select(.is_likely_non_task and (.status != "Done") and (.status != "Cancelled")))
  | sort_by(-.age_days)
  | map({ id: .id, url: .url, title: .title, status: .status, age_days: .age_days })
) as $likely_non_tasks |

{
  target: { mode: $mode, id: $target_id, name: $target_name },
  generated_at: (now | strftime("%Y-%m-%dT%H:%M:%SZ")),
  total_tasks: ($tasks_aged | length),
  age: {
    by_status: $age_by_status,
    top_stagnating: $top_stagnating
  },
  quality: {
    by_status: $quality_by_status,
    missing_fields: $missing_fields
  },
  blocked: $blocked_list,
  executor_ratio: {
    all: ($tasks_aged | executor_counts),
    done: ($tasks_aged | map(select(.status == "Done")) | executor_counts),
    non_done: ($tasks_aged | map(select(.status != "Done")) | executor_counts)
  },
  acknowledgment: {
    unacknowledged_count: ($unacknowledged | length),
    unacknowledged_tasks: $unacknowledged
  },
  ready_health: {
    # Ready tasks carrying a current-format PASS, over all Ready tasks.
    # Shape only: PASS and format v2 or v3 (v3 with a well-formed rp=). Whether a v3
    # line names the CURRENT review perspective is not judged: this script cannot know
    # it, and a PASS from a previous perspective is still valid for a Ready task. Hash freshness is NOT evaluated here — see
    # the note in SKILL.md for why this script must not reimplement the hash.
    # The four buckets partition ready_total exactly. A well-shaped PASS carrying
    # an unknown version (v4, v0) belongs in the unhealthy bucket, not outside all
    # of them: validation rejects unknown versions, so leaving it uncounted would
    # hide a direct provider edit behind buckets that no longer sum.
    ready_total: ($tasks_aged | map(select(.status == "Ready")) | length),
    ready_v2_pass: ($tasks_aged | map(select(.status == "Ready" and .verdict_is_pass and .verdict_version == 2)) | length),
    ready_v3_pass: ($tasks_aged | map(select(.status == "Ready" and .verdict_is_pass and .verdict_version == 3 and .verdict_rp_ok)) | length),
    ready_legacy_v1_pass: ($tasks_aged | map(select(.status == "Ready" and .verdict_is_pass and .verdict_version == 1)) | length),
    ready_non_pass_or_missing: ($tasks_aged | map(select(.status == "Ready" and (((.verdict_is_pass | not) or (.verdict_version == null)) or ((.verdict_version != 1) and (.verdict_version != 2) and (.verdict_version != 3)) or (.verdict_rp_ok | not)))) | length),
    # Sub-count of the unhealthy bucket, not a fourth bucket: a Ready task whose
    # verdict field is non-empty but does not parse at all. Worth naming separately
    # because it means someone typed into the field.
    ready_malformed_verdict: ($tasks_aged | map(select(.status == "Ready" and .has_verdict and ((.verdict_wellformed | not) or (.verdict_rp_ok | not)))) | length),
    score_pct: (
      ($tasks_aged | map(select(.status == "Ready")) | length) as $t
      | if $t == 0 then null
        else (($tasks_aged | map(select(.status == "Ready" and .verdict_is_pass and (.verdict_version == 2 or (.verdict_version == 3 and .verdict_rp_ok)))) | length) * 100 / $t | floor)
        end
    ),
    hash_freshness_checked: false
  },
  quality_debt: {
    draft_ac: {
      count: ($draft_ac_tasks | length),
      tasks: $draft_ac_tasks
    },
    priority_missing: {
      count: ($priority_missing | length),
      tasks: $priority_missing
    },
    test_tasks: {
      count: ($test_tasks | length),
      tasks: $test_tasks
    },
    stub_ingest_aged: {
      count: ($stub_ingest_aged | length),
      tasks: $stub_ingest_aged
    },
    likely_non_tasks: {
      count: ($likely_non_tasks | length),
      tasks: $likely_non_tasks
    }
  }
}
'
