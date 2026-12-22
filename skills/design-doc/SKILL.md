---
name: design-doc
description: Create or update this repo's technical design document from the code. The doc lives under ~/.codex/docs, never in the repo, and is never read into sessions. Manual only.
---

## Context

Run this first, as one shell command from the repo, and take its output as true:

```bash
printf '%s:\n' 'Doc path'; echo "$HOME/.codex/docs/$(~/.codex/hooks/repo-key.sh)/design.md"
printf '%s:\n' 'Exists'; test -f "$HOME/.codex/docs/$(~/.codex/hooks/repo-key.sh)/design.md" && echo yes || echo no
printf '%s:\n' 'Repo'; ~/.codex/hooks/repo-key.sh
printf '%s:\n' 'Version'; if [ -f package.json ]; then jq -r .version package.json; elif [ -f Cargo.toml ]; then grep -m1 '^version' Cargo.toml | cut -d'"' -f2; elif [ -f pyproject.toml ]; then grep -m1 '^version' pyproject.toml | cut -d'"' -f2; elif git describe --tags --abbrev=0 >/dev/null 2>&1; then git describe --tags --abbrev=0; elif [ -f CHANGELOG.md ]; then grep -m1 -oE '[0-9]+\.[0-9]+\.[0-9]+' CHANGELOG.md; else echo unknown; fi
printf '%s:\n' 'Feature (branch)'; git branch --show-current
printf '%s:\n' 'Ticket ids in branch and commits'; { git branch --show-current; git log --format=%s "$(~/.codex/hooks/base-ref.sh)"..HEAD; } | grep -oE '[A-Z]{2,}-[0-9]+' | sort -u | tr '\n' ' '
printf '%s:\n' 'Commits'; git log --oneline "$(~/.codex/hooks/base-ref.sh)"..HEAD | tr '\n' ';'
```

- Extra facts from the user: <the text after `$design-doc` in the message that invoked this skill>

## Task

Spawn the `docwriter` agent with `fork_turns` set to `"none"` and exactly this instruction, filled from the context above and nothing else from this session:

```text
Maintain the technical design document at <doc path>.
Repo: <repo>. Exists: <yes/no>. Version: <version>.
Feature: <branch name without the type prefix>.
Scope: the whole repo, plus any paths in the user's facts.
Requirements: the ticket ids listed, plus any in the user's facts.
User facts: <arguments, or none>.
```

## Reply

Show the agent's two-line reply unedited. Do not summarize the document, do not read it into this session, do not offer to. Stop.
