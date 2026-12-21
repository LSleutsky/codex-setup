---
paths:
  - "**/*.{html,css,scss,tsx,jsx,vue,svelte,astro}"
---

# Web platform

Native HTML and CSS before JavaScript that imitates them. A feature below that the repo's browser targets do not support falls back to the repo's existing way. Each line applies only to code you write that does the thing it names.

- Light dismiss uses the `popover` attribute, not a fixed overlay with a click-outside handler. `<dialog>` also handles the Android back gesture and contains overscroll; never `popstate` hacks or `overflow: hidden` on `<html>` for scroll lock.
- Entry and exit animations for dialogs and popovers use `@starting-style` and `transition-behavior: allow-discrete`, not classes timed with `requestAnimationFrame`, `transitionend`, or `setTimeout`.
- Swipe UIs use scroll snap and scroll-driven animations, not `pointermove` or `touchmove` math, with `overscroll-behavior-x: none` where a horizontal swipe could trigger browser back.
- Dark mode: `<meta name="color-scheme" content="light dark">` in `<head>`, the `color-scheme` property, and `light-dark()` for tokens.
- Long tasks yield with `scheduler.yield()` and background work goes through `scheduler.postTask()`, never a hand-rolled `setTimeout` queue. Where a browser target lacks them, a feature check falls back to a plain `setTimeout`.
- Long offscreen sections get `content-visibility: auto` with `contain-intrinsic-size`. Inactive SPA views stay mounted with `content-visibility: hidden` and `inert`. Offscreen canvas loops pause on `contentvisibilityautostatechange`. Scroll-position UI uses scroll-state container queries, not `scroll` listeners.
- `<video>` has `width` and `height`. Media sizes with `aspect-ratio` and `object-fit` on the element itself, not a wrapper. Full-height layouts use `dvh` or `svh`, never `vh`. Fallback fonts set `font-size-adjust`.
- A/B test scripts use `blocking="render"`, not `opacity: 0` anti-flicker snippets with timeouts. Cross-document view transitions hold first render with `<link rel="expect" blocking="render">`.
- HTML from input goes through `setHTML()`, with DOMPurify loaded lazily as the fallback; never a hand-rolled `DOMParser` sanitizer. A Trusted Types policy never passes input through unchanged.
- A CSP you write uses nonces or hashes with `'strict-dynamic'` and `'report-sample'`, never a host allow-list.
