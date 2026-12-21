# Axum

- Handlers extract, call domain code, and map the result to a response. No business logic or queries in a handler.
- Extractors are the validation boundary: `Path`, `Query`, and `Json` deserialize into typed structs, then convert into domain types with `TryFrom`. A validation crate only if the repo has one.
- The body extractor (`Json`, `Form`, `Bytes`, `String`, `Request`) is the last handler argument.
- Shared state goes through `State<AppState>` (cheap `Clone`, `Arc` inside). No globals, no `Extension` for app state.
- One app error type implements `IntoResponse`; handlers return `Result<_, AppError>`. It maps errors to status codes, logs the source server-side, and never puts internal messages, paths, or SQL in the body.
- Every route's authorization is visible: an auth extractor in the handler signature or a layer on its router. A route with neither is a question.
- Cross-cutting behavior (tracing, timeouts, body limits, CORS) is a `tower`/`tower-http` layer the repo already applies, not code in handlers.
- Path syntax follows the axum version the lockfile resolves: `/{id}` and `/{*rest}` in 0.8, `/:id` and `/*rest` in 0.7.
