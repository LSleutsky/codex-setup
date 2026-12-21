#!/usr/bin/env bash
# Prints the ref this repo's work is compared against: origin's default branch as `origin/<name>`, else the first local main, master, develop that exists, else main.
# Used by the review, pr, continue and design-doc skills so repos based on develop or master work unchanged.
set -u

base=$(git symbolic-ref --short refs/remotes/origin/HEAD 2>/dev/null || true)
# A renamed default branch can leave `origin/HEAD` pointing at a pruned ref, so only one that resolves is kept.
git rev-parse --verify --quiet "$base^{commit}" >/dev/null 2>&1 || base=""

if [ -z "$base" ]; then
  for candidate in main master develop; do
    if git show-ref --verify --quiet "refs/heads/$candidate"; then
      base="$candidate"
      break
    fi
  done
fi

printf '%s\n' "${base:-main}"
