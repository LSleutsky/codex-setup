---
paths:
  - "**/*.{tsx,jsx,html,vue,svelte,astro}"
---

# Accessibility (web)

Target WCAG 2.2 AA. Reuse the repo's accessible components first. React Native accessibility is in the React Native stack rules.

- Semantic elements before ARIA. A role is a promise to implement its keyboard behavior.
- Everything interactive works by keyboard with a visible focus state, never hidden behind sticky UI. Opening a view moves focus into it; closing returns it to the trigger; removing a focused element moves focus to a neighbor, never `body`. Toolbars, tab lists, and grids are one tab stop with roving `tabindex`.
- Every input has a label; a placeholder is not one. Hints sit above the input, linked by `aria-describedby`. The user's own data gets `autocomplete`. A control's accessible name contains its visible text.
- Every image has `alt`, empty when decorative. Color never carries meaning alone. Contrast 4.5:1 for text; 3:1 for large text, UI parts, and focus indicators. Targets at least 24 by 24 CSS pixels.
- Modals use `<dialog>` with `showModal()`, labelled by their title, never a hand-built focus trap or `aria-modal` on a `div`. Content behind a non-dialog overlay gets `inert`. Menus do not trap: Tab closes, Escape closes and returns focus.
- Status messages use `role="status"` or `role="alert"` and do not take focus.
- Changing a control never auto-submits or navigates. Every drag has a single-pointer alternative. Hover and focus content is hoverable and closes with Escape.
- Interaction motion sits inside a `prefers-reduced-motion: no-preference` query, never a blanket `0.01ms` reset on `*`. Auto-playing motion over five seconds can be paused; nothing flashes more than three times a second.
- Text resizes to 200 percent and reflows at 320 CSS pixels.
- Errors name the field, the problem, and the fix. Style with `:user-invalid`, not `blur` handlers; set `aria-invalid` exactly when the error shows.
- Login never blocks paste or password managers or requires a puzzle. Never ask twice for data in one flow.
- `<html lang>`, a document title per SPA view, and a skip link or landmarks.
