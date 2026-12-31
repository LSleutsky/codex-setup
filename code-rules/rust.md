---
paths:
  - "**/*.rs"
---

# Rust

- Trace boundary parsing and fallible calls. Identify a valid input that reaches a panic, loses an error or leaves partial state.
- Try removing clones, allocations and intermediate collections. Account for ownership, lifetimes, evaluation order and error propagation.
- Test a concrete type against every use of a new trait or generic, including public consumers and test doubles. Check which dependency features those uses require.
- For unsafe code, identify the safety invariant and verify each caller upholds it. Compare any safe alternative under the same constraints.
- Trace shared state through lock acquisition, failure and shutdown. Show a feasible ordering before reporting a race or deadlock.
