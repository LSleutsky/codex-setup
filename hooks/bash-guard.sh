#!/usr/bin/env bash
# PreToolUse hook (Bash). Covers what the permissions profile and command rules cannot see inside a shell command:
#
#   - Any use of a real env file or a credential file (npmrc, netrc, envrc, git and gh credentials, pypirc, pgpass, my.cnf, docker and kube configs, ~/.ssh, ~/.aws, pem/key/p12/pfx/jks/keystore files, SSH keys, service-account JSON), and shell writes to lockfiles, migrations, .git internals and Codex config files (config.toml, hooks.json, rules/).
#   - Git commands that stage, stash, commit, or push, including the ones that commit under another name (merge, pull, revert, cherry-pick, am) and ones behind global options or a wrapper (`git -C . commit`, `bash -c "git push"`), plus wrapped `gh pr merge`, which the command rules do not match.
#   - Privilege escalation (`sudo`, `pkexec`, `su`, `doas`, `run0`, `passwd`, `chsh`) and AUR helpers (`paru`, `yay`).
#   - Commands requiring approval in Claude, including wrapped and chained forms.
#   - Shell writes during review.
#
# Exit 2 blocks and shows stderr to Codex.
set -u

block() {
  printf 'Blocked: %s\n' "$1" >&2
  exit 2
}

command -v jq >/dev/null 2>&1 || block "jq is missing, so the shell guard cannot check this command. Install jq."
input=$(cat)
jq -e . >/dev/null 2>&1 <<<"$input" || block "the hook input is not valid JSON."
command=$(jq -r '.tool_input.command // ""' <<<"$input")
[ -n "$command" ] || exit 0

# An env or credential file path anywhere in the command blocks, including inside quotes, after `--flag=`, and in inline code.
# Example env files hold no secrets; reading them is fine, copying one to a real env file is the user's job.
# A name is a path only when nothing before it makes it part of a longer word (`process.env`), a glob (`*.env`) or a regex (`\.env`).
path_start='(^|[^[:alnum:]_.*\\-])'
without_examples=$(printf '%s' "$command" | sed -E 's#\.env\.(example|sample|template)($|[^[:alnum:]_.-])#\2#g')
if printf '%s' "$without_examples" | grep -Eq "$path_start"'\.env($|[^[:alnum:]_-])'; then
  block "env files hold secrets and stay out of the session. Read .env.example for variable names, or ask the user."
fi
if printf '%s' "$command" | grep -Eq "$path_start"'(\.(npmrc|netrc|envrc(\.[^[:space:]"'"'"';|&]*)?|git-credentials|pypirc|pgpass|my\.cnf|config/gh/hosts\.yml|docker/config\.json|kube/config)($|[^[:alnum:]_.-])|\.(ssh|aws)/)' ||
  printf '%s' "$command" | grep -Eq '(\.(pem|key|p12|pfx|jks|keystore)|id_(rsa|ed25519|ecdsa|dsa)[[:alnum:]_.-]*|service-account[^[:space:]"'"'"';|&]*\.json)($|[^[:alnum:]_.-])'; then
  block "credential files hold tokens and stay out of the session. Ask the user."
fi

git_command='(^|[^[:alnum:]_.-])git([[:space:]]+(-[Cc][[:space:]]+[^[:space:]]+|--?[[:alnum:]-]+(=[^[:space:]]+)?))*[[:space:]]+'
if printf '%s' "$command" | grep -Eq "$git_command"'(add|stage|rm|mv|commit|commit-tree|push|stash|merge|pull|revert|cherry-pick|am|update-index)($|[^[:alnum:]_-])'; then
  block "staging, stashing, committing, merging, pulling, and pushing are the user's. Use a read-only command."
fi
if printf '%s' "$command" | grep -Eq '(^|[^[:alnum:]_.-])gh[[:space:]]+pr[[:space:]]+merge($|[^[:alnum:]_-])'; then
  block "merging pull requests is the user's."
fi

if printf '%s' "$command" | grep -Eq '(^|[^[:alnum:]_./-]|/)(sudo|sudoedit|pkexec|su|doas|run0|passwd|chsh|paru|yay)($|[^[:alnum:]_.-])'; then
  block "commands that raise privileges or manage system packages are the user's. Name the command and stop."
fi

