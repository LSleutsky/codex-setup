#!/usr/bin/env bash
# Prints the framework rules under ~/.codex/stacks that this repo's package.json and Cargo.toml dependencies call for.
# Path-scoped rules cannot tell a React Native screen from a web component; the dependency list can.
# Registered as a SessionStart hook (plain stdout becomes context) and run by the reviewer agent.

set -u

stacks="$(cd "$(dirname "$0")/.." && pwd)/stacks"

# Root, the launch directory, and every tracked workspace package, so monorepos launched from any subdirectory are covered.
manifests=()
repo_root=$(git rev-parse --show-toplevel 2>/dev/null || pwd)
[ -f "$repo_root/package.json" ] && manifests+=("$repo_root/package.json")
[ "$PWD" != "$repo_root" ] && [ -f "$PWD/package.json" ] && manifests+=("$PWD/package.json")
while IFS= read -r manifest; do
  [ -n "$manifest" ] && manifests+=("$repo_root/$manifest")
done < <(git -C "$repo_root" ls-files -- '*/package.json' 2>/dev/null)

dependencies=""
[ "${#manifests[@]}" -gt 0 ] && dependencies=$(jq -r '(.dependencies // {}) + (.devDependencies // {}) + (.peerDependencies // {}) | keys[]' "${manifests[@]}" 2>/dev/null | sort -u)

# Cargo workspaces anywhere in the repo (root or nested in a polyglot monorepo); --no-deps and --offline keep it fast.
cargo_manifests=()
[ -f "$repo_root/Cargo.toml" ] && cargo_manifests+=("$repo_root/Cargo.toml")
while IFS= read -r manifest; do
  [ -n "$manifest" ] && cargo_manifests+=("$repo_root/$manifest")
done < <(git -C "$repo_root" ls-files -- '*/Cargo.toml' 2>/dev/null)
[ "${#cargo_manifests[@]}" -eq 0 ] && [ -f "$PWD/Cargo.toml" ] && cargo_manifests+=("$PWD/Cargo.toml")
if [ "${#cargo_manifests[@]}" -gt 0 ] && command -v cargo >/dev/null 2>&1; then
  cargo_deps=$(for manifest in "${cargo_manifests[@]}"; do
    cargo metadata --manifest-path "$manifest" --no-deps --offline --format-version 1 2>/dev/null | jq -r '.packages[].dependencies[].name' 2>/dev/null
  done | sort -u)
  [ -n "$cargo_deps" ] && dependencies="${dependencies}"$'\n'"${cargo_deps}"
fi
has() { printf '%s\n' "$dependencies" | grep -qxF -- "$1"; }

has_web_ui() {
  has react-dom || has next || has vite || has react-router || has @react-router/dev ||
    has @tanstack/react-router || has @tanstack/react-start || has vue || has svelte || has astro || has tailwindcss
}

selected=()
has react-native && selected+=(react-native)
has next && selected+=(nextjs)
{ has react-router || has @react-router/dev; } && selected+=(react-router)
has @nestjs/core && selected+=(nestjs)
{ has @tanstack/react-router || has @tanstack/react-start; } && selected+=(tanstack-router)
has @tanstack/react-query && selected+=(tanstack-query)
has tailwindcss && selected+=(tailwind)
has_web_ui && selected+=(accessibility web-platform)
has tokio && selected+=(tokio)
has axum && selected+=(axum)
has sqlx && selected+=(sqlx)
has clap && selected+=(clap)
[ "${#selected[@]}" -gt 0 ] || exit 0

printf 'Framework rules for this repo, chosen from its dependencies. Like a rule file, they constrain the code you write and are never a reason to change untouched code:\n\n'
for stack in "${selected[@]}"; do
  [ -f "$stacks/$stack.md" ] || continue
  cat "$stacks/$stack.md"
  printf '\n'
done
