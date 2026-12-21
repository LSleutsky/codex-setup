# SQLx

- Queries use `query!`/`query_as!` where the repo does, else `query`/`query_as` with `.bind()`. Never `format!` a value into SQL; dynamic SQL goes through `QueryBuilder` with `push_bind`.
- When the repo commits `.sqlx/`, a changed checked query needs `cargo sqlx prepare`; say so rather than pointing it at a database you were not given.
- One pool, built at startup and shared through state. Never a connection per request.
- Writes that must succeed together run in one transaction (`pool.begin()`), committed explicitly; dropping it rolls back.
- Migrations are created with `sqlx migrate add` and never edited once applied.
- `fetch_one`, `fetch_optional`, or `fetch_all` by what the caller needs; a list query has a `LIMIT`. No query inside a loop: fetch the set with `= ANY($1)` and a slice.