protected='(package-lock\.json|pnpm-lock\.yaml|yarn\.lock|bun\.lockb?|Cargo\.lock|go\.sum|uv\.lock|poetry\.lock|(^|[[:space:]"'"'"'/])migrations?/|(^|[[:space:]"'"'"'/])\.git(/|[[:space:]"'"'"']|$)|\.codex/(config\.toml|hooks\.json|rules/))'
write_cmds='(^|[^[:alnum:]_-])(rm|mv|cp|tee|truncate|dd|touch|ln|rsync|unlink|patch|chmod|chown)[[:space:]]|sed[[:space:]]+(-[^[:space:]]+[[:space:]]+)*-(-in-place|[[:alnum:]]*i)|perl[[:space:]]+-[[:alnum:]]*i|(node|deno|bun|python[0-9.]*|ruby|perl)[[:space:]]+(--eval|--print|-[[:alnum:]]*[ecp])([[:space:]]|$)'
redir_protected=">[[:space:]]*[\"']?[^[:space:];|&]*${protected}"
writes="${write_cmds}|[^0-9&=-]>"
# A redirect targeting another file (such as `grep foo migrations/001.sql > /tmp/out`) does not write the protected path.
if printf '%s' "$command" | grep -Eq "$protected" &&
  { printf '%s' "$command" | grep -Eq "$write_cmds" || printf '%s' "$command" | grep -Eq "$redir_protected"; }; then
  block "lockfiles, migrations, .git internals and Codex config files change only through their own tool or by the user. Say what must change and stop."
fi

# Native prompt rules cover literal prefixes in simple shell chains. Keep opaque scripts on the guarded path.
dependencies='(npm[[:space:]]+(install|i|uninstall|publish)|(pnpm|yarn)[[:space:]]+(add|install|remove|publish)|bun[[:space:]]+(add|install|i|remove|rm|update|publish)|vp[[:space:]]+(install|i|add|remove|rm|un|uninstall|update|up|publish)|pip3?[[:space:]]+install|uv[[:space:]]+(add|remove|sync|publish)|poetry[[:space:]]+(add|remove|install|update|publish)|cargo[[:space:]]+(add|remove|install|update|publish)|go[[:space:]]+get)'
destructive_git='(reset|clean|restore|rebase|branch[[:blank:]]+-D|tag[[:blank:]]+-d|checkout[[:blank:]]+(--|\.))'
recursive_rm='rm[[:blank:]]+(-r|-rf|-fr|-R|-Rf|-fR|--recursive)'
words='[[:alnum:]_./:@+-]+([[:blank:]]+[[:alnum:]_./:@+-]+)*'
chain="^[[:blank:]]*$words([[:blank:]]*(&&|[|][|]|[;|])[[:blank:]]*$words)*[[:blank:]]*$"
if [[ "$command" =~ $chain ]]; then
  unchecked=""
  while IFS= read -r part; do
    if ! [[ "$part" =~ ^[[:blank:]]*($dependencies|git[[:blank:]]+$destructive_git|$recursive_rm)([[:blank:]]|$) ]]; then
      unchecked+="$part;"
    fi
  done < <(printf '%s\n' "$command" | tr -s ';&|' '\n')
  command="$unchecked"
fi

if printf '%s' "$command" | grep -Eq "(^|[^[:alnum:]_.-])($dependencies|pip[0-9.]+[[:space:]]+install)($|[^[:alnum:]_-])" ||
  printf '%s' "$command" | grep -Eq '(^|[^[:alnum:]_.-])rm([[:space:]]+-[^[:space:]]+)*[[:space:]]+(-[[:alnum:]]*[rR][[:alnum:]]*|--recursive)($|[^[:alnum:]_-])' ||
  printf '%s' "$command" | grep -Eq '(^|[^[:alnum:]_.-])find[[:space:]].*[[:space:]]-delete($|[^[:alnum:]_-])' ||
  printf '%s' "$command" | grep -Eq "$git_command"'(reset|clean|restore|rebase|branch[[:space:]]+-D|tag[[:space:]]+-d|checkout[[:space:]]+([^-][^[:space:]]*[[:space:]]+)?(--|\.))($|[^[:alnum:]_./-])'; then
  block "No verified approval prompt for this form. Present the exact command to the user."
fi

# Quoted text is a search pattern or a format, not a write.
if printf '%s' "$command" | sed -E "s#'[^']*'##g; s#\"[^\"]*\"##g; s#>[[:space:]]*/dev/null##g" | grep -Eq "$writes"; then
  block "review is read-only."
fi

exit 0
