#!/usr/bin/env bash
# Installs this repo into a throwaway HOME and checks every piece: the config merge and its rerun, what Codex renders
# into the model's prompt, the command rules, and each hook against Codex-shaped input. Touches nothing outside that HOME.
set -u

repo_dir=$(cd "$(dirname "$0")" && pwd)
scratch=$(mktemp -d "$HOME/.codex-setup-verify.XXXXXX")
trap 'rm -rf "$scratch"' EXIT
export HOME="$scratch/home"
unset CODEX_HOME
export TMPDIR="$scratch/tmp"
mkdir -p "$HOME/.codex" "$TMPDIR"
codex_home="$HOME/.codex"
# Where a terminal would find the installed launcher.
export PATH="$HOME/.local/bin:$PATH"
failures=0

check() {
  if [ "$2" = "$3" ]; then
    printf 'PASS  %s\n' "$1"
  else
    printf 'FAIL  %s: expected %s, got %s\n' "$1" "$3" "$2"
    failures=$((failures + 1))
  fi
}
has() { grep -qF -- "$2" "$1" && echo yes || echo no; }

# 1. Install over a config that holds machine-local keys and the sandbox keys that override default_permissions.
cat >"$codex_home/config.toml" <<'EOF'
model = "kept-model"
approval_policy = "never"
approvals_reviewer = "auto_review"
sandbox_mode = "workspace-write"

[sandbox_workspace_write]
writable_roots = ["/somewhere"]

[projects."/work/app"]
trust_level = "trusted"

