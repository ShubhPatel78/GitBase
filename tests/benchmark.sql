-- Same top-20 query, same generated data. No changes to project tables.
BEGIN;
CREATE TEMP TABLE vf_bench ON COMMIT DROP AS
SELECT i::bigint AS commit_id, (i % 100)::bigint AS repository_id,
       timestamp '2026-01-01' + i * interval '1 second' AS committed_at
FROM generate_series(1, 100000) AS g(i);
ANALYZE vf_bench;
SELECT version(), current_setting('work_mem') AS work_mem, current_setting('shared_buffers') AS shared_buffers;
CREATE TEMP TABLE vf_samples(phase text, trial int, elapsed_ms numeric) ON COMMIT DROP;
-- Discard one warmup and time nine executions per plan, excluding planning.
CREATE FUNCTION pg_temp.vf_measure(label text) RETURNS void LANGUAGE plpgsql AS $$
DECLARE plan json;
BEGIN
    FOR i IN 0..9 LOOP
        EXECUTE 'EXPLAIN (ANALYZE, TIMING OFF, FORMAT JSON)
            SELECT commit_id, committed_at FROM vf_bench WHERE repository_id=42
            ORDER BY committed_at DESC, commit_id DESC LIMIT 20' INTO plan;
        IF (plan->0->'Plan'->>'Actual Rows')::numeric <> 20 THEN RAISE EXCEPTION 'Unexpected row count'; END IF;
        IF i>0 THEN
            INSERT INTO vf_samples VALUES(label,i,(plan->0->>'Execution Time')::numeric);
        END IF;
    END LOOP;
END;
$$;
SELECT pg_temp.vf_measure('without index');
EXPLAIN (ANALYZE, BUFFERS)
SELECT commit_id, committed_at FROM vf_bench
WHERE repository_id = 42 ORDER BY committed_at DESC, commit_id DESC LIMIT 20;

CREATE INDEX vf_bench_recent_idx ON vf_bench
    (repository_id, committed_at DESC, commit_id DESC);
EXPLAIN (ANALYZE, BUFFERS)
SELECT commit_id, committed_at FROM vf_bench
WHERE repository_id = 42 ORDER BY committed_at DESC, commit_id DESC LIMIT 20;

SELECT pg_temp.vf_measure('with index');
SELECT phase, count(*) AS trials, min(elapsed_ms) AS min_ms,
       percentile_disc(0.5) WITHIN GROUP (ORDER BY elapsed_ms) AS median_ms,
       max(elapsed_ms) AS max_ms
FROM vf_samples GROUP BY phase ORDER BY phase DESC;

-- Compare real project tables as well as the synthetic top-20 lookup.
EXPLAIN (ANALYZE, BUFFERS)
SELECT issue_id FROM repo_issues WHERE repository_id=13 AND status='OPEN' ORDER BY created_at DESC;
EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM vf_contributors WHERE repository_id=13;
EXPLAIN (ANALYZE, BUFFERS)
SELECT pr.title, u.username, v.review_status FROM pull_requests pr
JOIN pull_request_reviews v USING(pull_request_id) JOIN users u ON u.user_id=v.reviewer_user_id
WHERE pr.repository_id=13;

-- Same input and empty tables. Only one destination maintains the lookup index.
CREATE TEMP TABLE vf_plain (LIKE vf_bench) ON COMMIT DROP;
CREATE TEMP TABLE vf_indexed (LIKE vf_bench INCLUDING INDEXES) ON COMMIT DROP;
EXPLAIN (ANALYZE, BUFFERS) INSERT INTO vf_plain SELECT * FROM vf_bench WHERE commit_id<=10000;
EXPLAIN (ANALYZE, BUFFERS) INSERT INTO vf_indexed SELECT * FROM vf_bench WHERE commit_id<=10000;
ROLLBACK;
