-- Run on a fresh seeded demo. Failed checks raise exceptions.
BEGIN;
CREATE TEMP TABLE initial_counts ON COMMIT DROP AS SELECT (SELECT count(*) FROM commits) AS changes, (SELECT count(*) FROM user_activity_logs) AS logs;
SELECT * FROM vf_history(1) ORDER BY depth;
SELECT * FROM vf_contributors WHERE repository_id = 1 ORDER BY position, username;
DO $$
BEGIN
    IF (SELECT array_agg(id ORDER BY depth) FROM vf_history(1))
       IS DISTINCT FROM ARRAY[8,2,1]::bigint[] THEN
        RAISE EXCEPTION 'Expected the seed history for branch 1';
    END IF;
    IF (SELECT array_agg(id ORDER BY id) FROM vf_ancestors(1))
        IS DISTINCT FROM ARRAY[1,2,7,8]::bigint[] THEN
        RAISE EXCEPTION 'Merge must include both histories';
    END IF;
    IF (SELECT count(*) FROM vf_contributors
        WHERE repository_id = 1 AND position = 1 AND pct = 25) <> 4 THEN
        RAISE EXCEPTION 'Ranking or tie handling failed';
    END IF;
END;
$$;
SAVEPOINT before_append;
CALL vf_append_commit(1, 1, 8, 'Demonstrate an atomic branch update');
DO $$
DECLARE
    tip bigint := (SELECT head_commit_id FROM branches WHERE branch_id = 1);
BEGIN
    IF NOT EXISTS (
        SELECT FROM commits c JOIN user_activity_logs l ON l.reference_id = c.commit_id
        WHERE c.commit_id = tip AND c.parent_commit_id = 8 AND l.activity_type = 'COMMIT'
        AND l.user_id = 1
    ) THEN RAISE EXCEPTION 'Missing commit or activity'; END IF;
    BEGIN
        CALL vf_append_commit(1, 2, 8, 'Stale update');
        RAISE EXCEPTION 'Stale update accepted';
    EXCEPTION WHEN serialization_failure THEN NULL;
    END;
    BEGIN
        CALL vf_append_commit(1, 3, tip, 'Read-only collaborator');
        RAISE EXCEPTION 'Read-only writer accepted';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
    IF NOT EXISTS (SELECT FROM vf_contributors WHERE repository_id=1
        AND position=1 AND author_user_id=1 AND pct=40)
       OR (SELECT commits FROM vf_summary WHERE repository_id=1) IS DISTINCT FROM 4::bigint
    THEN RAISE EXCEPTION 'Live view or cached totals incorrect'; END IF;
END;
$$;
REFRESH MATERIALIZED VIEW vf_summary;
DO $$
BEGIN
    IF (SELECT commits FROM vf_summary WHERE repository_id=1) IS DISTINCT FROM 5::bigint
    THEN RAISE EXCEPTION 'Refresh failed'; END IF;
END;
$$;
ROLLBACK TO before_append;
DO $$
BEGIN
    IF (SELECT head_commit_id FROM branches WHERE branch_id=1) IS DISTINCT FROM 8::bigint
       OR (SELECT count(*) FROM commits) <> (SELECT changes FROM initial_counts)
       OR (SELECT count(*) FROM user_activity_logs) <> (SELECT logs FROM initial_counts)
       OR (SELECT commits FROM vf_summary WHERE repository_id=1) IS DISTINCT FROM 4::bigint
    THEN RAISE EXCEPTION 'Rollback did not restore seed state'; END IF;
END;
$$;
COMMIT;
SELECT 'PASS: history, rankings, atomic append, access, stale head, refresh and rollback' AS result;

-- Exercise invalid writes in separate subtransactions. Unexpected SQLSTATEs propagate.
BEGIN;
DO $edges$
DECLARE
    new_branch bigint;