[permissions.setup.workspace_roots]
"/work/shared" = true
EOF
# What Omarchy and other tools leave: a shared AGENTS.md link, a linked skill, and a hook of their own.
mkdir -p "$HOME/.agents" "$codex_home/skills" "$codex_home/hooks" "$scratch/shared/linked-skill"
printf 'shared rules\n' >"$HOME/.agents/AGENTS.md"
ln -s "$HOME/.agents/AGENTS.md" "$codex_home/AGENTS.md"
printf -- '---\nname: linked-skill\ndescription: A skill another tool linked.\n---\n' >"$scratch/shared/linked-skill/SKILL.md"
ln -s "$scratch/shared/linked-skill" "$codex_home/skills/linked-skill"
printf '#!/bin/sh\nexit 0\n' >"$codex_home/hooks/other-hook.sh"
chmod +x "$codex_home/hooks/other-hook.sh"
mkdir -p "$HOME/.agents/skills/ac" "$codex_home/agents"
touch "$codex_home/agents/reviewer.toml" "$codex_home/agents/other.toml" "$codex_home/hooks/stop-check.sh"
printf '%s\n' skills/ac agents/reviewer.toml hooks/stop-check.sh >"$codex_home/.codex-setup-manifest"
printf '{"hooks":{"Stop":[{"hooks":[{"type":"command","command":"~/.codex/hooks/stop-check.sh"}]}],"SessionStart":[{"hooks":[{"type":"command","command":"~/.codex/hooks/other-hook.sh"}]}]}}\n' >"$codex_home/hooks.json"
bash "$repo_dir/install.sh" >"$scratch/install1.log" 2>&1
check "install exits 0" "$?" "0"
cp "$codex_home/config.toml" "$scratch/config1.toml"
bash "$repo_dir/install.sh" >"$scratch/install2.log" 2>&1
check "reinstall exits 0" "$?" "0"
check "reinstall leaves config.toml identical" "$(cmp -s "$scratch/config1.toml" "$codex_home/config.toml" && echo same)" "same"
check "config.toml mode is 600" "$(ls -l "$codex_home/config.toml" | cut -c1-10)" "-rw-------"
check "config keeps model" "$(has "$codex_home/config.toml" 'model = "kept-model"')" "yes"
check "config keeps [projects]" "$(has "$codex_home/config.toml" '[projects."/work/app"]')" "yes"
check "config removes legacy write grants" "$(has "$codex_home/config.toml" '"/work/shared" = true')" "no"
check "config drops sandbox_mode" "$(has "$codex_home/config.toml" 'sandbox_mode')" "no"
check "config drops [sandbox_workspace_write]" "$(has "$codex_home/config.toml" '[sandbox_workspace_write]')" "no"
check "codex accepts config.toml" "$(CODEX_HOME="$codex_home" codex features list >/dev/null 2>&1 && echo ok)" "ok"
check "hooks.json parses" "$(jq -e .hooks "$codex_home/hooks.json" >/dev/null && echo ok)" "ok"
check "hook scripts are executable" "$(find "$codex_home/hooks" -name '*.sh' ! -perm -u+x | wc -l | tr -d ' ')" "0"
check "every hook command exists" "$(jq -r '.. | .command? // empty' "$codex_home/hooks.json" | cut -d' ' -f1 | sed "s#^~#$HOME#" | while read -r c; do [ -x "$c" ] || echo "$c"; done | wc -l | tr -d ' ')" "0"
check "only unrelated agent remains" "$(ls "$codex_home/agents")" "other.toml"
check "only review skill installed" "$(ls "$HOME/.agents/skills")" "review"
check "old hook script removed" "$([ ! -e "$codex_home/hooks/stop-check.sh" ] && echo yes)" "yes"
check "old hook registration removed" "$(has "$codex_home/hooks.json" stop-check.sh)" "no"
check "every skill is manual only" "$(grep -L 'allow_implicit_invocation: false' "$HOME"/.agents/skills/*/agents/openai.yaml | wc -l | tr -d ' ')" "0"
check "nothing installed points into ~/.claude" "$(grep -rlE '\.claude/|CLAUDE_' "$codex_home/AGENTS.md" "$codex_home/agents" "$codex_home/hooks" "$HOME/.agents/skills" | wc -l | tr -d ' ')" "0"
check "another tool's hook is kept once" "$(grep -c 'other-hook.sh' "$codex_home/hooks.json")" "1"
check "another tool's hook script is kept" "$([ -x "$codex_home/hooks/other-hook.sh" ] && echo yes || echo no)" "yes"
check "only the guard and other tool are registered" "$(jq -r '.hooks[][].hooks[].command' "$codex_home/hooks.json" | sort)" "$(printf '%s\n' '~/.codex/hooks/bash-guard.sh' '~/.codex/hooks/other-hook.sh')"
check "shared AGENTS.md is untouched" "$(cat "$HOME/.agents/AGENTS.md")" "shared rules"
check "AGENTS.md is this repo's" "$([ ! -L "$codex_home/AGENTS.md" ] && cmp -s "$repo_dir/AGENTS.md" "$codex_home/AGENTS.md" && echo yes)" "yes"
check "codex on PATH is the launcher" "$(CODEX_SETUP_PROBE=1 codex)" "codex-setup-launcher"

# 2. What Codex puts in front of the model, rendered offline in a React repo.
repo="$scratch/app"
mkdir -p "$repo/src"
git -C "$repo" init -q
printf '{"dependencies":{"react":"19.0.0"}}\n' >"$repo/package.json"
(cd "$repo" && CODEX_HOME="$codex_home" codex debug prompt-input hi >"$scratch/prompt.json")
check "codex renders the prompt" "$?" "0"
jq -r '.. | strings' "$scratch/prompt.json" >"$scratch/prompt.txt"
check "prompt holds AGENTS.md" "$(has "$scratch/prompt.txt" 'Independent code review')" "yes"
check "prompt holds the read denials" "$(has "$scratch/prompt.txt" 'denies reading these paths')" "yes"
check "review profile is read-only" "$(has "$codex_home/config.toml" 'extends = ":read-only"')" "yes"
check "rule prompts enabled" "$(has "$codex_home/config.toml" 'rules = true')" "yes"
check "general escalation disabled" "$(has "$codex_home/config.toml" 'sandbox_approval = false')" "yes"
check "approval goes to the user" "$(has "$codex_home/config.toml" 'approvals_reviewer = "user"')" "yes"
check "no setup write grants" "$(has "$codex_home/config.toml" '= "write"')" "no"
# Manual-only skills stay out of the prompt's skill list by design; `$name` still invokes them.
check "prompt lists a linked skill" "$(has "$scratch/prompt.txt" '/linked-skill/SKILL.md')" "yes"
check "review skill matches source" "$(cmp -s "$repo_dir/skills/review/SKILL.md" "$HOME/.agents/skills/review/SKILL.md" && echo yes)" "yes"
check "review requires explicit invocation" "$(has "$scratch/prompt.txt" "$HOME/.agents/skills/review/SKILL.md")" "no"

