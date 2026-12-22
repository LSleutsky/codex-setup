---
paths:
  - "**/*.{js,jsx,mjs,cjs,ts,tsx,mts,cts}"
---

# JavaScript and TypeScript

The repo's existing idioms, formatter, and linter win. Where they are silent, these apply, and only to the lines you write or change.

## Imports

- At the top of the file, one module per statement, alphabetized by path within its group, groups separated by one blank line, in this order:
  1. Runtime and built-ins: `node:*`, `react`, `react-dom`, `react-native`.
  2. Third-party packages.
  3. Internal, one group per role: providers and contexts, components, hooks, lib (api clients, services, utils), types (`import type`), styles and assets.
  4. Side-effect imports (`import './polyfills'`).
- Vanilla (no React): built-ins, third-party, internal by distance (aliases, `../`, `./`), types, side effects.
- Import from the file, never from a barrel `index`.

## Layout

- Semicolons and braces always, including single-statement bodies.
- Single-line `const` and `let` declarations sit together with no blank line between them.
- One blank line before and after a multi-line declaration and any statement that opens or closes a block, unless it is first or last in its enclosing block. One blank line before every `return` unless it is the only statement in its block.
- Early return over nested conditions. No `else` after a `return`.

## Naming

- Generic names (`data`, `item`, `res`, a single letter) only where nothing more specific is true, such as a short callback over one obvious collection.
- Booleans read as questions: `is`, `has`, `can`, `should`. Functions start with a verb. Handlers are `handleX` inside a component and `onX` as a prop.
- `find` returns a value that may be absent; `get` returns one that must exist.
- One name per concept across the repo.

## Language

- Modern built-ins before hand-written or library versions, where the repo's targets support them: `Object.groupBy`, `toSorted`, `at`, `Set` methods, `structuredClone`, `Promise.withResolvers`, `AbortSignal.timeout`.
- No floating promise: await it, return it, or `void` it with a one-line reason. Independent async work runs through `Promise.all`.
- Throw `Error` or a subclass. Wrapping an error keeps the original as `cause`. A caught error is `unknown`: narrow before use.
- An exported function you create with more than three parameters takes one object parameter. A boolean parameter that switches what the function does becomes a literal union; one that is the value itself (`setMuted(isMuted)`) stays. Signatures that already exist or that a library dictates stay.
- Never mutate a parameter; return a new value.
- ESM modules. Nothing runs at import time beyond definitions.
- No dependency for one function.

## Conventions

House conventions added over time, one bullet each. Edit this list in the setup repo and rerun the installer.

- No nested ternaries. A ternary picks between two plain values on one condition; anything more is an `if` with early returns, or a `switch` when the branches test one value against fixed cases.
