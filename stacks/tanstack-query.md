# TanStack Query

- Query keys come from the repo's key factory for that domain if it has one, else inline arrays; add a factory only at the third use. Invalidation targets the narrowest key that is actually stale, never the whole cache.
- A key and its `queryFn` are defined together with `queryOptions` once a second place needs them, and every `useQuery`, prefetch, and `setQueryData` takes them from there.
- Imperative reads use `queryClient.query()` or `infiniteQuery()`; `fetchQuery`, `prefetchQuery`, and `ensureQueryData` are deprecated and only for an installed version without them (check its `.d.ts`).
- Mutations use `useMutation` with explicit `invalidateQueries` or `setQueryData` in `onSuccess`. Return or await the `invalidateQueries` promise so the mutation stays pending until the data is fresh. Optimistic updates only when the task asks for them.
- React Native has no window focus or online events: refetch on focus and reconnect works only where the app wires `focusManager` to `AppState` and `onlineManager` to its network library.