BEGIN
    -- duplicate
    BEGIN
        insert into repositories(repository_name,owner_user_id) values ('GitBase',1);
        RAISE EXCEPTION 'Unexpected success: duplicate';
    EXCEPTION WHEN SQLSTATE '23505' THEN NULL;
    END;
    -- missing repo
    BEGIN
        insert into commits(repository_id) values(9999);
        RAISE EXCEPTION 'Unexpected success: missing repo';
    EXCEPTION WHEN SQLSTATE '23503' THEN NULL;
    END;
    -- orphan comment
    BEGIN
        insert into discussion_comments(repository_id,user_id,comment_body) values(1,1,'no target');
        RAISE EXCEPTION 'Unexpected success: orphan comment';
    EXCEPTION WHEN SQLSTATE '23514' THEN NULL;
    END;
    -- ambiguous comment
    BEGIN
        insert into discussion_comments(repository_id,user_id,commit_id,issue_id,comment_body) values(1,1,1,1,'two targets');
        RAISE EXCEPTION 'Unexpected success: ambiguous comment';
    EXCEPTION WHEN SQLSTATE '23514' THEN NULL;
    END;
    -- unauthorized
    BEGIN
        call vf_append_commit(1,6,8,'invalid');
        RAISE EXCEPTION 'Unexpected success: unauthorized';
    EXCEPTION WHEN SQLSTATE '42501' THEN NULL;
    END;
    -- deleted user
    BEGIN
        update users set is_deleted=true where user_id=1;
        call vf_append_commit(1,1,8,'invalid');
        RAISE EXCEPTION 'Unexpected success: deleted user';
    EXCEPTION WHEN SQLSTATE '42501' THEN NULL;
    END;
    -- deleted repo
    BEGIN
        update repositories set is_deleted=true where repository_id=1;
        call vf_append_commit(1,1,8,'invalid');
        RAISE EXCEPTION 'Unexpected success: deleted repo';
    EXCEPTION WHEN SQLSTATE '42501' THEN NULL;
    END;
    -- blank
    BEGIN
        call vf_append_commit(1,1,8,'   ');
        RAISE EXCEPTION 'Unexpected success: blank';
    EXCEPTION WHEN SQLSTATE '22023' THEN NULL;
    END;
    -- tab
    BEGIN
        call vf_append_commit(1,1,8,E'\t');
        RAISE EXCEPTION 'Unexpected success: tab';
    EXCEPTION WHEN SQLSTATE '22023' THEN NULL;
    END;
    -- cross repo default branch
    BEGIN
        update repositories set default_branch_id=3 where repository_id=1;
        RAISE EXCEPTION 'Unexpected success: cross repo default branch';
    EXCEPTION WHEN SQLSTATE '23503' THEN NULL;
    END;
    -- cross repo head
    BEGIN
        update branches set head_commit_id=3 where branch_id=1;
        RAISE EXCEPTION 'Unexpected success: cross repo head';
    EXCEPTION WHEN SQLSTATE '23503' THEN NULL;
    END;
    -- cross repo PR
    BEGIN
        update pull_requests set source_branch_id=3 where pull_request_id=1;
        RAISE EXCEPTION 'Unexpected success: cross repo PR';
    EXCEPTION WHEN SQLSTATE '23503' THEN NULL;
    END;
    -- self parent
    BEGIN
        update commits set parent_commit_id=commit_id where commit_id=8;
        RAISE EXCEPTION 'Unexpected success: self parent';
    EXCEPTION WHEN SQLSTATE '23514' THEN NULL;
    END;
    -- cross repo PR target
    BEGIN
        UPDATE pull_requests SET target_branch_id=3 WHERE pull_request_id=1;
        RAISE EXCEPTION 'Unexpected success: cross repo PR target';
    EXCEPTION WHEN SQLSTATE '23503' THEN NULL;
    END;
    -- cross repo merge source_branch_id
    BEGIN
        UPDATE branch_merges SET source_branch_id=3 WHERE merge_id=1;
        RAISE EXCEPTION 'Unexpected success: cross repo merge source_branch_id';
    EXCEPTION WHEN SQLSTATE '23503' THEN NULL;
    END;
    -- cross repo merge target_branch_id
    BEGIN
        UPDATE branch_merges SET target_branch_id=3 WHERE merge_id=1;
        RAISE EXCEPTION 'Unexpected success: cross repo merge target_branch_id';
    EXCEPTION WHEN SQLSTATE '23503' THEN NULL;
    END;
    -- cross repo merge merge_commit_id
    BEGIN
        UPDATE branch_merges SET merge_commit_id=3 WHERE merge_id=1;
        RAISE EXCEPTION 'Unexpected success: cross repo merge merge_commit_id';
    EXCEPTION WHEN SQLSTATE '23503' THEN NULL;
    END;
    -- null message
    BEGIN
        CALL vf_append_commit(1,1,8,NULL);
        RAISE EXCEPTION 'Unexpected success: null message';
    EXCEPTION WHEN SQLSTATE '22023' THEN NULL;
    END;

    INSERT INTO branches(repository_id,branch_name) VALUES(1,'test-root') RETURNING branch_id INTO new_branch;
    CALL vf_append_commit(new_branch,1,NULL,'root');
    IF (SELECT count(*) FROM vf_history(new_branch)) <> 1 THEN
        RAISE EXCEPTION 'Expected one root commit';
    END IF;
    BEGIN
        UPDATE commits SET parent_commit_id=8 WHERE commit_id=1;
        RAISE EXCEPTION 'Ancestor rewrite accepted';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    IF (SELECT count(*) FROM vf_history(1)) <> 3 THEN
        RAISE EXCEPTION 'Rejected rewrite changed history';
    END IF;
    INSERT INTO commits(repository_id) VALUES(1);
    IF NOT EXISTS (SELECT 1 FROM commits c LEFT JOIN users u ON c.author_user_id=u.user_id
                   WHERE c.repository_id=1 AND c.author_user_id IS NULL AND u.username IS NULL) THEN
        RAISE EXCEPTION 'Missing authorless commit';
    END IF;
    CALL vf_append_commit(1,2,8,'writer append');
