# Tailwind CSS

The repo's existing classes, tokens, and helpers win; these apply where it has none. Write the class names of the `tailwindcss` major in `package.json`.

- v4 names: `shrink-*`, `grow-*`, `text-ellipsis`, `box-decoration-*`, and color opacity as a modifier (`bg-black/50`), not the `*-opacity-*` utilities. The `shadow`, `drop-shadow`, `blur`, `backdrop-blur`, and `rounded` scales moved down a step: v3 `*-sm` is v4 `*-xs`, and the bare v3 name is v4 `*-sm`. `outline-hidden` hides the outline; `outline-none` sets `outline-style: none`. `ring` is 1px; the v3 width is `ring-3`. Gradients are `bg-linear-to-*`. Important goes last (`flex!`). A CSS variable in an arbitrary value uses parentheses: `bg-(--brand)`.
- Theme tokens before arbitrary values; `[...]` only when no token fits.
- No new `@apply`, `@utility`, theme token, or custom variant unless the task asks for one.
- Conditional classes go through the repo's class-merging helper (`cn`, `clsx`, `tailwind-merge`) when it has one.
- Leave the order of an existing class list alone; the repo's formatter owns it.
