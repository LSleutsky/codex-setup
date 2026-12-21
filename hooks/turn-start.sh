#!/usr/bin/env bash
# UserPromptSubmit hook: snapshot the repo's uncommitted state so stop-check.sh can measure only this turn's changes,
# whatever tool made them (apply_patch or a shell command), and put the one rule that keeps diffs small at the end of
# the context where it weighs most. Plain stdout here is added to Codex's context.
# Also records whether the prompt asks for a migration, for write-guard.sh.
# Snapshot lines: "added<TAB>removed<TAB>path" from git numstat for tracked files, "U<TAB>lines<TAB>path" for untracked ones.
set -u

input=$(cat)
# A spawned agent's prompt arrives under the parent's session id and must not reset the parent's turn.
[ -z "$(jq -r '.agent_type // empty' <<<"$input")" ] || exit 0
session_id=$(jq -r '.session_id // empty' <<<"$input")
project_dir=$(jq -r '.cwd // empty' <<<"$input")
[ -n "$session_id" ] && [ -n "$project_dir" ] || exit 0

snapshot="${TMPDIR:-/tmp}/codex-turn-start-${session_id}"
rm -f "$snapshot"

# Codex hooks cannot ask, so write-guard.sh allows a migration only in a turn whose prompt asks for one.
migration_ok="${TMPDIR:-/tmp}/codex-migration-ok-${session_id}"
rm -f "$migration_ok"
if jq -r '.prompt // empty' <<<"$input" | grep -qi 'migrat'; then
  : >"$migration_ok"
fi
if root=$(git -C "$project_dir" rev-parse --show-toplevel 2>/dev/null); then
  {
    git -C "$root" diff --numstat HEAD -- 2>/dev/null
    git -C "$root" ls-files --others --exclude-standard | while IFS= read -r path; do
      printf 'U\t%s\t%s\n' "$(grep -Ic '' "$root/$path" 2>/dev/null)" "$path"
    done
  } >"$snapshot"
fi

printf 'Reminder: the deliverable is the smallest diff that does exactly this task: direct code in the file that needs it, built from what the repo already has, with logic used in three or more places written once. No new file, abstraction, option, fallback, or check without naming its reason first. Before you stop, read the diff and delete what the task did not need. Reply in the fewest lines that carry the answer.\n'
