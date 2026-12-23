# TanStack Router and Start

- Route loaders own data. `loader` calls `queryClient.query({ ...options, staleTime: 'static' })`, or the deprecated `queryClient.ensureQueryData` when the installed TanStack Query has no `queryClient.query` (check its `.d.ts`); the component reads with `useSuspenseQuery` on the same key. A component that fetches on mount is a bug.
- Search params go through `validateSearch` with the repo's validator. Never `URLSearchParams` by hand, never untyped `search`.
- Params and search come from `Route.useParams()` and `Route.useSearch()`, never prop-drilled from a parent.
- Add `pendingComponent` or `errorComponent` only when the task needs them.
- Loaders run on both server and client, so they never read secrets or call server-only code directly. That code lives in `createServerFn` handlers, server routes, `createServerOnlyFn`, or `.server` files.
- Every `createServerFn` handler validates its input, and every private one checks authorization itself: `beforeLoad` guards navigation, not data.
- Navigation uses `<Link to>` and `useNavigate` with typed routes. Never string hrefs.
- `routeTree.gen.ts` is generated. Never edited, never hand-fixed to satisfy a type error.
