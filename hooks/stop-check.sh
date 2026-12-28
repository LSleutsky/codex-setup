#!/usr/bin/env bash
# Stop hook: diff budget, slop scan, lint/format, and typecheck for everything this turn changed, whatever tool changed it.
# Changed files are every apply_patch path recorded by post-edit-check.sh, plus every file in the launch repo whose uncommitted
# state differs from the snapshot turn-start.sh took at the prompt, so shell edits count too.
# Budget: more than 150 non-test lines added on a net-positive turn, more than 8 files touched, or 3 or more new files, blocks
# the stop once with an order to delete or justify every addition. Removed lines, lockfiles, and test files never count toward
# the line budget; a binary file and a file only moved add no lines.
# Slop scan runs before formatting on the lines added during this turn only (baseline diff from turn-start.sh is subtracted),
# so prior-turn edits and formatter rewrites never re-trigger it.
# Lint and format run through post-edit-check.sh --file for each changed JS/TS and Rust file.
# Typecheck runs scoped per changed package when possible, falling back to repo root or tsc per nearest tsconfig.json (expanding
# project references instead of invoking invalid `tsc -b --noEmit`). Rust clippy scopes to changed crates with `-p`.
# Exit 2 blocks the stop and feeds stderr to Codex as the next prompt. At most two blocks per turn, so a fix round is re-checked
# and nothing loops; after the second, the user is warned that the last fix is unchecked.
set -u

