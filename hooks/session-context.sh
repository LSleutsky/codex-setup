#!/usr/bin/env bash
# SessionStart hook: plain stdout here is added to Codex's context.
# Per-repo files are keyed by hooks/repo-key.sh (origin repo name, else folder name):
#
#   ~/.codex/context/<key>.md   state, written by $map and $note (injected whole)
#
# Framework rules come from stack-rules.sh, registered as its own SessionStart hook.
# After a compaction the rule files write-guard.sh delivered are gone from context, so its record of them is cleared and the next patch gets them again.
set -u

input=""
[ -t 0 ] || input=$(cat)
if [ "$(jq -r '.source // empty' <<<"$input" 2>/dev/null)" = "compact" ]; then
  rm -f "${TMPDIR:-/tmp}/codex-rules-$(jq -r '.session_id // empty' <<<"$input")"
fi

setup_home=$(cd "$(dirname "$0")/.." && pwd)
repo_key=$("$setup_home/hooks/repo-key.sh")

context="$setup_home/context/${repo_key}.md"
if [ -f "$context" ]; then
  printf 'Project context for %s:\n' "$repo_key"
  cat "$context"
  printf '\n'
fi
