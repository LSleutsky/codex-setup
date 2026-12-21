#!/usr/bin/env bash
# Builds ~/.codex and ~/.agents/skills from this repo. Run after cloning, and again after any change here.
#
# Owned by this repo, replaced every run:
#   1. AGENTS.md (this repo's, plus an index of code-rules/), hooks/, code-rules/, stacks/, hooks.json, rules/setup.rules
#   2. ~/.agents/skills/<name> and agents/<name>.toml for every name in this repo
#   3. In config.toml: approval_policy, default_permissions, [history], [permissions.setup],
#      [permissions.setup.filesystem] and [permissions.setup.filesystem.":workspace_roots"]. sandbox_mode and
#      [sandbox_workspace_write] are removed, since Codex does not combine them with default_permissions.
#
# Machine-local, never touched:
#   1. context/, worklogs/ and docs/ (written by $map, $note, $log, $design-doc)
#   2. Any skill or agent not from this repo, and rules/default.rules, where Codex saves approvals
#   3. Auth, sessions, and every other config.toml key, including [permissions.setup.workspace_roots]

set -eu

repo_dir=$(cd "$(dirname "$0")" && pwd)
target="$HOME/.codex"
skills_dir="$HOME/.agents/skills"
backups="$HOME/.codex-setup-backups"
manifest="$target/.codex-setup-manifest"

command -v jq >/dev/null 2>&1 || { echo "jq is required. Install it and rerun." >&2; exit 1; }
command -v codex >/dev/null 2>&1 || { echo "codex is not on PATH. Install Codex and rerun." >&2; exit 1; }

mkdir -p "$target/context" "$target/worklogs" "$target/docs" "$target/rules" "$target/agents" "$skills_dir" "$backups"

# config.toml is merged and checked by Codex before anything is replaced, so a merge Codex rejects stops the run with the setup untouched.
# Root keys must precede every table, so the result is: this repo's root keys, the existing root keys, the existing tables, this repo's tables.
owned_root='^[[:space:]]*(approval_policy|default_permissions|sandbox_mode)[[:space:]]*='
owned_tables='[history] [permissions.setup] [permissions.setup.filesystem] [permissions.setup.filesystem.":workspace_roots"] [sandbox_workspace_write]'
existing_config=""
[ -f "$target/config.toml" ] && existing_config=$(cat "$target/config.toml")
repo_config=$(cat "$repo_dir/config.toml")
merged_config=$(
  printf '%s\n' "$repo_config" | sed '/^[[:space:]]*\[/,$d'
  # The existing file without the owned root keys and tables. Blank root lines are dropped so reruns do not pile them up.
  printf '%s\n' "$existing_config" | awk -v owned_root="$owned_root" -v owned_tables=" $owned_tables " '
    /^[[:space:]]*\[/ { in_tables = 1; header = $0; gsub(/[[:space:]]/, "", header); skip = index(owned_tables, " " header " ") > 0 }
    !in_tables && NF && $0 !~ owned_root { print }
    in_tables && !skip { print }'
  # Codex's Linux sandbox cannot mount over a symlink, so a denied home path that is a link is denied at its target.
  printf '%s\n' "$repo_config" | sed -n '/^[[:space:]]*\[/,$p' | while IFS= read -r line; do
    case "$line" in
      '"~/'*'" = "deny"')
        path="${line#\"~/}"
        path="$HOME/${path%\" = \"deny\"}"
        if [ -L "$path" ]; then
          line="\"$(readlink -f "$path")\" = \"deny\""
        fi
        ;;
    esac
    printf '%s\n' "$line"
  done
)
check_home=$(mktemp -d "$HOME/.codex-setup-check.XXXXXX")
trap 'rm -rf "$check_home"' EXIT
printf '%s\n' "$merged_config" >"$check_home/config.toml"
if ! check_output=$(CODEX_HOME="$check_home" codex features list 2>&1 >/dev/null); then
  printf '%s\n' "$check_output" | grep -v '^WARNING' >&2
  echo "the merged config.toml was rejected by Codex; nothing was changed. Fix $target/config.toml and rerun." >&2
  exit 1