input=$(cat)
session_id=""
project_dir=""
stop_hook_active="false"
{
  IFS= read -r -d '' session_id || true
  IFS= read -r -d '' project_dir || true
  IFS= read -r -d '' stop_hook_active || true
} < <(jq -j '[
  (.session_id // ""),
  (.cwd // ""),
  (.stop_hook_active // false)
] | map(tostring + "\u0000") | add' <<<"$input" 2>/dev/null || true)
[ -n "$session_id" ] || exit 0
[ -n "$project_dir" ] || project_dir="$PWD"

tmp="${TMPDIR:-/tmp}"
marker="$tmp/codex-edits-${session_id}"
snapshot="$tmp/codex-turn-start-${session_id}"
baseline_diff="$tmp/codex-turn-diff-${session_id}"
blocks_file="$tmp/codex-stop-blocks-${session_id}"
budget_fired="$tmp/codex-stop-budget-${session_id}"
slop_fired="$tmp/codex-stop-slop-${session_id}"
migration_ok="$tmp/codex-migration-ok-${session_id}"
line_budget=150
file_budget=8
new_file_budget=3
hooks_dir=$(cd "$(dirname "$0")" && pwd)

cleanup_turn() {
  rm -f "$marker" "$blocks_file" "$snapshot" "$baseline_diff" "$budget_fired" "$slop_fired" "$migration_ok"
}

blocks=0
if [ "$stop_hook_active" = "true" ]; then
  blocks=$(cat "$blocks_file" 2>/dev/null || printf 0)
else
  rm -f "$budget_fired" "$slop_fired"
fi
if [ "$blocks" -ge 2 ]; then
  jq -cn '{systemMessage: "Stop checks failed twice this turn, so the last fix was not re-checked. Run lint and typecheck before you commit."}'
  cleanup_turn
  exit 0
fi

project_root=$(git -C "$project_dir" rev-parse --show-toplevel 2>/dev/null || true)

# Prints "added<TAB>removed<TAB>new<TAB>path" per file in the launch repo whose state differs from the turn-start snapshot.
changes_since_snapshot() {
  [ -n "$project_root" ] && [ -f "$snapshot" ] || return 0
  {
    git -C "$project_root" -c core.quotepath=false -c diff.relative=false diff --no-ext-diff --no-textconv --no-color --numstat HEAD -- 2>/dev/null
    git -C "$project_root" ls-files --others --exclude-standard | while IFS= read -r path; do
      printf 'U\t%s\t%s\n' "$(grep -Ic '' "$project_root/$path" 2>/dev/null)" "$path"
    done
  } | awk -F'\t' -v OFS='\t' -v root="$project_root" '
    function num(value) { return value ~ /^[0-9]+$/ ? value + 0 : 0 }
    FILENAME == ARGV[1] { before_added[$3] = ($1 == "U") ? num($2) : num($1); before_removed[$3] = ($1 == "U") ? 0 : num($2); next }
    {
      added = ($1 == "U") ? num($2) : num($1)
      removed = ($1 == "U") ? 0 : num($2)
      if ($3 in before_added) {
        if (added != before_added[$3] || removed != before_removed[$3]) {
          delta_added = added > before_added[$3] ? added - before_added[$3] : 0
          delta_removed = removed > before_removed[$3] ? removed - before_removed[$3] : 0
          print delta_added, delta_removed, 0, root "/" $3
        }
      } else {
        print added, removed, ($1 == "U") ? 1 : 0, root "/" $3
      }
    }' "$snapshot" -
}

# Prints "added<TAB>removed<TAB>new<TAB>path" for a file recorded by post-edit-check.sh that the snapshot cannot see.
change_for_recorded_edit() {
  local path="$1" root added removed
  root=$(git -C "$(dirname "$path")" rev-parse --show-toplevel 2>/dev/null) || return 0
  if git -C "$root" ls-files --error-unmatch -- "$path" >/dev/null 2>&1; then
    read -r added removed _ < <(git -C "$root" -c core.quotepath=false -c diff.relative=false diff --no-ext-diff --no-textconv --no-color --numstat HEAD -- "$path")
    case "$added" in *[!0-9]* | '') added=0 ;; esac
    case "$removed" in *[!0-9]* | '') removed=0 ;; esac
    printf '%s\t%s\t0\t%s\n' "$added" "$removed" "$path"
  else
    printf '%s\t0\t1\t%s\n' "$(grep -Ic '' "$path" 2>/dev/null)" "$path"
  fi
}

changes=$(changes_since_snapshot)
if [ -f "$marker" ]; then
  while IFS= read -r path; do
    [ -n "$path" ] || continue
    case "$path" in
      "${project_root:-.}"/*)
        if [ -f "$snapshot" ]; then
          printf '%s\n' "$changes" | awk -F'\t' -v path="$path" '$4 == path { found = 1 } END { exit !found }' ||
            changes="${changes}"$'\n'"0	0	0	$path"
          continue
        fi
        ;;
    esac
    changes="${changes}"$'\n'"$(change_for_recorded_edit "$path")"
  done <"$marker"
fi
changes=$(printf '%s\n' "$changes" | awk -F'\t' 'NF == 4 && !seen[$4]++')
if [ -z "$changes" ]; then
  cleanup_turn
  exit 0
fi

# A new file identical to a tracked file deleted since HEAD was moved with `mv`, so it adds no lines and is not new.
deleted_blobs=""
[ -n "$project_root" ] && deleted_blobs=$(git -C "$project_root" -c core.quotepath=false diff --no-ext-diff --no-textconv --no-color --raw --no-abbrev --diff-filter=D HEAD 2>/dev/null | cut -d' ' -f3)
if [ -n "$deleted_blobs" ]; then
  changes=$(printf '%s\n' "$changes" | while IFS=$'\t' read -r added removed new path; do
    if [ "$new" = "1" ] && printf '%s\n' "$deleted_blobs" | grep -qxF "$(git hash-object "$path" 2>/dev/null)"; then
      added=0
      new=0
    fi
    printf '%s\t%s\t%s\t%s\n' "$added" "$removed" "$new" "$path"
  done)
fi

failed=0
message=""

# 1. Diff budget (evaluated before formatting so formatter rewrites do not inflate line counts).
# Lockfiles never count; test files never count toward line_budget; net-negative refactors do not trip line_budget.
over_budget=0
if [ ! -f "$budget_fired" ]; then
  read -r lines net_lines new_files files < <(printf '%s\n' "$changes" | awk -F'\t' '
    $4 ~ /(package-lock\.json|pnpm-lock\.yaml|yarn\.lock|bun\.lockb?|Cargo\.lock|go\.sum|uv\.lock|poetry\.lock)$/ { next }
    {
      new += $3
      files++
      if ($4 !~ /(\.(test|spec)\.[^.\/]+$|\/__tests__\/|\/tests\/)/) {
        lines += $1
        removed += $2
      }
    }
    END { print lines + 0, (lines - removed) + 0, new + 0, files + 0 }')
  if { [ "$lines" -gt "$line_budget" ] && [ "$net_lines" -gt 0 ]; } || [ "$files" -gt "$file_budget" ] || [ "$new_files" -ge "$new_file_budget" ]; then
    : >"$budget_fired"
    over_budget=1
    failed=1
    message="${message}This turn added $lines lines across $files files, $new_files of them new. The budget is $line_budget added lines, $file_budget files, and fewer than $new_file_budget new files. Read \`git diff\` and the new files. Delete everything the task does not need: every file, abstraction, option, fallback, defensive check, comment, and reformatted line without a requirement behind it. Each new thing you keep gets one line in your reply naming the requirement that needs it. Then stop again."$'\n'
  fi
fi

# Prints the turn's diff lines for one file, "+" for added and "-" for removed; a new file is all added.
# For tracked files inside the launch repo, lines already present in the turn-start baseline diff are subtracted.
diff_lines() {
  local path="$1" is_new="$2" root_prefix rel current
  if [ "$is_new" = "1" ]; then
    grep -Iq '' "$path" && sed 's/^/+/' "$path"
    return
  fi
  current=$(git -C "$(dirname "$path")" -c core.quotepath=false -c diff.mnemonicPrefix=false -c diff.noprefix=false -c diff.relative=false diff --no-ext-diff --no-textconv --no-color --src-prefix=a/ --dst-prefix=b/ -U0 HEAD -- "$path" 2>/dev/null | grep -E '^[+-]' | grep -vE '^(\+\+\+|---) ')
  if [ -n "$project_root" ] && [ -s "$baseline_diff" ]; then
    case "$path" in
      "$project_root"/*)
        root_prefix="$project_root/"
        rel=${path#"$root_prefix"}
        printf '%s\n' "$current" | awk -v target="+++ b/$rel" '
          FILENAME == ARGV[1] {
            if ($0 ~ /^diff --git /) { in_file = 0; next }
            if ($0 == target) { in_file = 1; next }
            if (in_file && ($0 ~ /^[+-]/ && $0 !~ /^(\+\+\+|---) /)) { base[$0]++ }
            next
          }
          {
            if (base[$0] > 0) { base[$0]--; next }
            print
          }
        ' "$baseline_diff" -
        return
        ;;
    esac
  fi
  printf '%s\n' "$current"
}

# 2. Slop scan (runs before formatting so formatter-rewritten lines are not misattributed to the model).
# Uses POSIX octal escapes (portable to macOS Bash 3.2 / BSD printf) for AI prose punctuation in code.
ai_punct=$(printf '\342\200\224|\342\200\223|\342\200\230|\342\200\231|\342\200\234|\342\200\235|\342\200\246|\342\206\222|\342\206\220')
if [ ! -f "$slop_fired" ]; then
  forbidden=""
  structure=""
  while IFS=$'\t' read -r _ _ new path; do
    [ -f "$path" ] || continue
    case "$path" in *package-lock.json | *pnpm-lock.yaml | *yarn.lock | *bun.lock | *bun.lockb | *Cargo.lock | *go.sum | *uv.lock | *poetry.lock) continue ;; esac
    file_diff=$(diff_lines "$path" "$new")
    [ -n "$file_diff" ] || continue
    added=$(printf '%s\n' "$file_diff" | sed -n 's/^+//p')
    # Prose names the forbidden patterns without using them, so it is checked for non-ASCII only.
    case "${path##*.}" in md | mdx | txt)
      hits=$(printf '%s\n' "$added" | LC_ALL=C grep -E "[^ -~$(printf '\t')]")
      [ -n "$hits" ] && forbidden="${forbidden}$(printf '%s\n' "$hits" | awk '!seen[$0]++' | cut -c1-120 | sed "s|^|$path: |")"$'\n'
      continue
      ;;
    esac
    js_only=""
    rust_only=""
    case "${path##*.}" in rs) rust_only='|dbg!\(|#!?\[allow\(|(todo|unimplemented)!\(|#\[ignore\]' ;; esac
    case "${path##*.}" in ts | tsx | mts | cts | js | jsx | mjs | cjs) js_only='|console\.(log|debug)\(|(as|:) any([^A-Za-z0-9_]|$)|as unknown as([^A-Za-z0-9_]|$)|(describe|it|test)\.(only|skip)\(' ;; esac
    # Tailwind utilities removed in v4 and already deprecated in v3, so they are wrong at either version.
    tailwind_only=""
    case "${path##*.}" in ts | tsx | mts | cts | js | jsx | mjs | cjs | html | vue | svelte | astro | css | scss) tailwind_only='|(^|[^A-Za-z0-9_-])((bg|text|border|divide|ring|placeholder)-opacity-[0-9[(]|flex-(shrink|grow)(-[0-9[(]|[[:space:]"'"'"'`!]|$)|overflow-ellipsis|decoration-(slice|clone))' ;; esac
    code_only='|^[[:space:]]*(//|#)[[:space:]]*(const|let|var|return|import|export|function|def|fn|if|for|await|class)([^A-Za-z0-9_].*)?([;{][[:space:]]*$| = )|(TODO|FIXME|XXX)([^A-Za-z]|$)'
    hits=$(
      printf '%s\n' "$added" | LC_ALL=C grep -E "${ai_punct}|catch *(\([^)]*\))? *\{ *\}|(eslint|oxlint)-disable|biome-ignore|@ts-(ignore|expect-error|nocheck)${js_only}${rust_only}${tailwind_only}${code_only}"
      printf '%s\n' "$added" | grep -iE '^[[:space:]]*(//|#|/?\*)[[:space:]]*((added|updated|changed|fixed|removed|moved)[[:space:]]+(the|this|to|for|from|in|by|when|after|before)([^a-z]|$)|(previously|no longer|now (uses|returns|handles|calls))([^a-z]|$))'
    )
    [ -n "$hits" ] && forbidden="${forbidden}$(printf '%s\n' "$hits" | awk '!seen[$0]++' | cut -c1-120 | sed "s|^|$path: |")"$'\n'
    removed_assertions=$(printf '%s\n' "$file_diff" | grep -cE '^-(.*[^[:alnum:]_.])?(expect\(|assert([A-Za-z0-9_]*\(|!|\.))')
    added_assertions=$(printf '%s\n' "$file_diff" | grep -cE '^\+(.*[^[:alnum:]_.])?(expect\(|assert([A-Za-z0-9_]*\(|!|\.))')
    if [ "$removed_assertions" -gt "$added_assertions" ]; then
      forbidden="${forbidden}${path}: $((removed_assertions - added_assertions)) more assertions removed than added"$'\n'
    fi
    # New structure is only listed in a turn over budget; a small turn with one new export is left to the reviewer.
    [ "$over_budget" -eq 1 ] || continue
    case "${path##*.}" in
      ts | tsx | mts | cts | js | jsx | mjs | cjs) declaration_pattern='^[[:space:]]*(export[[:space:]]+)?(default[[:space:]]+)?(abstract[[:space:]]+)?(class|interface|enum|type[[:space:]]+[A-Za-z_]+.*=)|^[[:space:]]*export[[:space:]]+(default[[:space:]]+)?(async[[:space:]]+)?(function|const)|try[[:space:]]*\{' ;;
      rs) declaration_pattern='^[[:space:]]*(pub(\([^)]*\))?[[:space:]]+)?((struct|enum|trait|type|mod)[[:space:]]|impl[[:space:]<])|^[[:space:]]*pub(\([^)]*\))?[[:space:]]+([a-z]+[[:space:]]+)*fn[[:space:]]' ;;
      *) continue ;;
    esac
    declarations=$(printf '%s\n' "$added" | grep -E "$declaration_pattern")
    [ -n "$declarations" ] && structure="${structure}$(printf '%s\n' "$declarations" | cut -c1-120 | sed "s|^|$path: |")"$'\n'
  done <<<"$changes"
  if [ -n "$forbidden" ] || [ -n "$structure" ]; then
    : >"$slop_fired"
    failed=1
  fi
  if [ -n "$forbidden" ]; then
    message="${message}These changes break the rules: AI punctuation in code or non-ASCII in prose, an empty catch, debug output, a suppressed lint or type error, \`any\`, \`as unknown as\`, a focused or skipped test, a comment narrating the change, commented-out code, a new TODO, FIXME, or XXX, an unfinished \`todo!\` or \`unimplemented!\`, a Tailwind class removed in v4, or a removed assertion. Fix each one; keep one only if it is required, and say why in one line:"$'\n'"$(printf '%s' "$forbidden" | head -n 40)"$'\n'
  fi
  if [ -n "$structure" ]; then
    message="${message}This turn added new structure. Inline or delete each one the task works without; the simplest code that works wins. Each one you keep gets one line in your reply naming the requirement that needs it:"$'\n'"$(printf '%s' "$structure" | head -n 40)"$'\n'
  fi
fi

# 3. Lint and format, through post-edit-check.sh --file, for every changed JS/TS and Rust file.
while IFS=$'\t' read -r _ _ _ path; do
  case "${path##*.}" in ts | tsx | mts | cts | js | jsx | mjs | cjs | rs) ;; *) continue ;; esac
  [ -f "$path" ] || continue
  lint_output=$("$hooks_dir/post-edit-check.sh" --file "$path" 2>&1 >/dev/null)
  if [ $? -ne 0 ]; then
    failed=1
    message="${message}${lint_output}"$'\n'
  fi
done <<<"$changes"

# Nearest directory, from the path up to the given root, that holds the named file. Empty when none.
nearest_dir_with() {
  local dir
  dir=$(dirname "$1")
  while :; do
    if [ -f "$dir/$2" ]; then
      printf '%s\n' "$dir"
      return
    fi
    if [ "$dir" = "$3" ] || [ "$dir" = "/" ]; then
      return
    fi
    dir=$(dirname "$dir")
  done
}

has_typecheck_script() {
  [ -f "$1/package.json" ] && jq -e '.scripts.typecheck' "$1/package.json" >/dev/null 2>&1
}

# Runs the typecheck script in directory $1 with the package manager of repo $2.
run_typecheck_script() {
  local package_manager="npm"
  [ -f "$2/pnpm-lock.yaml" ] && package_manager="pnpm"
  [ -f "$2/yarn.lock" ] && package_manager="yarn"
  { [ -f "$2/bun.lock" ] || [ -f "$2/bun.lockb" ]; } && package_manager="bun"
  # Yarn Berry has no --silent on run; the others use it to drop their script banners.
  case "$package_manager" in
    yarn) (cd "$1" && yarn run typecheck 2>&1) ;;
    *) (cd "$1" && "$package_manager" run --silent typecheck 2>&1) ;;
  esac
}

# Runs tsc --noEmit for a config directory. When tsconfig.json uses `"files": []` with project references,
# check each referenced config with `-p` (TypeScript rejects `-b --noEmit` with TS5094).
run_tsc_dir() {
  local tsc_bin="$1" config_dir="$2" status=0 ref ref_path
  if grep -Eq '"files"[[:space:]]*:[[:space:]]*\[[[:space:]]*\]' "$config_dir/tsconfig.json"; then
    local refs
    refs=$(sed -E 's#//.*$##' "$config_dir/tsconfig.json" | jq -r '.references[]?.path // empty' 2>/dev/null || true)
    if [ -n "$refs" ]; then
      while IFS= read -r ref; do
        [ -n "$ref" ] || continue
        case "$ref" in
          /*) ref_path="$ref" ;;
          *) ref_path="$config_dir/$ref" ;;
        esac
        "$tsc_bin" -p "$ref_path" --noEmit --pretty false 2>&1 || status=1
      done <<<"$refs"
      return "$status"
    fi
  fi
  "$tsc_bin" -p "$config_dir" --noEmit --pretty false 2>&1
}

# $1 is the repo root, stdin lists the JS/TS files changed under it.
# Prefers package-level typecheck scripts for changed packages in monorepos before falling back to root or tsc.
run_js_typecheck() {
  local root="$1" path pkg_dir config_dir tsc_dir status=0
  local -a paths=() pkg_dirs=() config_dirs=()
  while IFS= read -r path; do
    [ -n "$path" ] && paths+=("$path")
  done
  local all_in_pkgs=1
  for path in ${paths[@]+"${paths[@]}"}; do
    pkg_dir=$(nearest_dir_with "$path" package.json "$root")
    if [ -n "$pkg_dir" ] && [ "$pkg_dir" != "$root" ] && has_typecheck_script "$pkg_dir"; then
      case " ${pkg_dirs[*]:-} " in
        *" $pkg_dir "*) ;;
        *) pkg_dirs+=("$pkg_dir") ;;
      esac
    else
      all_in_pkgs=0
    fi
  done
  if [ "$all_in_pkgs" -eq 1 ] && [ "${#pkg_dirs[@]}" -gt 0 ]; then
    for pkg_dir in "${pkg_dirs[@]}"; do
      run_typecheck_script "$pkg_dir" "$root" || status=1
    done
    return "$status"
  fi
  case "$project_dir" in
    "$root" | "$root"/*)
      if has_typecheck_script "$project_dir"; then
        run_typecheck_script "$project_dir" "$root"
        return
      fi
      ;;
  esac
  if has_typecheck_script "$root"; then
    run_typecheck_script "$root" "$root"
    return
  fi
  for path in ${paths[@]+"${paths[@]}"}; do
    config_dir=$(nearest_dir_with "$path" tsconfig.json "$root")
    [ -n "$config_dir" ] || continue
    case " ${config_dirs[*]:-} " in
      *" $config_dir "*) ;;
      *) config_dirs+=("$config_dir") ;;
    esac
  done
  for config_dir in ${config_dirs[@]+"${config_dirs[@]}"}; do
    tsc_dir=$(nearest_dir_with "$config_dir/tsconfig.json" node_modules/.bin/tsc "$root")
    [ -n "$tsc_dir" ] || continue
    run_tsc_dir "$tsc_dir/node_modules/.bin/tsc" "$config_dir" || status=1
  done
  return "$status"
}

# 4. Group changed JS/TS files by the repo they live in and typecheck each repo once.
located=""
while IFS=$'\t' read -r _ _ _ path; do
  case "${path##*.}" in ts | tsx | mts | cts | js | jsx | mjs | cjs) ;; *) continue ;; esac
  [ -f "$path" ] || continue
  root=$(git -C "$(dirname "$path")" rev-parse --show-toplevel 2>/dev/null) || continue
  located="${located}${root}"$'\t'"${path}"$'\n'
done <<<"$changes"
while IFS= read -r root; do
  [ -n "$root" ] || continue
  js_paths=$(printf '%s' "$located" | awk -F'\t' -v root="$root" '$1 == root { print $2 }')
  output=$(run_js_typecheck "$root" <<<"$js_paths")
  if [ $? -ne 0 ]; then
    failed=1
    error_count=$(printf '%s' "$output" | grep -c 'error')
    message="${message}Typecheck failed in $root ($error_count error lines, first 60 below). Fix every error you introduced before finishing:"$'\n'
    message="${message}$(printf '%s' "$output" | head -n 60)"$'\n'
  fi
done < <(printf '%s' "$located" | cut -f1 | sort -u)

# 5. Clippy once per Cargo workspace, scoped to changed packages so large workspaces stay fast. An error anywhere blocks;
# a warning blocks only in a file this turn changed, so pre-existing warnings never hold the turn.
rust_paths=$(printf '%s\n' "$changes" | awk -F'\t' '$4 ~ /\.rs$/ { print $4 }')
if [ -n "$rust_paths" ] && command -v cargo >/dev/null 2>&1; then
  while IFS= read -r manifest; do
    [ -n "$manifest" ] || continue
    root=$(dirname "$manifest")
    pkg_flags=()
    ws_pkgs=$(printf '%s\n' "$rust_paths" | while IFS= read -r path; do
      case "$path" in
        "$root"/*)
          pkg_dir=$(nearest_dir_with "$path" Cargo.toml "$root")
          if [ -n "$pkg_dir" ]; then
            awk '/^\[package\]/{in_pkg=1;next} /^\[/{in_pkg=0} in_pkg && /^name[[:space:]]*=/{sub(/^[^"]*"/,""); sub(/".*/,""); print; exit}' "$pkg_dir/Cargo.toml"
          fi
          ;;
      esac
    done | sort -u)
    if [ -n "$ws_pkgs" ]; then
      while IFS= read -r pkg; do
        [ -n "$pkg" ] && pkg_flags+=(-p "$pkg")
      done <<<"$ws_pkgs"
    else
      pkg_flags=(--workspace)
    fi
    output=$(cd "$root" && cargo clippy ${pkg_flags[@]+"${pkg_flags[@]}"} --all-targets --message-format short --quiet 2>&1)
    clippy_status=$?
    if [ "$clippy_status" -eq 0 ]; then
      root_prefix="$root/"
      output=$(printf '%s\n' "$rust_paths" | while IFS= read -r path; do
        case "$path" in ("$root"/*) rel=${path#"$root_prefix"}; printf '%s\n' "$output" | awk -v prefix="${rel}:" 'index($0, prefix) == 1' ;; esac
      done)
    fi
    if [ "$clippy_status" -ne 0 ] || [ -n "$output" ]; then
      failed=1
      message="${message}Clippy failed in $root (first 60 lines below). Fix every error, and every warning in a file you changed, before finishing:"$'\n'
      message="${message}$(printf '%s' "$output" | head -n 60)"$'\n'
    fi
  done < <(printf '%s\n' "$rust_paths" | while IFS= read -r path; do
    [ -f "$path" ] && (cd "$(dirname "$path")" && cargo locate-project --workspace --message-format plain 2>/dev/null)
  done | sort -u)
fi

rm -f "$marker"
if [ "$failed" -ne 0 ]; then
  printf '%s' "$((blocks + 1))" >"$blocks_file"
  printf '%s' "$message" >&2
  exit 2
fi

cleanup_turn
exit 0