END;
$edges$;
ROLLBACK;
SELECT 'PASS: repository boundaries, permissions, messages, roots, cycles and optional authors' AS result;

-- Each expected failure runs inside its own subtransaction.
BEGIN;
CREATE FUNCTION pg_temp.expect_error(statement_text text, expected text) RETURNS void LANGUAGE plpgsql AS $$
BEGIN
    BEGIN
        EXECUTE statement_text;
    EXCEPTION WHEN OTHERS THEN
        IF SQLSTATE=expected THEN RETURN; END IF;
        RAISE;
    END;
    RAISE EXCEPTION 'Unexpected success: %',statement_text;
END;
$$;
SELECT pg_temp.expect_error('INSERT INTO commits(repository_id,parent_commit_id) VALUES(1,3)','23503');
SELECT pg_temp.expect_error('INSERT INTO commits(commit_id,repository_id,parent_commit_id,second_parent_id)
    OVERRIDING SYSTEM VALUE VALUES(-1,1,1,-2),(-2,1,-3,NULL),(-3,1,-1,NULL)','23514');
SELECT pg_temp.expect_error('CALL vf_open_pull_request(1,2,2,1,''Already merged'')','23514');
SELECT pg_temp.expect_error('UPDATE repo_releases SET tag_id=2 WHERE release_id=1','23503');
SELECT pg_temp.expect_error('UPDATE file_versions SET commit_id=3 WHERE file_version_id=1','23503');
SELECT pg_temp.expect_error('UPDATE pull_requests SET target_branch_id=source_branch_id WHERE pull_request_id=1','23514');
SELECT pg_temp.expect_error('INSERT INTO branches(repository_id) VALUES(1)','23502');
-- Each discussion type accepts a local file and rejects foreign files.
UPDATE discussion_comments SET file_id=1 WHERE comment_id IN (1,2,3);
SELECT pg_temp.expect_error('UPDATE discussion_comments SET file_id=3 WHERE comment_id=1','23503');
SELECT pg_temp.expect_error('UPDATE discussion_comments SET file_id=3 WHERE comment_id=2','23503');
SELECT pg_temp.expect_error('UPDATE discussion_comments SET file_id=3 WHERE comment_id=3','23503');
SELECT pg_temp.expect_error('UPDATE discussion_comments SET issue_id=NULL,commit_id=3 WHERE comment_id=1','23503');
SAVEPOINT revisions;
DO $$
DECLARE n bigint; logs_before bigint;
BEGIN
    INSERT INTO repo_files(repository_id,file_name,file_path)
    VALUES(1,'draft','/draft') RETURNING file_id INTO n;
    BEGIN
        CALL vf_append_commit(1,1,8,'Never added',jsonb_build_array(
            jsonb_build_object('file_id',n,'change_type','DELETED')));
        RAISE EXCEPTION 'Never-added file deleted';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    SELECT count(*) INTO logs_before FROM user_activity_logs;
    BEGIN
        CALL vf_append_commit(1,1,8,'Mixed repositories',
          '[{"file_id":1,"change_type":"MODIFIED","content":"ok"},{"file_id":3,"change_type":"MODIFIED","content":"bad"}]');
        RAISE EXCEPTION 'Foreign file accepted';
    EXCEPTION WHEN foreign_key_violation THEN NULL;
    END;
    IF EXISTS (SELECT FROM commits WHERE commit_message='Mixed repositories')
       OR (SELECT count(*) FROM user_activity_logs)<>logs_before
       OR (SELECT head_commit_id FROM branches WHERE branch_id=1)<>8
    THEN RAISE EXCEPTION 'Failed change leaked state'; END IF;
    CALL vf_append_commit(1,1,8,'Update files',
      '[{"file_id":1,"change_type":"MODIFIED","content":"abc"},{"file_id":2,"change_type":"DELETED"}]');
    SELECT head_commit_id INTO n FROM branches WHERE branch_id=1;
    IF NOT EXISTS (SELECT FROM commits WHERE commit_id=n AND commit_hash ~ '^[0-9a-f]{40}$')
       OR NOT EXISTS (SELECT FROM file_versions WHERE commit_id=n AND file_id=1 AND file_size_bytes=3
           AND content_hash=encode(sha256('abc'::bytea),'hex'))
       OR NOT EXISTS (SELECT FROM file_versions WHERE commit_id=n AND file_id=2 AND content_hash IS NULL)
    THEN RAISE EXCEPTION 'Invalid commit or file metadata'; END IF;
    BEGIN
        CALL vf_append_commit(1,1,n,'Delete twice','[{"file_id":2,"change_type":"DELETED"}]');
        RAISE EXCEPTION 'Repeated deletion accepted';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    CALL vf_append_commit(1,1,n,'Restore','[{"file_id":2,"change_type":"ADDED","content":"restored"}]');
    SELECT head_commit_id INTO n FROM branches WHERE branch_id=1;
    CALL vf_append_commit(1,1,n,'Delete restored file','[{"file_id":2,"change_type":"DELETED"}]');
END;
$$;
ROLLBACK TO revisions;
SELECT pg_temp.expect_error('UPDATE discussion_comments SET parent_comment_id=1 WHERE comment_id=2','23503');
SELECT pg_temp.expect_error('UPDATE pull_request_reviews SET reviewed_source_id=3 WHERE review_id=1','23503');
SELECT pg_temp.expect_error('UPDATE pull_request_reviews SET reviewed_target_id=3 WHERE review_id=1','23503');
SELECT pg_temp.expect_error('UPDATE pull_request_reviews SET reviewed_target_id=NULL WHERE review_id=1','23502');
SELECT pg_temp.expect_error('UPDATE repositories SET parent_repository_id=1,forked_from_commit_id=3 WHERE repository_id=4','23503');
SELECT pg_temp.expect_error('UPDATE repositories SET forked_from_commit_id=3 WHERE repository_id=4','23514');
SELECT pg_temp.expect_error('UPDATE repositories SET parent_repository_id=4 WHERE repository_id=4','23514');
UPDATE repositories SET parent_repository_id=1,forked_from_commit_id=8 WHERE repository_id=4;
UPDATE repositories SET is_deleted=true WHERE repository_id=2;
DO $$
DECLARE
    repo bigint; main_id bigint; feature bigint; root_id bigint; topic bigint;
    ticket bigint; other bigint; pr bigint; tip bigint; stale bigint; sibling bigint;
BEGIN
    IF EXISTS (SELECT FROM vf_contributors WHERE repository_id=2)
        OR EXISTS (SELECT FROM vf_public_repositories WHERE repository_id IN (2,4))
        OR NOT EXISTS (SELECT FROM vf_public_repositories WHERE repository_id=1)
    THEN RAISE EXCEPTION 'Visibility regression'; END IF;
    CALL vf_create_repository(1,'workflow-check');
    SELECT repository_id,default_branch_id INTO STRICT repo,main_id FROM repositories WHERE repository_name='workflow-check';
    INSERT INTO repo_collaborators(repository_id,user_id,access_role) VALUES(repo,2,'WRITE'),(repo,3,'READ');
    CALL vf_append_commit(main_id,1,NULL,'Start');
    SELECT head_commit_id INTO root_id FROM branches WHERE branch_id=main_id;
    CALL vf_create_branch(repo,2,'feature',root_id);
    SELECT branch_id INTO STRICT feature FROM branches WHERE repository_id=repo AND branch_name='feature';
    CALL vf_append_commit(feature,2,root_id,'Draft export');
    SELECT head_commit_id INTO topic FROM branches WHERE branch_id=feature;
    CALL vf_open_pull_request(repo,2,feature,main_id,'Original proposal');
    SELECT pull_request_id INTO STRICT stale FROM pull_requests WHERE repository_id=repo;
    PERFORM pg_temp.expect_error(format('CALL vf_open_pull_request(%s,1,%s,%s,''Duplicate'')',repo,feature,main_id),'23505');
    CALL vf_append_commit(feature,2,topic,'Fix export');
    PERFORM pg_temp.expect_error(format('CALL vf_review_pull_request(%s,3,''APPROVED'')',stale),'40001');
    PERFORM pg_temp.expect_error(format('CALL vf_close_pull_request(%s,3)',stale),'42501');
    CALL vf_close_pull_request(stale,2);
    PERFORM pg_temp.expect_error(format('CALL vf_close_pull_request(%s,2)',stale),'23514');
    IF NOT EXISTS (SELECT FROM pull_requests WHERE pull_request_id=stale AND status='CLOSED')
    THEN RAISE EXCEPTION 'Stale request still open'; END IF;
    SELECT head_commit_id INTO topic FROM branches WHERE branch_id=feature;
    CALL vf_create_issue(repo,3,'Fix export');
    SELECT issue_id INTO STRICT ticket FROM repo_issues WHERE repository_id=repo;
    CALL vf_create_issue(repo,1,'Related question');
    SELECT issue_id INTO STRICT other FROM repo_issues WHERE repository_id=repo AND issue_id<>ticket;
    UPDATE branches SET head_commit_id=NULL WHERE branch_id=main_id;
    PERFORM pg_temp.expect_error(format('CALL vf_open_pull_request(%s,2,%s,%s,''Empty target'')',repo,feature,main_id),'23514');
    PERFORM pg_temp.expect_error(format('CALL vf_open_pull_request(%s,2,%s,%s,''Empty source'')',repo,main_id,feature),'23514');
    UPDATE branches SET head_commit_id=root_id WHERE branch_id=main_id;
    CALL vf_open_pull_request(repo,2,feature,main_id,'Fix export');
    SELECT pull_request_id INTO STRICT pr FROM pull_requests WHERE repository_id=repo AND status='OPEN';
    INSERT INTO pull_request_issue_links(repository_id,pull_request_id,issue_id,link_type)
    VALUES(repo,pr,ticket,'CLOSES'),(repo,pr,other,'REFERENCES');
    PERFORM pg_temp.expect_error(format('CALL vf_review_pull_request(%s,2,''APPROVED'')',pr),'42501');
    UPDATE branches SET head_commit_id=NULL WHERE branch_id=main_id;
    PERFORM pg_temp.expect_error(format('CALL vf_review_pull_request(%s,3,''APPROVED'')',pr),'23514');
    UPDATE branches SET head_commit_id=root_id WHERE branch_id=main_id;
    CALL vf_review_pull_request(pr,3,'CHANGES_REQUESTED');
    PERFORM pg_temp.expect_error(format('CALL vf_merge_pull_request(%s,1,%s)',pr,root_id),'42501');
    CALL vf_review_pull_request(pr,3,'APPROVED');
    PERFORM pg_temp.expect_error(format('CALL vf_merge_pull_request(%s,1,0)',pr),'40001');
    BEGIN
        CALL vf_append_commit(feature,2,topic,'Unreviewed edit');
        CALL vf_merge_pull_request(pr,1,root_id);
        RAISE EXCEPTION 'Stale review accepted';
    EXCEPTION WHEN serialization_failure THEN NULL;
    END;
    UPDATE users SET is_deleted=true WHERE user_id=3;
    PERFORM pg_temp.expect_error(format('CALL vf_merge_pull_request(%s,1,%s)',pr,root_id),'42501');
    UPDATE users SET is_deleted=false WHERE user_id=3;
    DELETE FROM repo_collaborators WHERE repository_id=repo AND user_id=3;
    PERFORM pg_temp.expect_error(format('CALL vf_merge_pull_request(%s,1,%s)',pr,root_id),'42501');
    INSERT INTO repo_collaborators(repository_id,user_id,access_role) VALUES(repo,3,'READ');
    CALL vf_append_commit(main_id,1,root_id,'Target changed');
    SELECT head_commit_id INTO root_id FROM branches WHERE branch_id=main_id;
    PERFORM pg_temp.expect_error(format('CALL vf_merge_pull_request(%s,1,%s)',pr,root_id),'42501');
    CALL vf_review_pull_request(pr,3,'APPROVED');
    CALL vf_create_branch(repo,2,'sibling',topic);
    SELECT branch_id INTO STRICT sibling FROM branches WHERE repository_id=repo AND branch_name='sibling';
    CALL vf_open_pull_request(repo,2,sibling,main_id,'Parallel proposal');
    CALL vf_merge_pull_request(pr,1,root_id);
    SELECT head_commit_id INTO tip FROM branches WHERE branch_id=main_id;
    IF NOT EXISTS (SELECT FROM commits WHERE commit_id=tip AND parent_commit_id=root_id AND second_parent_id=topic)
        OR (SELECT count(*) FROM vf_ancestors(main_id))<>5
        OR NOT EXISTS (SELECT FROM repo_issues WHERE issue_id=ticket AND status='CLOSED' AND closed_at IS NOT NULL)
        OR NOT EXISTS (SELECT FROM repo_issues WHERE issue_id=other AND status='OPEN')
        OR NOT EXISTS (SELECT FROM pull_requests WHERE pull_request_id=pr AND status='MERGED')
    THEN RAISE EXCEPTION 'Merge regression'; END IF;
    PERFORM pg_temp.expect_error(format('CALL vf_merge_pull_request(%s,1,%s)',
        (SELECT pull_request_id FROM pull_requests WHERE repository_id=repo AND title='Parallel proposal'),tip),'23514');
    PERFORM pg_temp.expect_error(format('CALL vf_close_pull_request(%s,1)',pr),'23514');
    CALL vf_close_issue(other,1);
    CALL vf_create_release(repo,1,tip,'v1.0','Export support');
    IF NOT EXISTS (SELECT FROM repo_releases r JOIN repo_tags t USING(repository_id,tag_id)
        WHERE r.repository_id=repo AND t.commit_id=tip) THEN RAISE EXCEPTION 'Missing release'; END IF;
END;
$$;
ROLLBACK;
SELECT 'PASS: integrity, approvals, two-parent merge, issue closure and release' AS result;
