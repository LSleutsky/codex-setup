#!/usr/bin/env bash
# PostToolUse hook (apply_patch), registered with --record-only: records every path the patch touched and stops, so lint and format run once, at the Stop hook.
# Without the flag (stop-check.sh), formats and lints the one file in `tool_input.file_path`, wherever it is.
# Language is chosen by extension; each tool runs only if the file's repo has it, so a repo without the tool is silently untouched.
# Tools are found in the nearest node_modules/.bin from the file up to its repo root, so monorepo packages and other repos work.
# The first formatter found wins (oxfmt, vp, biome, prettier); every linter found runs (oxlint or else vp, eslint, else biome).
# Rust files are only formatted, with rustfmt; clippy needs the whole crate, so stop-check.sh runs it once per workspace.
# Exit 2 shows stderr to Codex so it fixes the errors itself.
# Records every edited path so stop-check.sh knows what to measure.
# stop-check.sh runs this script itself for files a shell command changed, so lint has one implementation.
# To add a language: one case branch below, plus one in stop-check.sh.
set -u

file_path=""
if [ "${1:-}" = "--file" ]; then
  file_path="${2:-}"
  [ -n "$file_path" ] || exit 0
else
  input=$(cat)
  session_id=""
  cwd=""
  patch_cmd=""
  {
    IFS= read -r -d '' session_id || true
    IFS= read -r -d '' cwd || true
    IFS= read -r -d '' patch_cmd || true
    IFS= read -r -d '' file_path || true
  } < <(jq -j '[
    (.session_id // ""),
    (.cwd // ""),
    (.tool_input.command // ""),
    (.tool_input.file_path // "")
  ] | map(tostring + "\u0000") | add' <<<"$input" 2>/dev/null || true)
  [ -n "$session_id" ] || exit 0

  if [ "${1:-}" = "--record-only" ]; then
    # apply_patch names each file on a `*** Add File:`, `*** Update File:`, `*** Delete File:` or `*** Move to:` line, relative to the session cwd.
    printf '%s\n' "$patch_cmd" | sed -nE 's/^\*\*\* (Add File|Update File|Delete File|Move to): (.*)$/\2/p' | while IFS= read -r path; do
      path="${path#file://}"
      case "$path" in
        /*) ;;
        "~" | "~/"*) path="$HOME${path#\~}" ;;
        *) path="$cwd/$path" ;;
      esac
      printf '%s\n' "$path" >>"${TMPDIR:-/tmp}/codex-edits-${session_id}"
    done
    exit 0
  fi

  [ -n "$file_path" ] || exit 0
fi
case "${file_path##*.}" in
  ts | tsx | mts | cts | js | jsx | mjs | cjs) family="js" ;;
  rs) family="rust" ;;
  *) exit 0 ;;
esac

repo_root=$(git -C "$(dirname "$file_path")" rev-parse --show-toplevel 2>/dev/null || printf '/')

if [ "$family" = "rust" ]; then
  command -v rustfmt >/dev/null 2>&1 || exit 0
  # The edition comes from the nearest Cargo.toml that sets one, so a member inheriting the workspace edition finds the root's.
  edition=""
  dir=$(dirname "$file_path")
  while [ -z "$edition" ]; do
    [ -f "$dir/Cargo.toml" ] && edition=$(sed -nE 's/^edition[[:space:]]*=[[:space:]]*"([0-9]+)".*/\1/p' "$dir/Cargo.toml" | head -n 1)
    if [ "$dir" = "$repo_root" ] || [ "$dir" = "/" ]; then
      break
    fi
    dir=$(dirname "$dir")
  done
  edition_flag=()
  [ -n "$edition" ] && edition_flag=(--edition "$edition")
  # Given a path, rustfmt also rewrites every child module the file declares; through stdin it formats only this file.
  if formatted=$(cd "$(dirname "$file_path")" && rustfmt ${edition_flag[@]+"${edition_flag[@]}"} <"$file_path" 2>/dev/null); then
    printf '%s\n' "$formatted" >"$file_path"
  fi
  exit 0
fi

# Prints the nearest executable node_modules/.bin/<tool> from the file up to the repo root. Empty when none.
find_tool() {
  local dir
  dir=$(dirname "$file_path")
  while :; do
    if [ -x "$dir/node_modules/.bin/$1" ]; then
      printf '%s\n' "$dir/node_modules/.bin/$1"
      return
    fi
    if [ "$dir" = "$repo_root" ] || [ "$dir" = "/" ]; then
      return
    fi
    dir=$(dirname "$dir")
  done
}

# Runs a tool from the package that owns it, so its config resolves the way it does on the command line.
run_tool() {
  local tool="$1"
  shift
  (cd "${tool%/node_modules/.bin/*}" && "$tool" "$@")
}

if formatter=$(find_tool oxfmt) && [ -n "$formatter" ]; then
  run_tool "$formatter" "$file_path" >/dev/null 2>&1
elif formatter=$(find_tool vp) && [ -n "$formatter" ]; then
  run_tool "$formatter" fmt "$file_path" >/dev/null 2>&1
elif formatter=$(find_tool biome) && [ -n "$formatter" ]; then
  run_tool "$formatter" format --write "$file_path" >/dev/null 2>&1
elif formatter=$(find_tool prettier) && [ -n "$formatter" ]; then
  run_tool "$formatter" --write "$file_path" >/dev/null 2>&1
fi

# Each entry is "<tool path><TAB><subcommand or empty>", so a repo path with spaces survives.
linters=()
oxlint=$(find_tool oxlint)
eslint=$(find_tool eslint)
[ -n "$oxlint" ] && linters+=("$oxlint"$'\t')
if [ -z "$oxlint" ]; then
  vp=$(find_tool vp)
  [ -n "$vp" ] && linters+=("$vp"$'\t'lint)
fi
[ -n "$eslint" ] && linters+=("$eslint"$'\t')
if [ "${#linters[@]}" -eq 0 ]; then
  biome=$(find_tool biome)
  [ -n "$biome" ] && linters+=("$biome"$'\t'lint)
fi
[ "${#linters[@]}" -gt 0 ] || exit 0

for linter in "${linters[@]}"; do
  tool="${linter%%$'\t'*}"
  subcommand="${linter#*$'\t'}"
  if [ -n "$subcommand" ]; then
    lint_output=$(run_tool "$tool" "$subcommand" "$file_path" 2>&1)
  else
    lint_output=$(run_tool "$tool" "$file_path" 2>&1)
  fi
  lint_status=$?
  if [ "$lint_status" -ne 0 ]; then
    printf 'Lint failed for %s. Fix the errors on lines you changed. Leave errors that were already there and report them in one line:\n%s\n' "$file_path" "$lint_output" | head -n 60 >&2
    exit 2
  fi
done

exit 0
