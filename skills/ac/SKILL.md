---
name: ac
description: Implement acceptance criteria in reviewed phases, or resume from a Continue or Handoff document. Manual only.
---

Input for this session:

<the text after `$ac` in the message that invoked this skill>

Run this first, as one shell command from the repo, and take its output as true:

```bash
printf '%s:\n' 'Branch'; git branch --show-current
```

## Ticket

The ticket id is the first `ABC-123` style token in the input, else the first one in the branch name, else none. With a ticket id, every commit message this session ends with it in parentheses.

## Which kind of input

- Starts with `# Continue:`: a paused session. Follow its `## Start here` section exactly: switch to the branch, confirm HEAD (if it moved, read `git log <sha>..HEAD --oneline` and carry on), read only the files the next action names, then do the next action under the standing rules below. Do not re-plan, do not re-read the repo, do not ask anything the document answers; its defaults are decisions.
- Starts with `# Handoff:`: a change another repo needs from this one. Its `## Contract` is the spec and `## Done when` is the acceptance criteria; plan against them under "Fresh criteria". Its `## Decisions` and `## Out of scope` are settled: do not reopen them, and do not ask anything the handoff answers.
- Anything else: fresh acceptance criteria. Go to "Fresh criteria".

## Standing rules for the rest of this session

- Scope is the input above. Touch nothing outside it unless the criteria cannot work otherwise, and say so when that happens.
- Smallest diff that satisfies the criteria and is verified. Anything shared and new (helper, wrapper, interface, option, hook, store) appears in the plan with the third identical copy that earns it, or not at all; a new file appears with the reason the criteria cannot be met without it.
- Never stage or commit. After each phase, and after any further change to a reviewed phase: read `git diff` and delete every line the criteria do not need, then run `git diff --stat`, list each touched file and call out any not in the approved plan with the reason, run the existing tests for the touched code through one `runner` agent (and any repo-wide lint or typecheck check that the Stop hook does not already cover for changed files), state what ran and the result, then spawn the `reviewer` agent with `fork_turns` set to `"none"` and exactly this instruction and nothing else from this session: "Review the uncommitted changes in the current directory; there is no committed range. Requirements: <the acceptance criteria, verbatim>. This phase: <this phase's entry in the approved plan, verbatim>." Show its numbered list unedited, apply nothing from it, reply with one one-line commit message covering exactly those changes and the line "Reply with the numbers to apply, or none.", then stop and wait. Apply exactly the numbers the user names and nothing else; that counts as a further change to the phase. Skip the reviewer when the plan was one sentence and `git diff --stat` shows fewer than 20 changed lines: say `Review skipped: one-sentence plan, <n> lines.`, reply with the commit message, then stop and wait.
- Do not begin the next phase until told to.
- When the plan lists later pull requests, this one ends at its last phase, with nothing for a later one left in the working tree; name the next item on the list. When the user has switched branches and says to continue, confirm the branch with `git branch --show-current` and plan that item as fresh criteria from step 3, keeping every decision already made this session.
- A criterion added or changed mid-session becomes part of the acceptance criteria, verbatim, including what the reviewer receives. It gets the plan treatment of step 3 as an amendment: only the changes it needs, each mapped to it, plus deleting whatever the changed criteria no longer need. If the amendment fits in one sentence, state it and make it; otherwise stop for approval before writing code.
- Anything that affects architecture, data contracts, or user-visible behavior is a question, not a decision.
- A change another repo must make is never made here. Run `$handoff` for it, and code against the contract only after the user confirms it landed.
- Code outside this repo is read only through `explorer`, and so is broad multi-hop discovery across unfamiliar modules in this repo (do targeted lookups yourself). Commands with long output run through `runner`. Facts about a library, platform, or API that are not in the repo or `node_modules` come from `researcher`, never from memory.

## Fresh criteria

1. Locate by spawning one `explorer` with `fork_turns` set to `"none"` and waiting for it: the files the criteria touch, the nearest existing example of each kind of thing they need (a similar screen, component, hook, endpoint, query, form, test), and the contract of any backend endpoint they call (the injected context names the client and any sibling repos). Skip `explorer` when the criteria already name the files. Then read here only the files the plan will change and the one closest example of each kind, and only the relevant part of a file over 300 lines.
2. List the `TODO` markers the criteria cover, with file and line. Leave every other `TODO` alone.
3. When the whole change fits in one sentence, that sentence is the plan, followed by `Not doing:`; skip the rest of this step. Give a plan. One phase unless the change exceeds about 150 lines; then vertical slices that each leave the build green on their own, or one sentence on why not. When the work is naturally several changes that each merge on their own, plan the first as this pull request and list the others one line each under `Later pull requests:`. Per phase: the files touched, each change with the criterion it satisfies (a change no criterion needs is not in the plan), the justification for anything shared and new, a `New:` line listing every new file, export, type, and dependency or saying `New: none`, an estimate of lines added and removed, and the check that proves each of its criteria (typecheck, a named test, a screen to open). For any phase that introduces a new data flow or stateful/concurrent logic, name the source of truth, the key invariants, the boundary it crosses, and what the user sees when it fails. Then one `Not doing:` line. No code yet. Every existing file, function, type, endpoint, and field the plan names was seen this session and carries its `path:line`. The plan takes the default for every open question except an unconfirmed schema, API shape, or contract: that one has no default, and the phase that needs it is marked `BLOCKED: <what must be confirmed>`.
4. Last, in the same message, `Open questions:` with every open question and the default the plan took for it, or `blocks phase N`, or `Open questions: none`. Nothing comes after it, so the message copies into a document as is. Stop and wait for approval.
