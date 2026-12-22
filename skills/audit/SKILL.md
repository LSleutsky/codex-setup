---
name: audit
description: Cold architecture audit of a module or the whole repo. Findings only, no changes. Manual only.
---

Arguments: <the text after `$audit` in the message that invoked this skill>

The scope is the argument when one was given, else the repo root `.`.

Spawn the `architect` agent with `fork_turns` set to `"none"` and exactly this instruction and nothing else from this session: "Audit the architecture under `<scope>` in the current directory."

Show its numbered list unedited. Add nothing: no commentary, no defense, no plan. End with one line: "Each item is a ticket or a $note. Reply with a number to turn it into a plan, or none."

If the user replies with a number, treat that item as a task: give a phased plan for it as `$ac` would, and stop for approval. Never start fixing.