# 3. Command rules.
rule() { codex execpolicy check --rules "$codex_home/rules/setup.rules" -- "$@" | jq -r '.decision // "none"'; }
check "rule: git add" "$(rule git add .)" "forbidden"
check "rule: git commit" "$(rule git commit -m x)" "forbidden"
check "rule: git push" "$(rule git push origin main)" "forbidden"
check "rule: git stash" "$(rule git stash)" "forbidden"
check "rule: gh pr merge" "$(rule gh pr merge 1)" "forbidden"
check "rule: sudoedit" "$(rule sudoedit config)" "forbidden"
check "rule: git pull" "$(rule git pull)" "forbidden"
check "rule: npm install" "$(rule npm install react)" "prompt"
check "rule: npm publish" "$(rule npm publish)" "prompt"
check "rule: pip3 install" "$(rule pip3 install package)" "prompt"
check "rule: bun add" "$(rule bun add zod)" "prompt"
check "rule: uv sync" "$(rule uv sync)" "prompt"
check "rule: poetry add" "$(rule poetry add httpx)" "prompt"
check "rule: rm -rf" "$(rule rm -rf dist)" "prompt"
check "rule: git reset" "$(rule git reset --hard)" "prompt"
check "rule: git checkout --" "$(rule git checkout -- a.ts)" "prompt"
check "rule: git status" "$(rule git status)" "none"

# 4. Hooks, fed the input Codex sends.
hooks="$codex_home/hooks"
event() { jq -cn --arg e "$1" --arg cwd "$repo" --arg extra "$2" '{session_id:"v",turn_id:"u",cwd:$cwd,hook_event_name:$e,model:"m",permission_mode:"default",transcript_path:null} + ($extra | fromjson)'; }
bash_guard() { event PreToolUse "$(jq -cn --arg c "$1" '{tool_name:"Bash",tool_input:{command:$c}}')" | "$hooks/bash-guard.sh" 2>/dev/null; echo $?; }
check "bash-guard: cat .env" "$(bash_guard 'cat .env')" "2"
check "bash-guard: cat .env.local" "$(bash_guard 'cat apps/web/.env.local')" "2"
check "bash-guard: cat .env.example" "$(bash_guard 'cat .env.example')" "0"
check "bash-guard: process.env in code" "$(bash_guard 'grep -r process.env src')" "0"
check "bash-guard: ssh key" "$(bash_guard 'cat ~/.ssh/id_ed25519')" "2"
check "bash-guard: key file" "$(bash_guard 'cat certs/private.key')" "2"
check "bash-guard: service account json" "$(bash_guard 'cat service-account-prod.json')" "2"
check "bash-guard: git -C . commit" "$(bash_guard 'git -C . commit -m x')" "2"
check "bash-guard: wrapped git push" "$(bash_guard 'bash -c "git push"')" "2"
check "bash-guard: wrapped gh pr merge" "$(bash_guard 'bash -c "gh pr merge 1"')" "2"
check "bash-guard: git pull" "$(bash_guard 'git pull')" "2"
check "bash-guard: git status" "$(bash_guard 'git status --short')" "0"
check "bash-guard: sudo" "$(bash_guard 'sudo ls')" "2"
check "bash-guard: wrapped sudo" "$(bash_guard 'bash -c "/usr/bin/sudo ls"')" "2"
check "bash-guard: sudoedit" "$(bash_guard 'sudoedit config')" "2"
check "bash-guard: wrapped install" "$(bash_guard 'bash -c "pnpm install"')" "2"
check "bash-guard: direct install reaches prompt" "$(bash_guard 'npm install react')" "0"
check "bash-guard: chained publish reaches prompt" "$(bash_guard 'npm test && npm publish')" "0"
check "bash-guard: recursive delete reaches prompt" "$(bash_guard 'rm -rf dist')" "0"
check "bash-guard: git reset reaches prompt" "$(bash_guard 'git reset --hard')" "0"
check "bash-guard: prompt cannot mask a write" "$(bash_guard 'npm publish && touch marker')" "2"
check "bash-guard: prompt cannot mask a secret" "$(bash_guard 'cat .env && npm publish')" "2"
check "bash-guard: complex install" "$(bash_guard 'MODE=test npm install')" "2"
check "bash-guard: wrapped recursive delete" "$(bash_guard 'bash -c "rm -rf build"')" "2"
check "bash-guard: wrapped find delete" "$(bash_guard 'bash -c "find build -delete"')" "2"
check "bash-guard: destructive git with options" "$(bash_guard 'git -C app reset --hard')" "2"
check "bash-guard: wrapped checkout" "$(bash_guard 'bash -c "git checkout HEAD -- src"')" "2"
check "bash-guard: merge base" "$(bash_guard 'git merge-base HEAD main')" "0"
check "bash-guard: dependency listing" "$(bash_guard 'npm ls')" "0"
check "bash-guard: pkexec" "$(bash_guard 'true && pkexec ls')" "2"
check "bash-guard: AUR helper" "$(bash_guard 'paru -Syu')" "2"
check "bash-guard: write to a lockfile" "$(bash_guard 'echo x > package-lock.json')" "2"
check "bash-guard: write to a migration" "$(bash_guard 'echo x > migrations/001.sql')" "2"
check "bash-guard: read migration" "$(bash_guard 'grep foo migrations/001.sql')" "0"
check "bash-guard: block redirected writes" "$(bash_guard 'grep foo migrations/001.sql > /tmp/out')" "2"
check "bash-guard: find -delete" "$(bash_guard 'find . -name x -delete')" "2"
check "bash-guard: reviewer writes" "$(bash_guard 'echo x > a.txt')" "2"
check "bash-guard: reviewer reads" "$(bash_guard 'git diff HEAD')" "0"

