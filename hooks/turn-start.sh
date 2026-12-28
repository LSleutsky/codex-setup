#!/usr/bin/env bash
# UserPromptSubmit hook: snapshot the repo's uncommitted state so stop-check.sh can measure only this turn's changes,
# whatever tool made them (apply_patch or a shell command). Plain stdout here is added to Codex's context, so it prints nothing.
# Also records whether the prompt asks for a migration, for write-guard.sh.
# Snapshot lines: "added<TAB>removed<TAB>path" from git numstat for tracked files, "U<TAB>lines<TAB>path" for untracked ones.
set -u

input=$(cat)
agent_type=""
session_id=""
project_dir=""
prompt=""
{
  IFS= read -r -d '' agent_type || true
  IFS= read -r -d '' session_id || true
  IFS= read -r -d '' project_dir || true
  IFS= read -r -d '' prompt || true
} < <(jq -j '[
  (.agent_type // ""),
  (.session_id // ""),
  (.cwd // ""),
  (.prompt // "")
] | map(tostring + "\u0000") | add' <<<"$input" 2>/dev/null || true)
# A spawned agent's prompt arrives under the parent's session id and must not reset the parent's turn.
[ -z "$agent_type" ] || exit 0
[ -n "$session_id" ] && [ -n "$project_dir" ] || exit 0

tmp="${TMPDIR:-/tmp}"
snapshot="$tmp/codex-turn-start-${session_id}"
baseline_diff="$tmp/codex-turn-diff-${session_id}"
rm -f "$snapshot" "$baseline_diff"

# Codex hooks cannot ask, so write-guard.sh allows a migration only in a turn whose prompt asks for one.
migration_ok="$tmp/codex-migration-ok-${session_id}"
rm -f "$migration_ok"
if printf '%s' "$prompt" | grep -qi 'migrat'; then
  : >"$migration_ok"
fi
if root=$(git -C "$project_dir" rev-parse --show-toplevel 2>/dev/null); then
  {
    git -C "$root" -c core.quotepath=false -c diff.relative=false diff --no-ext-diff --no-textconv --no-color --numstat HEAD -- 2>/dev/null
    git -C "$root" ls-files --others --exclude-standard | while IFS= read -r path; do
      printf 'U\t%s\t%s\n' "$(grep -Ic '' "$root/$path" 2>/dev/null)" "$path"
    done
  } >"$snapshot"
  git -C "$root" -c core.quotepath=false -c diff.mnemonicPrefix=false -c diff.noprefix=false -c diff.relative=false diff --no-ext-diff --no-textconv --no-color --src-prefix=a/ --dst-prefix=b/ -U0 HEAD -- 2>/dev/null >"$baseline_diff" || true
fi
