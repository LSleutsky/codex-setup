---
paths:
  - "**/*.{tsx,jsx}"
---

# React

The repo's existing way wins; these apply where it has none. They assume React 19.2 or newer: check `package.json`, and on an older version use its API and say so.

- `export default function Component() {}`. One exported component per file; a subcomponent or helper only it uses sits above it. Split only when a part is reused or the file mixes unrelated jobs, never for size.
- Compute above the `return`; no business logic in JSX.
- Effects only sync with something outside React and return their cleanup. Derive during render, reset state with `key`, and run user-triggered side effects in the handler. App-once setup lives at module level.
- Logic an effect calls without retriggering it goes in `useEffectEvent`. External stores connect through `useSyncExternalStore`.
- Data comes from the repo's query library or route loader, never fetched in an effect. Server state stays in the query cache, never copied into `useState` or a client store unless transformed or isolated.
- Handle only async states the task can reach: Suspense or `isPending` for loading, an error boundary around a logical grouping for errors. An existing boundary or `react-error-boundary` comes before writing one.
- `use(promise)` reads a promise created before render, never during it.
- `ref` is a prop, no new `forwardRef`. `<Context value>`, not `<Context.Provider>`. Ref callbacks return their cleanup.
- Web forms: `<form action={fn}>` with `useActionState`; `useFormStatus` in a child; `useOptimistic` set inside the action. Expected errors return as state; unexpected ones throw. React resets uncontrolled fields whenever the action does not throw, validation errors included: return the submitted values, never secrets, and pass them as `defaultValue`.
- Mutations outside a form use the repo's mutation library, else an async `startTransition` with its `isPending`, or `useActionState` with the dispatch called inside `startTransition` when the result is state. State set after an `await` needs its own `startTransition`. Overlapping transitions can finish out of order; `useActionState` runs them in sequence.
- UI that hides but must keep its state uses `<Activity mode="hidden">`; its effects clean up while hidden. `<ViewTransition>` needs React 19.3 and is DOM only.
- An error from `eslint-plugin-react-hooks` (`set-state-in-effect`, `refs`, `purity`, `static-components`) is fixed by restructuring the code, never by disabling the rule.
- State lives at the lowest level that needs it. A prop copied into state only to ignore later updates is named `initialX` or `defaultX`.
- State computed from its previous value uses the updater form, `setItems((current) => ...)`. An expensive initial value is passed as a function, `useState(() => build())`.
- Code that renders on the server never keeps request or user data in a module-level variable: concurrent requests share it.
- Never define a component inside another component: it remounts and loses state on every render.
- `&&` in JSX takes a boolean on its left, never a number: `count > 0 &&`, because `0` renders.
- Never `dangerouslySetInnerHTML` or `innerHTML` with input the repo's sanitizer did not clean. An `href` or `src` built from input is checked to be `http`, `https`, or relative.

## Performance

- `memo`, `useMemo`, `useCallback` only when a measurement shows the cost or a dependency must stay stable. With React Compiler, add them only where a value must stay stable, such as an effect dependency; leave existing ones alone. Virtualize a web list only when measured.
- A heavy route or component you add loads with `lazy()`; existing imports stay as they are.
- A child fed by `useDeferredValue` must be memoized or the deferral does nothing.
- Reserve layout space with CSS, never placeholder characters. Media carries explicit dimensions.

## Structure

Where the repo has no pattern:

- Group by feature: `features/<name>/` holds its components, hooks, api calls, and types, starting with only the files the task needs. A primitive moves to `components/ui/` once a second feature uses it.
- Logic only one screen uses stays in that screen's file. No barrel `index` files, no `utils/` or `helpers/` folder; a helper lives next to its caller until a third caller exists.
- Tests sit next to the file they test.
