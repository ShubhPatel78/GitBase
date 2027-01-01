-- Run with psql against a new, empty demo database.
\set ON_ERROR_STOP on
DO $$
BEGIN
    IF current_database() <> 'gitbase_demo' OR EXISTS (
        SELECT 1 FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
        WHERE n.nspname NOT IN ('pg_catalog', 'information_schema')
          AND n.nspname NOT LIKE 'pg_%' AND c.relkind IN ('r','p','v','m','f')
    ) THEN
        RAISE EXCEPTION 'Setup needs an empty database named gitbase_demo. Existing tables have been left alone.';
    END IF;
END;
$$;
\ir DDL.sql
\ir seed.sql
\ir advanced.sql
\echo 'Ready. Try examples/first_commit.sql next.'
