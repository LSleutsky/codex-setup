---
paths:
  - "**/*.rs"
---

# Rust

The repo's existing way of doing each of these wins; these apply where it has none. `rustfmt` and `cargo clippy` run at turn end, configured by the repo's `rustfmt.toml`, `clippy.toml`, and `[lints]`.

## Types and ownership

- Make invalid states unrepresentable: an enum with data per variant, not a struct of `Option` fields and `bool` flags that must agree.
- Parse at the boundary into a type that holds the invariant (`TryFrom`, `FromStr`, a `serde` derive) and pass that type inward. Inside, trust it; never recheck.
- Borrow by default: take `&str`, `&[T]`, `&T`, never `&String` or `&Vec<T>`. Take ownership only when the function stores or consumes the value; return owned values.
- Never `.clone()` to quiet the borrow checker; shorten the borrow, split it, or move the value. Clone only when a second owner is the intent. `Rc`/`Arc` only for shared ownership, `RefCell`/`Mutex` only for shared mutation.
- Structs own their data. A lifetime parameter on a struct only when it must borrow; elide lifetimes everywhere the compiler allows.
- Generics (`impl Trait` arguments) over `Box<dyn Trait>`; `dyn` only when the concrete types differ at runtime.
- No trait with one implementor, no generic with one concrete type, no builder for fewer than four optional fields. Tests fake only what crosses the process (network, clock, filesystem).
- Derive only what is used. `Debug` on every public type.
- Smallest visibility that compiles: private, then `pub(crate)`, then `pub`. `pub` fields only on plain data.

## Errors

- Expected failures return `Result`. `panic!`, `unwrap`, and `expect` only for a broken invariant, and then `expect("why this cannot fail")`. `unwrap` is fine in tests.
- Propagate with `?`. Add context where the reader needs it (`.context(...)` with `anyhow`, `map_err` into a variant), not at every hop.
- Libraries return a typed error enum (`thiserror` where the repo has it, else `Display` + `std::error::Error` by hand); binaries use `anyhow::Result` where the repo has it. Never `String` or `Box<dyn Error>` as a library's public error.
- Never discard an error with `let _ =`, `.ok()`, or `unwrap_or_default()`; handle it or propagate it.
- `match` on an enum the crate owns lists every variant; no `_ =>` arm that silently absorbs a new one.

## Performance

- Pass iterators; no `collect()` only to iterate again. `Vec::with_capacity` when the length is known.
- Entry API (`map.entry(k).or_insert_with(...)`) over a lookup followed by an insert.
- No `format!` or `to_string()` to build a value that is only compared or appended; `push_str`, `write!`.
- A `for` loop when the body has side effects or early exits; an iterator chain when it reads as one transformation.
- No `#[inline]`, `unsafe`, or hand-rolled data structure for speed without a benchmark showing the gain.

## Unsafe and concurrency

- No `unsafe` while a safe API does the job. Each `unsafe` block is as small as possible with a `// SAFETY:` comment proving each invariant; each `unsafe fn` has a `# Safety` doc section. Keep `#![forbid(unsafe_code)]` where it exists.
- `std::thread::scope` to share borrowed data across threads. Hold a lock for the fewest statements possible; never call unknown code or `.await` while holding one.

## Modules, dependencies, lints

- New modules are `foo.rs` with `foo/` for children, unless the repo uses `mod.rs`.
- No glob imports except `use super::*;` in a test module and a crate's own prelude.
- New dependencies enable only the features used (`default-features = false` when the defaults are not needed). No API newer than the crate's `rust-version`.
- Never `#[allow(...)]` to pass clippy; fix the code. When a lint is wrong for one item, `#[expect(clippy::name, reason = "...")]` on that item. No crate-level allows.

## Docs

- `///` docs only in a crate whose public items already have them; there, on every public item you add. First line is one sentence on what it does. `# Errors` on a public function returning `Result`, `# Panics` on one that can panic. A doctest example only when use is unclear from the signature.
- Comments are `//`, never `/* */`.

## Tests

- Unit tests in `#[cfg(test)] mod tests` at the end of the file, starting with `use super::*;`. Integration tests in `tests/` through the public API only.
- Test names are snake_case sentences stating the behavior: `rejects_empty_name`.
- Expected values are literals, never recomputed the way the code computes them. `assert_eq!` over `assert!(a == b)`.
- `#[should_panic(expected = "...")]` always names the message. `#[ignore = "reason"]` only, never bare.
