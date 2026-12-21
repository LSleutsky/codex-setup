# Tokio

- Never block a runtime thread: no `std::thread::sleep`, `std::fs`, blocking clients, or long CPU work between `.await` points. Use the async equivalent (`tokio::time::sleep`, `tokio::fs`) or `tokio::task::spawn_blocking`.
- A `std::sync::Mutex` guard never lives across an `.await`; scope it to a block that ends before. `tokio::sync::Mutex` only when the guard must span an `.await`.
- Every spawned task is owned: keep its `JoinHandle` or add it to a `JoinSet`, and handle its result. No fire-and-forget `tokio::spawn` whose panic or error vanishes.
- Concurrency is bounded: `join!`/`try_join!` for a fixed set, a `JoinSet` or `buffer_unordered(n)` for a dynamic one. Channels are bounded (`mpsc::channel(n)`); `unbounded_channel` needs a stated reason.
- Every `select!` branch is cancellation safe (check the method's "Cancel safety" docs). A future reused across loop iterations is pinned once outside the loop, not recreated.
- Every call to another service has a timeout: the client's own, else `tokio::time::timeout`.
- Shutdown uses the repo's existing signal (`CancellationToken`, a `watch` channel); never add a second.
- Only the binary picks the runtime (`#[tokio::main]`). Libraries never build a runtime or call `block_on`.
- Async tests use `#[tokio::test]`; time-dependent ones use `start_paused = true` and `tokio::time::advance`, never real sleeps.
