---
paths:
  - "**/*.{test,spec}.{ts,tsx,js,jsx,mts,cts}"
  - "**/__tests__/**"
---

# Tests

- Identify the assertion that would fail if the changed behavior were reverted. Show how a mock, copied calculation or unrelated failure could hide a regression.
- Check boundary mocks for mock drift against real types, fixtures or contracts. When a refactor deepens or consolidates shallow modules, check for stale internal unit tests left layered beside interface-level tests.
- Compare weakened assertions and updated snapshots with the approved behavior. Check whether deleted coverage survives elsewhere.
- Trace asynchronous assertions, fake timers and cleanup. Verify the test reaches the claimed state before it passes.
- For UI tests, check whether the user can actually perform the simulated interaction. Preserve coverage of distinct failure paths when proposing fewer tests.
