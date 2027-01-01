# Concurrency lab

Use a **disposable, freshly seeded PostgreSQL database** after loading [advanced.sql](../database/advanced.sql). Open two psql terminals connected to that same database. Keep other writers out of the lab.

## Lock contention

Run `PGDATABASE=gitbase_demo sh tests/concurrency.sh` from the repository root. Session A locks branch 1. Session B requests the same lock with `NOWAIT` and checks for SQLSTATE 55P03. After A rolls back, B must acquire the lock successfully. Both sessions roll back. The script needs a POSIX shell and two database connections.

## Snapshot visibility

The following exercise uses a temporary change to the description of the demo repository. Session B must commit for the change to become visible. Run the cleanup step after each trial.

**1. Session A** starts a transaction and reads the original description (NULL in the seed).

```sql
BEGIN ISOLATION LEVEL READ COMMITTED;
SELECT repository_description FROM repositories WHERE repository_id = 1;
```

**2. Session B** changes the description and commits.

```sql
BEGIN;
UPDATE repositories SET repository_description = 'snapshot demo'
WHERE repository_id = 1 AND repository_description IS NULL;
COMMIT;
```

**3. Session A** repeats its read inside the same transaction.

```sql
SELECT repository_description FROM repositories WHERE repository_id = 1;
ROLLBACK;
```

**4. Session B** restores the seed value.

```sql
UPDATE repositories SET repository_description = NULL
WHERE repository_id = 1 AND repository_description = 'snapshot demo';
```

Repeat steps 1–4 with `BEGIN ISOLATION LEVEL REPEATABLE READ;` in step 1.

| Isolation level | First read | Second read | Reason |
|---|---|---|---|
| Read committed | NULL | snapshot demo | Each statement gets a fresh snapshot. |
| Repeatable read | NULL | NULL | The transaction retains its first snapshot. |

## Competing commits

In A, run `BEGIN;` followed by `CALL vf_append_commit(1, 1, 8, 'first writer');`. Leave the transaction open. In B, run `CALL vf_append_commit(1, 2, 8, 'second writer');` in autocommit mode. The second call waits for the branch row. Run `ROLLBACK;` in A. B can then append to head 8. This leaves one new commit in the demo database.

On a fresh copy, repeat with `COMMIT;` in A instead. Under read committed, B sees the new head after waiting and raises SQLSTATE 40001. Roll back any failed explicit transaction, reload the branch, reconcile the change and retry the full transaction. Never retry with the stale head.

Run this last because it changes the sample history. The rollback checks in [transactions.sql](../tests/transactions.sql) expect the original seed.
