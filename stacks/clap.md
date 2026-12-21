# Clap

- Derive API (`Parser`, `Subcommand`, `Args`, `ValueEnum`) unless the repo uses the builder.
- Fields are typed: `PathBuf`, numbers, `ValueEnum` enums, `Option<T>` when optional, `Vec<T>` when repeated. Clap parses and reports errors; no hand parsing of a `String` afterwards. Custom checks go in a `value_parser`.
- A field's doc comment is its help text; no `help = "..."` repeating it.
- `main` parses once and passes the typed values down. Nothing below `main` reads `std::env::args`.
