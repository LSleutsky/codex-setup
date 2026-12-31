# SQLx

- Check parameter binding, expected row counts and missing-row behavior. Trace authorization and tenant scope through the query.
- Verify related writes use the same transaction and roll back on failure. Count queries as input grows and check for redundant pools.
- Compare changed queries with migrations and any checked-in offline metadata used by CI.