# 5. The launcher: codex starts from any directory, and secret files stay unreadable.
other="$scratch/other"
deep="$repo/1/2/3/4/5/6/7/8/9/10"
mkdir -p "$repo/apps/[id]" "$repo/a b" "$repo/certs" "$repo/locked/no" "$HOME/project" "$other" "$deep" "$scratch/wrapper" "$scratch/account"
for secret in "$repo/.env" "$repo/apps/[id]/.env.local" "$repo/a b/x.key" "$deep/.env" "$other/.env" "$HOME/project/.env" "$scratch/target.txt"; do
  echo secret >"$secret"
done
ln -s "$scratch/target.txt" "$repo/certs/.env"
printf -- '-----BEGIN CERTIFICATE-----\n' >"$repo/certs/public.pem"
printf -- '-----BEGIN CERTIFICATE-----\n-----BEGIN PRIVATE KEY-----\n' >"$repo/certs/both.pem"
echo text >"$repo/plain.txt"
# From directory $1, prints `starts` when the sandbox runs, then whether a command in it can read file $2.
reads() {
  (cd "$1" && codex sandbox -- sh -c 'echo starts; cat "$1" >/dev/null 2>&1 && echo readable || echo denied' sh "$2" 2>/dev/null) | tr '\n' ' '
}
check "launcher: workspace writes denied" "$(cd "$repo" && codex sandbox -- sh -c 'echo starts; if touch review-write 2>/dev/null; then echo writable; else echo denied; fi' | tr '\n' ' ')" "starts denied "
check "launcher: plain file" "$(reads "$repo" plain.txt)" "starts readable "
check "launcher: private key in a pem" "$(reads "$repo" certs/both.pem)" "starts denied "
check "launcher: folder with a space" "$(reads "$repo" 'a b/x.key')" "starts denied "
check "launcher: folder with brackets" "$(reads "$repo" 'apps/[id]/.env.local')" "starts denied "
chmod 111 "$repo/locked/no"
for dir in "$HOME" / /tmp "$repo" "$repo/apps/[id]"; do
  check "launcher: starts in $dir beside a locked folder" "$(reads "$dir" plain.txt | cut -d' ' -f1)" "starts"
