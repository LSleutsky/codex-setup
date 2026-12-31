# Tokio

- Trace blocking work and lock lifetimes across await points. Show which tasks can stall each other.
- Check task ownership, concurrency bounds, error propagation and shutdown. For timeouts and select branches, identify what gets cancelled and what continues.
- Verify retries cannot duplicate a completed side effect. Compare new task coordination with existing runtime facilities.
