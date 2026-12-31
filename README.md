# Codex setup

Global Codex setup for independent review of Claude Code changes.

## Review a phase

After Claude finishes its own review and stops, open a fresh Codex session in the same checkout. Paste the original documents or point to readable files. Leave out Claude's reasoning and findings.

```text
$review
Acceptance criteria including approved amendments: docs/ticket.md
Full approved plan: docs/plan.md
Completed phase: 2
```

By default the phase is all outstanding changes against HEAD, including staged and untracked files. For a committed phase supply both the commit immediately before the phase and its final commit. For the whole branch replace the phase line with `Final review against origin/main` using the actual target branch. This includes outstanding changes.

The skill reviews in one session without applying fixes. It reports verified issues or `No findings.` Resolve missing inputs for `Review incomplete.` and check the selected range for `Nothing to review.` Send accepted findings to Claude yourself. Start another review only when needed.

After installation the default sandbox is read-only. Existing sessions keep their current permissions.

## Install on any machine

Requires Codex, `jq`, `git`, and bash.

```bash
git clone <this repo> ~/.local/share/codex-setup
bash ~/.local/share/codex-setup/install.sh
```

Then start `codex`, run `/hooks`, and trust the Bash guard. Codex runs a hook only after you trust its exact definition, so do this again whenever an install changes `hooks.json`. Rerun the installer after every pull or edit. `bash verify.sh` installs into a throwaway HOME and checks every piece; it touches nothing else.

On Omarchy, rerun the installer if Omarchy relinks `~/.codex/AGENTS.md` to shared instructions. The installer replaces the link and leaves its target alone. Herdr is optional.

## What the installer does

Writes to `~/.codex` and `~/.agents/skills`.

- Replaces `AGENTS.md`, `code-rules/`, `stacks/`, `bin/codex`, `rules/setup.rules`, its own entries in `hooks.json`, and the shell scripts and review skill in this repo. A hook, skill, or agent deleted here is deleted there on the next run; hook scripts other tools placed in `~/.codex/hooks/` are kept.
- In `config.toml`, replaces `approval_policy`, `approvals_reviewer`, `default_permissions`, `[history]`, `[permissions.setup]`, `[permissions.setup.filesystem]`, and `[permissions.setup.filesystem.":workspace_roots"]`. It removes `sandbox_mode`, `[sandbox_workspace_write]` and legacy `[permissions.setup.workspace_roots]` grants. Codex checks the merged file before anything is written; a file it rejects stops the run with nothing changed.
- Links `~/.local/bin/codex` to the launcher when nothing is there. If your terminal would still start codex without the launcher, it prints the `PATH` line to add and exits 1.
- Never touches hooks other tools added, `context/`, `worklogs/`, `docs/`, other skills and agents, `rules/default.rules` (where Codex saves "always allow" approvals), auth, sessions, or any other `config.toml` key.
- Backs up what it replaces to `~/.codex-setup-backups/`, keeping the last 5.

## What loads when

- `AGENTS.md` sets the independent review role. This setup ships one manual skill, `$review`, and no custom agents.
- `code-rules/` and `stacks/` are references for specific risks. No project history or framework guides are injected at startup.
- `hooks/bash-guard.sh` checks shell commands for credential access, writes and destructive operations. The skill uses `hooks/base-ref.sh` to find the default target when needed.
- No setup hook snapshots changes, formats code, runs checks or sends findings to Claude. Other tools' hooks run independently.

## Permissions

- The `setup` profile is read-only. Granular approvals enable command rule prompts only. `approvals_reviewer = "user"` routes those prompts to you.
  - Review the entire command before approving. An approved command can run outside the sandbox. Ordinary inspection commands have no sandbox bypass.
  - Reads of env files, keys, and credential files are denied. Example env files stay readable.
- `bin/codex` is a launcher that runs in front of the real codex. Codex's own wildcard rules stop it from starting when any folder in the workspace is unreadable, so on Linux the launcher finds the secret files under the launch and home directories and denies each by exact path. macOS keeps the wildcards, which need no search there.
  - A secret file created after launch is not in the list until Codex restarts. The Bash guard still checks shell commands that name one.
  - `node_modules` and certificate files without a private key are not denied.
  - Codex accepts about 1000 denied files, and cannot deny one whose path has `*`, `?` or `[` next to an unreadable folder. The launcher prints a line when it leaves a file out.
  - Codex started without the launcher, such as by an editor extension, has only the fixed paths in `config.toml` and the Bash guard.
- Native rules check direct prefixes and simple command chains. The Bash guard stops recognized restricted commands when it cannot establish a matching prompt. This includes `find <path> -delete`, `git checkout <ref> -- <path>`, Git global options before destructive subcommands, quoted wrappers and complex scripts. Claude can ask for those forms. Codex hooks cannot.
- `rules/setup.rules`:
  - `forbidden`: staging, stashing, committing, pushing, merging, pulling, reverting, cherry-picking, direct index updates, privilege changes and AUR helpers.
  - `prompt`: dependency installs and publishes (`npm`, `pnpm`, `yarn`, `bun`, `vp`, `pip`, `uv`, `poetry`, `cargo`, `go`), `rm -r`, `git reset`, `clean`, `restore`, `rebase`, `git checkout --` and `.`, `git branch -D`, and `git tag -d`.
