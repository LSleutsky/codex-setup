#!/usr/bin/env bash
# Prints the framework rules under ~/.codex/stacks that this repo's package.json dependencies call for.
# Path-scoped rules cannot tell a React Native screen from a web component; the dependency list can.
# Registered as a SessionStart hook (plain stdout becomes context) and run by the reviewer agent.

set -u

stacks="$(cd "$(dirname "$0")/.." && pwd)/stacks"

# Root, the launch directory, and every tracked workspace package, so monorepos are covered.
manifests=()
repo_root=$(git rev-parse --show-toplevel 2>/dev/null || pwd)
[ -f "$repo_root/package.json" ] && manifests+=("$repo_root/package.json")
[ -f package.json ] && manifests+=("$PWD/package.json")
while IFS= read -r manifest; do
  [ -n "$manifest" ] && manifests+=("$PWD/$manifest")
done < <(git ls-files -- '*/package.json' 2>/dev/null)
[ "${#manifests[@]}" -gt 0 ] || exit 0

dependencies=$(jq -r '(.dependencies // {}) + (.devDependencies // {}) + (.peerDependencies // {}) | keys[]' "${manifests[@]}" 2>/dev/null | sort -u)
has() { printf '%s\n' "$dependencies" | grep -qxF -- "$1"; }

selected=()
has react-native && selected+=(react-native)
has next && selected+=(nextjs)
{ has react-router || has @react-router/dev; } && selected+=(react-router)
has @nestjs/core && selected+=(nestjs)
{ has @tanstack/react-router || has @tanstack/react-start; } && selected+=(tanstack-router)
has @tanstack/react-query && selected+=(tanstack-query)
has tailwindcss && selected+=(tailwind)
[ "${#selected[@]}" -gt 0 ] || exit 0

printf 'Framework rules for this repo, chosen from its package.json dependencies. Like a rule file, they constrain the code you write and are never a reason to change untouched code:\n\n'
for stack in "${selected[@]}"; do
  cat "$stacks/$stack.md"
  printf '\n'
done
