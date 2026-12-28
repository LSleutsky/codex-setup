---
paths:
  - "**/*.{ts,tsx,mts,cts}"
---

# TypeScript

The repo's existing way of doing each of these wins; these apply where it has none.

- Never bypass an error with `any`, a type assertion, or `!`; fix the data flow. `!` only where the value is provably present on that line. An unavoidable suppression is `@ts-expect-error` with the reason on the same line.
- Never mask a missing required value or broken invariant with silent fallback defaults (`?? ''`, `|| []`, or optional chaining on non-optional data); fail explicitly at the boundary.
- Data from outside the process (responses, params, storage, `JSON.parse`) is `unknown` until the repo's validator parses it, and its type is inferred from that schema, never declared twice. With no validator, a type guard at the boundary; a schema library enters only through the plan.
- Narrow with type guards and discriminated unions. A `switch` over a union is exhaustive: `default` assigns the value to `never`.
- Model states so invalid ones cannot be written: a union keyed on `status`, not a bag of optional fields and booleans.
- Derive a type from its source (`typeof`, `ReturnType`, `Pick`, `Omit`, `Awaited`, the library's exported types) instead of retyping its shape. Let inference type locals and callbacks.
- A generic earns its place by linking two positions, such as a parameter and the return. A type parameter used once is `unknown` or the concrete type.
- `satisfies` checks config objects, lookup tables, and route maps without widening them.
- Handle a possibly `undefined` index access where it happens.
- No `enum`; use a union of string literals or an `as const` object. Under `erasableSyntaxOnly`, also no runtime `namespace` or constructor parameter properties. NestJS repos keep their `private readonly` constructor injection.
- Declare `interface` and `type` directly after the imports, before any other logic.
- Never lower `strict`, add `ignoreDeprecations`, or widen `include` to make a build pass. Path mapping uses `paths`, not `baseUrl`.
- Read the `tsconfig.json` in force before writing types. `verbatimModuleSyntax` requires `import type`; `exactOptionalPropertyTypes` rejects an explicit `undefined` on a `?` property; without `noUncheckedIndexedAccess` the compiler does not flag a missing index.
- TypeScript 6 and newer default `types` to `[]`, so Node and test globals are listed there. TypeScript 7 rejects `baseUrl`, `moduleResolution: node10`, `target: es5`, and `outFile`. Before a TypeScript upgrade, check that the lint tooling supports that version.

## JSDoc / Comments

- Single-line comments use `//`, never `/** text */` on one line. Multi-line and doc comments use the block form: `/**` and `*/` on their own lines, each line between starting with ` * `, one short sentence per line. Identifiers go in backticks.
- JSDoc only in a repo whose exported functions already carry it; there, on every exported component, custom hook, and exported function you create, and nothing else.
- The description is one or two short sentences saying what, not how, plus one for anything the signature cannot show: a unit, a valid range, a side effect, what a null or empty result means. Components get the description and nothing else.
- `@param name - Description` for every parameter, in declaration order, with any unit or constraint. `@returns {type} Short Description` on every function that returns a value. `@throws {ErrorClass} When ...` for each error a caller is expected to handle.
- `@deprecated` with its replacement, only in a published package. One `@example` only when the use is unclear from the name, description, and parameters.
- One blank ` *` line between the description and the first tag, and between tags of different kinds; none between `@param` lines.
