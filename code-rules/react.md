---
paths:
  - "**/*.{tsx,jsx}"
---

# React

- Trace each state value to its owner. Try deriving it during render or using existing query state. Preserve drafts, resets and intentional snapshots.
- For an effect, identify the external resource, dependencies and cleanup. Check stale responses, repeated subscriptions and mutations triggered by rendering.
- Reproduce lost state from component identity or keys, stale updates and unexpected output such as a rendered zero.
- Check pending, error and retry paths against reachable interactions. Verify that removing a guard still prevents duplicate submissions.
- Check server state for cross-request leakage and HTML sinks for untrusted input. Require evidence before claiming a render optimization helps.
