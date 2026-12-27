#!/usr/bin/env bash
# Builds ~/.codex and ~/.agents/skills from this repo. Run after cloning, and again after any change here.
#
# Owned by this repo, replaced every run:
#   1. AGENTS.md, hooks/, code-rules/, stacks/, bin/codex, rules/setup.rules, and this repo's entries in hooks.json
#   2. ~/.agents/skills/<name> and agents/<name>.toml for every name in this repo
#   3. In config.toml: approval_policy, default_permissions, [history], [permissions.setup],
#      [permissions.setup.filesystem] and [permissions.setup.filesystem.":workspace_roots"]. sandbox_mode and
#      [sandbox_workspace_write] are removed, since Codex does not combine them with default_permissions.
#
# Machine-local, never touched:
#   1. context/, worklogs/ and docs/ (written by $map, $note, $log, $design-doc)
#   2. Any skill or agent not from this repo, and rules/default.rules, where Codex saves approvals
#   3. Hooks in hooks.json that other tools added
#   4. Auth, sessions, and every other config.toml key, including [permissions.setup.workspace_roots]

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
      ('"~/'*'" = "deny"')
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

# Hooks that other tools added to hooks.json are kept, after this repo's.
existing_hooks="{}"
[ -s "$target/hooks.json" ] && existing_hooks=$(cat "$target/hooks.json")
merged_hooks=$(jq --argjson existing "$existing_hooks" '
  ($existing.hooks // {} | map_values(map(.hooks |= map(select((.command // "") | startswith("~/.codex/hooks/") | not))) | map(select(.hooks | length > 0)))) as $others
  | reduce ($others | to_entries[]) as $event (.; .hooks[$event.key] += $event.value)' "$repo_dir/hooks.json") ||
  { echo "$target/hooks.json could not be merged. Fix or remove it and rerun; nothing was changed." >&2; exit 1; }

# Omarchy links AGENTS.md to the file every agent shares; cp would write through the link and overwrite that file.
if [ -L "$target/AGENTS.md" ] && [ "$target/AGENTS.md" -ef "$HOME/.agents/AGENTS.md" ]; then
  rm -f "$target/AGENTS.md"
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
printf '%s\n' "$merged_hooks" >"$target/hooks.json"
mkdir -p "$target/bin" "$HOME/.local/bin"
cp "$repo_dir/bin/codex" "$target/bin/codex"
chmod +x "$target/bin/codex"
# Another codex in ~/.local/bin, such as the official installer's, is left alone; the PATH check at the end covers that case.
if [ ! -e "$HOME/.local/bin/codex" ] && [ ! -L "$HOME/.local/bin/codex" ]; then
  ln -s "$target/bin/codex" "$HOME/.local/bin/codex"
fi

cp "$repo_dir/AGENTS.md" "$target/AGENTS.md"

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

if [ "$(CODEX_SETUP_PROBE=1 codex --version 2>/dev/null)" != codex-setup-launcher ]; then
  echo "ACTION NEEDED: this terminal starts codex without the secret file rules. Add this as the last line of your shell startup file (~/.zshrc or ~/.bashrc), open a new terminal, and rerun:" >&2
  echo '  export PATH="$HOME/.codex/bin:$PATH"' >&2
  exit 1
fi
