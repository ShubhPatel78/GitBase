#!/bin/sh
# Run against a dedicated demo database with two independent PostgreSQL sessions.
set -eu
: "${PGDATABASE:?Set PGDATABASE to the seeded demo database}"
tmp=$(mktemp -d "/tmp/GitBase.XXXXXXXX")
trap 'rm -rf "$tmp"' EXIT
export PGCONNECT_TIMEOUT=5
cd "$tmp"
# Hold a row lock in session A until session B finishes its NOWAIT test.
psql -X -q -v ON_ERROR_STOP=1 >holder.log 2>&1 <<'SQL' &
BEGIN;
SET LOCAL idle_in_transaction_session_timeout='30s';
SELECT branch_id FROM branches WHERE branch_id=1 FOR UPDATE;
\! touch ready
\! i=0; while [ ! -f done ] && [ "$i" -lt 20 ]; do sleep 1; i=$((i+1)); done
ROLLBACK;
SQL
holder=$!
i=0
while [ ! -f ready ]; do
    if ! kill -0 "$holder" 2>/dev/null || [ "$i" -ge 12 ]; then
        cat holder.log
        exit 1
    fi
    sleep 1
    i=$((i+1))
done
psql -X -v ON_ERROR_STOP=1 <<'SQL'
BEGIN ISOLATION LEVEL READ COMMITTED;
DO $$
BEGIN
    PERFORM 1 FROM branches WHERE branch_id=1 FOR UPDATE NOWAIT;
    RAISE EXCEPTION 'Expected lock conflict on branch 1';
EXCEPTION WHEN lock_not_available THEN
    RAISE NOTICE 'PASS: writer B detected the lock held by writer A';
END;
$$;
ROLLBACK;
SQL
touch done
wait "$holder"
psql -X -v ON_ERROR_STOP=1 <<'SQL'
BEGIN;
DO $$
BEGIN
    PERFORM 1 FROM branches WHERE branch_id=1 FOR UPDATE NOWAIT;
    IF NOT FOUND THEN RAISE EXCEPTION 'Missing branch 1'; END IF;
END;
$$;
ROLLBACK;
SQL
echo 'PASS: branch lock released'
