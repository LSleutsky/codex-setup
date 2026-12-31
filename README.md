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

The current installation still permits writes. The skill's review-only instruction is not a sandbox.

## Install on any machine

Requires Codex, `jq`, `git`, and bash.

```bash
git clone <this repo> ~/.local/share/codex-setup
bash ~/.local/share/codex-setup/install.sh
```

Then start `codex`, run `/hooks`, and trust the hooks. Codex runs a hook only after you trust its exact definition, so do this again whenever an install changes `hooks.json`. Rerun the installer after every pull or edit. `bash verify.sh` installs into a throwaway HOME and checks every piece; it touches nothing else.

## Omarchy

Omarchy links `~/.codex/AGENTS.md` and `~/.claude/CLAUDE.md` to one shared file, `~/.agents/AGENTS.md`. `install.sh` replaces that link with a regular `AGENTS.md` and leaves the shared file alone. Hooks that other tools added, such as herdr's, are kept.

On Omarchy, run this on the first install:

```bash
bash ~/.local/share/codex-setup/install.sh
herdr integration install codex
```

Then start `codex`, run `/hooks`, and trust the hooks. Do this after the herdr command, since it changes `hooks.json`.

Check it:

```bash
ls -l ~/.codex/AGENTS.md  # a regular file, not a link
ls -l ~/.codex/skills ~/.agents/skills | grep omarchy  # links into /usr/share/omarchy
herdr integration status | grep codex  # current
```

- **Omarchy skills:** the installer leaves their links alone. If any are missing, run `omarchy-agent-skills-link`.
- **After choosing Codex as the default agent, or installing it, through Omarchy:** Omarchy links `AGENTS.md` to the shared file again. It keeps this setup's version as `~/.codex/AGENTS.md.bak`, or moves it into `~/.agents/AGENTS.md` if that file had no rules yet. Run the two commands again, then open `~/.agents/AGENTS.md` in an editor and delete any of these rules that ended up there. Do not use `omarchy agent instructions --edit` for this: it links the file again.
- **Editing Omarchy config:** `~/.config` is outside the workspace, so Codex asks before writing there. To stop that, add its full path under `[permissions.setup.workspace_roots]`, as in "Permissions".
- **`omarchy-contribute`:** the guards and command rules block `git commit` and `git push`, so run those yourself.

## What the installer does

Writes to `~/.codex` and `~/.agents/skills`.

- Replaces `AGENTS.md`, `code-rules/`, `stacks/`, `bin/codex`, `rules/setup.rules`, its own entries in `hooks.json`, and every hook script, skill, and agent that exists in this repo. A hook, skill, or agent deleted here is deleted there on the next run; hook scripts other tools placed in `~/.codex/hooks/` are kept.
- In `config.toml`, replaces `approval_policy`, `default_permissions`, `[history]`, `[permissions.setup]`, `[permissions.setup.filesystem]`, and `[permissions.setup.filesystem.":workspace_roots"]`. It removes `sandbox_mode` and `[sandbox_workspace_write]`, since Codex does not combine them with `default_permissions`. Codex checks the merged file before anything is written; a file it rejects stops the run with nothing changed.
- Links `~/.local/bin/codex` to the launcher when nothing is there. If your terminal would still start codex without the launcher, it prints the `PATH` line to add and exits 1.
- Never touches hooks other tools added, `context/`, `worklogs/`, `docs/`, other skills and agents, `rules/default.rules` (where Codex saves "always allow" approvals), auth, sessions, or any other `config.toml` key.
- Backs up what it replaces to `~/.codex-setup-backups/`, keeping the last 5.

## What loads when

- `AGENTS.md`: every session. The working agreement.
- `code-rules/*.md`: on the first patch this session, and the first after a compaction, to a file their `paths` globs match. `hooks/write-guard.sh` refuses that patch once with the rule text, and Codex rewrites the patch under the rule. Codex has no path-scoped instructions, so the hook does what Claude's `paths` frontmatter does.
- `stacks/*.md`: at session start, chosen from `package.json` and `Cargo.toml` dependencies across every tracked workspace in a monorepo (including web `accessibility` and `web-platform` rules only when web UI dependencies are present, never on pure React Native).
- `~/.codex/context/<repo>.md`: at session start, written by `$map` and `$note`.
- Skills: only when you type `$<name>`. Every skill is `allow_implicit_invocation: false`.
- Agents: when a skill or you name one. `explorer`, `runner`, `researcher`, `reviewer`, `architect`, `docwriter`, `pr-writer`.

## Hooks

- **Session start:** inject the repo's context file and its framework rules. After a compaction, also inject the real git state and the instruction to ask about missing details, never reconstruct them.
- **Each prompt:** snapshot the repo's uncommitted state and baseline diff, and record whether the prompt asks for a migration.
- **Before a patch** (`write-guard.sh`):
  - Blocks env and credential files, lockfiles, `.git/`, and the installed setup.
  - Blocks a migration unless this turn's prompt asks for one.
  - Blocks any patch from a read-only agent.
  - Delivers the rule files as described above.
