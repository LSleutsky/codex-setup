---
name: note
description: Save one durable fact about this repo to its context file. Manual only.
---

Run this first, as one shell command from the repo, and take its output as true:

```bash
printf '%s:\n' 'Context file'; echo "$HOME/.codex/context/$(~/.codex/hooks/repo-key.sh).md"
```

Append this as one line under `## Notes` in the context file, reworded only for brevity, nothing added:

<the text after `$note` in the message that invoked this skill>

If the file does not exist, create it with `# <repo>` and the `## Notes` heading. If the heading is missing, add it at the end. Then reply with the line you wrote and stop.
