#!/usr/bin/env bash
# PreToolUse hook (apply_patch; the Edit and Write matchers alias it). Codex hooks cannot ask, only block, so for every path the patch names:
#
#   1. Blocked (exit 2, stderr to Codex): env files, lockfiles, anything under .git/, the installed setup under ~/.codex
#      and ~/.agents/skills except the machine-local context, worklogs and docs, a migration unless the user's prompt
#      this turn mentions one (recorded by turn-start.sh), and any edit by an agent whose instructions say it never edits.
#   2. Rules: the first time this session a patch touches a file that a rule under ~/.codex/code-rules covers (its
#      `paths` frontmatter), the patch is blocked once with that rule's text, so Codex rewrites it under the rule.
#
# Writes outside the workspace are left to the permissions profile, which asks the user.
set -u

block() {
  printf 'Blocked: %s\n' "$1" >&2
  exit 2
}

# Resolve `file://`, leading `~`, `.` and `..` as text, since the file may not exist yet.
normalize() {
  local path="${1#file://}"
  case "$path" in
    "~" | "~/"*) path="$HOME${path#\~}" ;;
  esac
  local part
  local -a parts
  local -a kept=()
  IFS='/' read -r -a parts <<<"$path"
  for part in ${parts[@]+"${parts[@]}"}; do
    case "$part" in
      '' | .) ;;
      ..) [ "${#kept[@]}" -gt 0 ] && unset "kept[$((${#kept[@]} - 1))]" ;;
      *) kept+=("$part") ;;
    esac
  done
  [ "${#kept[@]}" -gt 0 ] || { printf '/\n'; return; }
  local IFS=/
  printf '/%s\n' "${kept[*]}"
}

command -v jq >/dev/null 2>&1 || block "jq is missing, so the write guard cannot check this write. Install jq."
input=$(cat)
jq -e . >/dev/null 2>&1 <<<"$input" || block "the hook input is not valid JSON."
patch=""
session_id=""
agent_type=""
project_dir=""
{
  IFS= read -r -d '' patch || true
  IFS= read -r -d '' session_id || true
  IFS= read -r -d '' agent_type || true
  IFS= read -r -d '' project_dir || true
} < <(jq -j '[
  (.tool_input.command // ""),
  (.session_id // ""),
  (.agent_type // ""),
  (.cwd // "")
] | map(tostring + "\u0000") | add' <<<"$input" 2>/dev/null || true)
[ -n "$patch" ] && [ -n "$project_dir" ] || block "the hook input has no patch or working directory."

case "$agent_type" in
  architect | explorer | pr-writer | researcher | reviewer | runner) block "the $agent_type agent reads and reports; it never edits files." ;;
esac

setup_home=$(normalize "$(cd "$(dirname "$0")/.." && pwd)")
tmp="${TMPDIR:-/tmp}"
rules_seen="$tmp/codex-rules-${session_id}"
migration_ok="$tmp/codex-migration-ok-${session_id}"
rules_due=()

# apply_patch names each file on a `*** Add File:`, `*** Update File:`, `*** Delete File:` or `*** Move to:` line, relative to the session cwd.
while IFS= read -r file_path; do
  file_path="${file_path#file://}"
  case "$file_path" in
    /* | "~" | "~/"*) ;;
    *) file_path="$project_dir/$file_path" ;;
  esac
  file_path=$(normalize "$file_path")

  # 1. Sensitive files, checked on the basename and on any path segment. Example env files hold no secrets.
  case "$(basename "$file_path")" in
    .env.example | .env.sample | .env.template) ;;
    .env | .env.*) block "$file_path is an environment file. Say what must change and why, then stop; the user edits it." ;;
    .npmrc | .netrc | .envrc | .envrc.* | .git-credentials | .pypirc | .pgpass | .my.cnf | *.pem | *.key | *.p12 | *.pfx | *.jks | *.keystore | id_rsa* | id_ed25519* | id_ecdsa* | id_dsa* | *service-account*.json) block "$file_path is a credential file and stays out of the session. Ask the user." ;;
    package-lock.json | pnpm-lock.yaml | yarn.lock | bun.lock | bun.lockb | Cargo.lock | go.sum | uv.lock | poetry.lock) block "$file_path is a lockfile. It changes only through the package manager; say what must change and stop." ;;
  esac
  case "$file_path" in
    "$HOME"/.ssh/* | "$HOME"/.aws/* | "$HOME"/.config/gh/hosts.yml | "$HOME"/.docker/config.json | "$HOME"/.kube/config) block "$file_path is a credential file and stays out of the session. Ask the user." ;;
    */.git/*) block "$file_path is inside .git. Say what must change and stop." ;;
    "$setup_home"/context/* | "$setup_home"/worklogs/* | "$setup_home"/docs/*) ;;
    "$setup_home"/* | "$HOME"/.agents/skills/*) block "$file_path is part of the installed setup, which the next install.sh overwrites. Say what must change in the setup repo and stop." ;;
    */migrations/* | */migration/*)
      [ -f "$migration_ok" ] || block "$file_path is a migration, and the user's prompt this turn did not ask for one. Say what must change and stop."
      ;;
  esac

  # 2. Rule files whose `paths` match this file and that this session has not been shown yet.
  for rule in "$setup_home"/code-rules/*.md; do
    grep -qxF "$(basename "$rule")" "$rules_seen" 2>/dev/null && continue
    case " ${rules_due[*]:-} " in *" $rule "*) continue ;; esac
    # Each `paths` glob becomes an anchored ERE: `**/` any directories, `/**` anything below, `*` within one segment, `{a,b}` either.
    while IFS= read -r pattern; do
      if printf '%s\n' "$file_path" | grep -Eq "$pattern"; then
        rules_due+=("$rule")
        break
      fi
    done < <(awk 'NR == 1 && /^---$/ { inside = 1; next } inside && /^---$/ { exit } inside' "$rule" |
      sed -nE 's/^[[:space:]]*-[[:space:]]*"(.*)"[[:space:]]*$/\1/p' |
      sed -E 's#\.#\\.#g; s#\*\*/#%%#g; s#/\*\*#@@#g; s#\*#[^/]*#g; s#%%#(.*/)?#g; s#@@#/.*#g; s#\{#(#g; s#\}#)#g; s#,#|#g; s#^#^#; s#$#$#')
  done
done < <(printf '%s\n' "$patch" | sed -nE 's/^\*\*\* (Add File|Update File|Delete File|Move to): (.*)$/\2/p')

[ "${#rules_due[@]}" -gt 0 ] || exit 0
printf 'Not applied. These rules cover the files this patch touches and were not in your context yet. Rewrite the patch so it follows them, then apply it again:\n\n' >&2
for rule in "${rules_due[@]}"; do
  awk 'NR == 1 && /^---$/ { inside = 1; next } inside && /^---$/ { inside = 0; next } !inside' "$rule" >&2
  printf '\n' >&2
  basename "$rule" >>"$rules_seen"
done
exit 2