- **Before a shell command** (`bash-guard.sh`):
  - Blocks any use of env and credential files.
  - Blocks staging, stashing, committing, merging (`git` and wrapped `gh pr merge`), pulling, and pushing, in any form.
  - Blocks privilege escalation (`sudo`, `pkexec`, `su`, `doas`, `run0`, `passwd`, `chsh`) and AUR helpers (`paru`, `yay`).
  - Blocks shell writes to lockfiles, migrations, `.git/`, and Codex config (without blocking read-only redirects elsewhere).
  - Blocks `find -delete` and `git checkout <ref> -- <path>`.
  - Blocks shell writes by the read-only agents.
- **After a patch:** record the files it touched.
- **Turn end** (`stop-check.sh`): holds the turn to 150 added non-test lines on net-positive turns, 8 files, and fewer than 3 new files. Scans only lines added in this turn (before formatting) for AI punctuation in code or non-ASCII in prose, empty catches, debug output, suppressions, `any`, `as unknown as`, focused or skipped tests, narrating comments, commented-out code, new `TODO`, `FIXME`, or `XXX`, `todo!` or `unimplemented!`, Tailwind classes removed in v4, and removed assertions. Then formats, lints, and typechecks everything the turn changed (scoped per changed package/crate, expanding `tsconfig.json` project references). A failure blocks the stop and comes back as the next prompt, at most twice a turn; after that you get a warning that the last fix was not re-checked.
- **Session end:** delete the per-session temp files.

## Permissions

- `approval_policy = "on-request"` with the `setup` permissions profile.
  - Writes go to the workspace and to `context/`, `worklogs/`, and `docs/`. Codex asks before anything else.
  - Reads of env files, keys, and credential files are denied. Example env files stay readable.
- `bin/codex` is a launcher that runs in front of the real codex. Codex's own wildcard rules stop it from starting when any folder in the workspace is unreadable, so on Linux the launcher finds the secret files under the launch and home directories and denies each by exact path. macOS keeps the wildcards, which need no search there.
  - A secret file created after launch is not in the list until codex restarts. The hooks still refuse commands that name one.
  - `node_modules` and certificate files without a private key are not denied.
  - Codex accepts about 1000 denied files, and cannot deny one whose path has `*`, `?` or `[` next to an unreadable folder. The launcher prints a line when it leaves a file out.
  - In a folder you cannot write to, such as `/`, the session is read-only on both Linux and macOS.
  - Codex started without the launcher, such as by an editor extension, has only the fixed paths in `config.toml` and the hooks.
- To let Codex write another folder on this machine (a sibling repo, a handoff folder), add `"<path>" = true` under `[permissions.setup.workspace_roots]` in `~/.codex/config.toml`. The installer keeps it.
- `rules/setup.rules`:
  - `forbidden`: `git add`, `stage`, `rm`, `mv`, `stash`, `commit`, `push`, and `gh pr merge`.
  - `prompt`: dependency installs and publishes (`npm`, `pnpm`, `yarn`, `bun`, `vp`, `pip`, `uv`, `poetry`, `cargo`, `go`), `rm -r`, `git reset`, `clean`, `restore`, `rebase`, `git checkout --` and `.`, `git branch -D`, and `git tag -d`.

## Different from the Claude setup, because Codex differs

- A PreToolUse hook can only deny. Codex 0.179 rejects `permissionDecision` `ask` and `allow`. So:
  - A migration is allowed when the prompt asks for one, not through a prompt.
  - An edit to the installed setup is refused. Change it here and reinstall.
  - Writes outside the workspace are asked by Codex's own sandbox.
- Codex has no allow list that keeps the sandbox: a `prefix_rule` with `allow` runs the command outside the sandbox. Claude's allow list (lint, test, `git status`, and the like) is not ported. Those commands run sandboxed without asking.
- Agents cannot have a tool list. Read-only agents are enforced by the two guards through the hook input's `agent_type`.
- Agents set `model_reasoning_effort` and use Codex's default model. Claude model names do not exist in Codex.
- Skills cannot run commands before the model sees them, so each one starts with the command to run. The text after `$<name>` is its input.
- Codex ignores `PreCompact` output, and its remote compaction ignores `compact_prompt`, so nothing here steers the summary itself.
- Codex documents no LSP support, so `explorer` searches with text only.
- The status line, plugins, `skillOverrides`, `cleanupPeriodDays`, and attribution are not ported.
- Prompt history is off (`[history] persistence = "none"`), matching `CLAUDE_CODE_SKIP_PROMPT_HISTORY`.

## Do this when

| When | Do |
|---|---|
| First session in a repo | `$map`, or `$map <facts Codex cannot see>` |
| Learned something durable | `$note <fact>` |
| Starting a ticket | `$ac ABC-123 ticket: <paste criteria>` |
| After Claude stops | `$review` with criteria, approved plan and scope |
| A bug, no ticket | `$debug <symptom, trace, file>` |
| Day ends mid-plan, or a phase is committed and context is past 50% | `$continue <path>`; next session `$ac <paste the document>` |
| Mid-phase, over about 75%, and `$continue` is not practical | `/compact`; it ignores any text after it |
| Codex went the wrong way once | Esc twice on an empty composer, edit the earlier message, and continue from there; undo file changes with git |
| Ticket needs a change in another repo | `$handoff`, then `$ac <paste>` in that repo |
| Greenfield | `$design <what you want>` |
| A module absorbed several tickets | `$audit [path]` |
| Design doc is due | `$design-doc` |
| End of session | `$log` or `$log <focus>` |
| A new JavaScript or TypeScript convention | Add it under `## Conventions` in `code-rules/javascript.md`, reinstall |
