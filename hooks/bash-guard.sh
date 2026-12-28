#!/usr/bin/env bash
# PreToolUse hook (Bash). Covers what the permissions profile, the command rules and write-guard.sh cannot see inside a shell command:
#
#   - Any use of a real env file or a credential file (npmrc, netrc, envrc, git and gh credentials, pypirc, pgpass, my.cnf, docker and kube configs, ~/.ssh, ~/.aws, pem/key/p12/pfx/jks/keystore files, SSH keys, service-account JSON), and shell writes to lockfiles, migrations, .git internals and Codex config files (config.toml, hooks.json, rules/).
#   - Git commands that stage, stash, commit, or push, including the ones that commit under another name (merge, pull, revert, cherry-pick, am) and ones behind global options or a wrapper (`git -C . commit`, `bash -c "git push"`), plus wrapped `gh pr merge`, which the command rules do not match.
#   - Privilege escalation (`sudo`, `pkexec`, `su`, `doas`, `run0`, `passwd`, `chsh`) and AUR helpers (`paru`, `yay`).
#   - Destructive commands a command rule cannot match by prefix (`find ... -delete`, `git checkout <ref> -- <path>`); their prefix forms prompt.
#   - Shell writes by the agents whose instructions say they never edit anything.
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
command=""
agent_type=""
{
  IFS= read -r -d '' command || true
  IFS= read -r -d '' agent_type || true
} < <(jq -j '[
  (.tool_input.command // ""),
  (.agent_type // "")
] | map(tostring + "\u0000") | add' <<<"$input" 2>/dev/null || true)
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

if printf '%s' "$command" | grep -Eq '(^|[^[:alnum:]_.-])git([[:space:]]+(-[Cc][[:space:]]+[^[:space:]]+|--?[[:alnum:]-]+(=[^[:space:]]+)?))*[[:space:]]+(add|stage|rm|mv|commit|commit-tree|push|stash|merge|pull|revert|cherry-pick|am|update-index)($|[^[:alnum:]_-])'; then
  block "staging, stashing, committing, merging, pulling, and pushing are the user's. Reply with the commit message and stop."
fi
if printf '%s' "$command" | grep -Eq '(^|[^[:alnum:]_.-])gh[[:space:]]+pr[[:space:]]+merge($|[^[:alnum:]_-])'; then
  block "merging pull requests is the user's."
fi

if printf '%s' "$command" | grep -Eq '(^|[[:space:];|&(`"'"'"'/])(sudo|pkexec|su|doas|run0|passwd|chsh|paru|yay)($|[[:space:];|&)`"'"'"'])'; then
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

if printf '%s' "$command" | grep -Eq '(^|[^[:alnum:]_.-])find[[:space:]].*[[:space:]]-delete($|[[:space:]])'; then
  block "find -delete removes files without asking the user. List the matches with find, then delete them with rm -r, which asks first."
fi
if printf '%s' "$command" | grep -Eq '(^|[^[:alnum:]_.-])git([[:space:]]+-[^[:space:]]+)*[[:space:]]+checkout[[:space:]]+[^-][^[:space:]]*[[:space:]]+--([[:space:]]|$)'; then
  block "git checkout <ref> -- <path> discards changes without asking the user. Use git restore --source <ref> <path>, which asks first."
fi

case "$agent_type" in
  architect | explorer | pr-writer | researcher | reviewer)
    # Quoted text is a search pattern or a format, not a write.
    if printf '%s' "$command" | sed -E "s#'[^']*'##g; s#\"[^\"]*\"##g; s#>[[:space:]]*/dev/null##g" | grep -Eq "$writes"; then
      block "the $agent_type agent reads and reports; it never changes files. Run a read-only command instead."
    fi
    ;;
esac

exit 0