fi
if printf '%s\n' "$existing_config" | grep -Eq '^[[:space:]]*(sandbox_mode[[:space:]]*=|\[sandbox_workspace_write\])'; then
  echo "removed sandbox_mode and [sandbox_workspace_write] from config.toml; add extra writable folders as \"<path>\" = true under [permissions.setup.workspace_roots]" >&2
fi

backup="$backups/$(date +%Y%m%d-%H%M%S)"
mkdir -p "$backup"
for owned in AGENTS.md config.toml hooks.json hooks code-rules stacks agents rules/setup.rules; do
  [ ! -e "$target/$owned" ] || cp -R "$target/$owned" "$backup/"
done
cp -R "$skills_dir" "$backup/agents-skills"
find "$backups" -mindepth 1 -maxdepth 1 -type d | sort -r | tail -n +6 | while IFS= read -r old_backup; do
  rm -rf "$old_backup"
done

# Remove what the last run installed, so a skill or agent deleted from this repo is deleted here too.
if [ -f "$manifest" ]; then
  while IFS= read -r owned; do
    case "$owned" in
      *..*) ;;
      skills/?*) rm -rf "${skills_dir:?}/${owned#skills/}" ;;
      agents/?*.toml) rm -f "${target:?}/$owned" ;;
    esac
  done <"$manifest"
fi

rm -rf "$target/hooks" "$target/code-rules" "$target/stacks"
cp -R "$repo_dir/hooks" "$repo_dir/code-rules" "$repo_dir/stacks" "$target/"
chmod +x "$target"/hooks/*.sh
cp "$repo_dir/setup.rules" "$target/rules/setup.rules"
cp "$repo_dir/hooks.json" "$target/hooks.json"

# Codex has no path-scoped instructions, so AGENTS.md lists each rule file with its globs; write-guard.sh enforces them.
cp "$repo_dir/AGENTS.md" "$target/AGENTS.md"
{
  printf '\n## Rule files\n\n'
  printf 'Each rule file applies to the files its globs match. Read the ones that cover a file before planning a change to it; the first patch to such a file is refused once with the rule text.\n\n'
  for rule in "$repo_dir"/code-rules/*.md; do
    globs=$(awk 'NR == 1 && /^---$/ { inside = 1; next } inside && /^---$/ { exit } inside' "$rule" | sed -nE 's/^[[:space:]]*-[[:space:]]*"(.*)"[[:space:]]*$/`\1`/p' | paste -sd ' ' -)
    printf -- '- `%s/code-rules/%s`: %s\n' "$target" "$(basename "$rule")" "$globs"
  done
} >>"$target/AGENTS.md"

: >"$manifest.tmp"
for skill_dir in "$repo_dir"/skills/*/; do
  skill_name=$(basename "$skill_dir")
  rm -rf "${skills_dir:?}/$skill_name"
  mkdir -p "$skills_dir/$skill_name/agents"
  cp "$skill_dir/SKILL.md" "$skills_dir/$skill_name/SKILL.md"
  cp "$skill_dir/agents/openai.yaml" "$skills_dir/$skill_name/agents/openai.yaml"
  echo "skills/$skill_name" >>"$manifest.tmp"
done
for agent_file in "$repo_dir"/agents/*.toml; do
  agent_name=$(basename "$agent_file")
  cp "$agent_file" "$target/agents/$agent_name"
  echo "agents/$agent_name" >>"$manifest.tmp"
done
mv "$manifest.tmp" "$manifest"

printf '%s\n' "$merged_config" >"$target/config.toml.tmp"
mv "$target/config.toml.tmp" "$target/config.toml"

echo "installed into $target and $skills_dir (backup: $backup)"
echo "next: start codex, run /hooks, and trust the hooks; Codex runs a hook only after its exact definition is trusted"