done
check "launcher: secret beside a locked folder" "$(reads "$repo" .env)" "starts denied "

# macOS matches wildcards inside the launch directory only, so the rest is what the search adds on Linux.
if [ "$(uname -s)" != Darwin ]; then
  for dir in "$HOME" / /tmp "$repo"; do
    check "launcher: another project's secret, from $dir" "$(reads "$dir" "$HOME/project/.env")" "starts denied "
  done
  check "launcher: /tmp is read-only from /" "$(cd / && codex sandbox -- sh -c 'echo starts; if f=$(TMPDIR=/tmp mktemp); then rm "$f"; else echo denied; fi' 2>/dev/null | tr '\n' ' ')" "starts denied "
  check "launcher: -C into a folder the user cannot write" "$(cd "$repo" && codex -C / sandbox -- echo starts 2>/dev/null)" "starts"
  check "launcher: public certificate" "$(reads "$repo" certs/public.pem)" "starts readable "
  check "launcher: ten folders deep" "$(reads "$repo" "$deep/.env")" "starts denied "
  check "launcher: target of a link" "$(reads "$repo" "$scratch/target.txt")" "starts denied "
  check "launcher: secret under --add-dir" "$(cd "$repo" && codex --add-dir "$other" sandbox -- sh -c 'echo starts; cat "$1" 2>/dev/null' sh "$other/.env" 2>/dev/null)" "starts"
  mkdir -p "$repo/apps/locked/no"
  chmod 111 "$repo/apps/locked/no"
  check "launcher: brackets beside a locked folder" "$(reads "$repo" .env)" "starts denied "
  check "launcher: names the file it cannot block" "$(cd "$repo" && codex sandbox -- true 2>&1 | grep -cF 'cannot block 1 secret files')" "1"
  chmod 755 "$repo/apps/locked/no"
  mkdir -p "$HOME/many"
  (cd "$HOME/many" && seq 1 1500 | sed 's/$/.key/' | xargs touch)
  check "launcher: 1500 secret files" "$(reads "$repo" .env)" "starts denied "
  rm -rf "$HOME/many"
fi
chmod 755 "$repo/locked/no"

# A wrapper such as Omarchy's account switcher, which puts itself first and then searches PATH again.
cat >"$scratch/wrapper/codex" <<EOF
#!/usr/bin/env bash
echo run >>"$scratch/wrapper.log"
next=\$(type -aP codex | grep -vF "$scratch/wrapper/" | head -n 1)
export PATH="$scratch/wrapper:\${PATH//"$scratch/wrapper:"/}"
exec "\$next" "\$@"
EOF
chmod +x "$scratch/wrapper/codex"
check "launcher: behind a wrapper" "$(PATH="$scratch/wrapper:$PATH" && reads "$repo" .env)" "starts denied "
check "launcher: in front of a wrapper" "$(PATH="$HOME/.local/bin:$scratch/wrapper:${PATH#*:}" && reads "$repo" .env)" "starts denied "
check "launcher: the wrapper ran both times" "$([ "$(wc -l <"$scratch/wrapper.log")" -ge 2 ] && echo yes)" "yes"
check "launcher: an account without this setup" "$(export CODEX_HOME="$scratch/account" && reads "$repo" .env)" "starts denied "

# Another codex already in ~/.local/bin, where the official installer puts it.
rm "$HOME/.local/bin/codex"
printf '#!/bin/sh\necho official\n' >"$HOME/.local/bin/codex"
chmod +x "$HOME/.local/bin/codex"
bash "$repo_dir/install.sh" >/dev/null 2>"$scratch/install3.log"
check "install says when PATH misses the launcher" "$?$(grep -c 'ACTION NEEDED' "$scratch/install3.log")" "11"
check "install leaves the other codex alone" "$("$HOME/.local/bin/codex")" "official"
check "the PATH line it prints works" "$(PATH="$HOME/.codex/bin:$PATH" && CODEX_SETUP_PROBE=1 codex)" "codex-setup-launcher"

printf '\n%s failed\n' "$failures"
[ "$failures" -eq 0 ]
