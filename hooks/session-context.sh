#!/usr/bin/env bash
# SessionStart hook: plain stdout here is added to Codex's context.
# Per-repo files are keyed by hooks/repo-key.sh (origin repo name, else folder name):
#
#   ~/.codex/context/<key>.md   state, written by $map and $note (injected whole)
#
# Framework rules come from stack-rules.sh, registered as its own SessionStart hook.
# After a compaction the rule files write-guard.sh delivered are gone from context, so its record of them is cleared and the next patch gets them again.
# Codex ignores PreCompact output, so what the model needs after a compaction, the real git state and how to treat the gaps, is printed here.
set -u

input=""
[ -t 0 ] || input=$(cat)
if [ "$(jq -r '.source // empty' <<<"$input" 2>/dev/null)" = "compact" ]; then
  rm -f "${TMPDIR:-/tmp}/codex-rules-$(jq -r '.session_id // empty' <<<"$input")"
  printf 'This chat was just compacted, so details may be missing. Read a file again before editing it or stating what it contains. Call work done or verified only when the remaining context shows it. If the approved plan, a decision, or a contract is missing or unclear, ask; never reconstruct it.\n'
  if root=$(git rev-parse --show-toplevel 2>/dev/null); then
    printf 'Git state now, which overrides the summary:\nBranch: %s\nHEAD: %s\nUncommitted:\n' "$(git -C "$root" branch --show-current)" "$(git -C "$root" log -1 --format='%h %s' 2>/dev/null)"
    git -C "$root" status --short | head -n 40
  fi
  printf '\n'
fi

setup_home=$(cd "$(dirname "$0")/.." && pwd)
repo_key=$("$setup_home/hooks/repo-key.sh")

context="$setup_home/context/${repo_key}.md"
if [ -f "$context" ]; then
  printf 'Project context for %s:\n' "$repo_key"
  cat "$context"
  printf '\n'
fi
