---
name: pr
description: Write a short, human PR description for the current branch. A subagent reads the diff, so it never enters this session. Manual only.
---

Run this first, as one shell command from the repo, and take its output as true:

```bash
printf '%s:\n' 'Base'; ~/.codex/hooks/base-ref.sh
printf '%s:\n' 'Branch'; git branch --show-current
```

Spawn the `pr-writer` agent with `fork_turns` set to `"none"` and exactly this instruction and nothing else from this session: "Write the PR description for branch `<branch>` against base `<base>` in the current directory."

Reply with its description exactly as returned and nothing else: no preface, no fence, no commentary, no follow-up. The reply is copied as is.
