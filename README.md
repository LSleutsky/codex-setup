# Codex setup

Independent, read-only review of a completed phase or final branch on macOS and Linux. Codex checks the diff against the original criteria and approved plan. You decide which findings to send back to [Claude Code](https://github.com/LSleutsky/claude-setup).

## Review a change

Start a fresh Codex session in the same checkout. Supply readable paths or paste the documents, including approved amendments. Leave out earlier verdicts.

```text
$review
Acceptance criteria: docs/ticket.md
Full approved plan: docs/plan.md
Completed phase: 2
```

| Scope | What to supply | What Codex reviews |
| --- | --- | --- |
| Uncommitted phase | Phase number | Net staged and unstaged changes against HEAD, plus non-ignored untracked files |
| Committed phase | Phase number and commits immediately before and at the end of the phase | Net diff between those revisions |
| Final branch | Replace the phase line with `Final review against origin/main` using your target | Merge base through the working tree, including non-ignored untracked files |

The manual [review skill](skills/review/SKILL.md) traces affected callers and tests. It reports verified defects and simplifications with a demonstrable benefit. It never applies fixes or starts another review.

- `Review incomplete.` Supply missing evidence.
- `Nothing to review.` Check the range.
- `No findings.` The review completed without verified findings.

## Install

Install Codex CLI, Git, Bash and `jq`. Linux needs Bash 4 or newer for the launcher.

```bash
git clone https://github.com/LSleutsky/codex-setup.git ~/.local/share/codex-setup
cd ~/.local/share/codex-setup
bash install.sh
```

If the installer reports `ACTION NEEDED`, add `export PATH="$HOME/.codex/bin:$PATH"` at the end of your shell startup file. Open a new terminal and rerun the installer.

Check that `CODEX_SETUP_PROBE=1 codex --version` prints `codex-setup-launcher`. Start a new Codex session. Run `/hooks` and trust the [Bash guard](hooks/bash-guard.sh). Repeat when its definition changes. Existing sessions keep their permissions.

## Permissions and limits

The [setup profile](config.toml) defaults to read-only access and disables history persistence. [Command rules](setup.rules) forbid operations including commits and pushes. **Check the entire command before approving a prompt.** An approved command can run outside the sandbox.

The [launcher](bin/codex) adds credential restrictions. macOS uses workspace wildcards. Linux scans the launch, home and explicitly supplied workspace directories at startup. It skips `node_modules` and public certificate bundles, caps denials at 1,000 files and warns about paths it cannot cover. Restart after creating secrets. Editors that bypass the launcher lack its extra denials.

## Verify and update

Run `bash verify.sh` from this checkout to test installation, prompt loading, rules, hooks and sandbox behavior in a temporary home directory.

After pulls or edits, rerun [install.sh](install.sh). It manages the global [review instructions](AGENTS.md), launcher, rules, references and hooks under `~/.codex`, plus `~/.agents/skills/review`. It replaces approval, history and setup permissions, removes legacy workspace-write settings and keeps five backups in `~/.codex-setup-backups/`.

On Omarchy, rerun the installer if `~/.codex/AGENTS.md` becomes a symlink again. The shared target stays intact.
