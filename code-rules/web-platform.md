---
paths:
  - "**/*.{html,css,scss,tsx,jsx,vue,svelte,astro}"
---

# Web platform

Native HTML and CSS before JavaScript that imitates them. Where the repo's browser targets lack a feature, use the repo's existing way.

- Light dismiss uses `popover`, not a click-outside handler. `<dialog>` handles the back gesture and scroll containment; no `popstate` hacks or `overflow: hidden` on `<html>`.
- Entry and exit animations use `@starting-style` and `transition-behavior: allow-discrete`, not timed classes.
- Swipe UIs use scroll snap and scroll-driven animations, not pointer math; scroll-position UI uses scroll-state container queries, not `scroll` listeners.
- Dark mode: the `color-scheme` meta tag and property, and `light-dark()` for tokens.
- Long tasks yield with `scheduler.yield()`; background work uses `scheduler.postTask()`; a feature check falls back to `setTimeout`.
- Long offscreen sections get `content-visibility: auto` with `contain-intrinsic-size`; inactive SPA views that stay mounted get `content-visibility: hidden` and `inert`.
- `<video>` has `width` and `height`. Full-height layouts use `dvh` or `svh`, never `vh`. Fallback fonts set `font-size-adjust`.
- A/B test scripts use `blocking="render"`, not `opacity: 0` snippets.
- HTML from input goes through `setHTML()`, with DOMPurify loaded lazily as the fallback; never a hand-rolled sanitizer. A Trusted Types policy never passes input through unchanged.
- A CSP you write uses nonces or hashes with `'strict-dynamic'`, never a host allow-list.
