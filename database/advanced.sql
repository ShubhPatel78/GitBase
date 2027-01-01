-- GitBase | Install after DDL.sql and seed.sql.
BEGIN;

CREATE INDEX IF NOT EXISTS commits_repo_recent_idx
    ON commits (repository_id, committed_at DESC, commit_id DESC);
CREATE INDEX IF NOT EXISTS issues_open_idx
    ON repo_issues (repository_id, created_at DESC) WHERE status = 'OPEN';

-- Also serializes competing opens for the same directed pair.
CREATE UNIQUE INDEX IF NOT EXISTS one_open_request_per_pair
    ON pull_requests(repository_id,source_branch_id,target_branch_id)
    WHERE status='OPEN';

-- A direct INSERT and a procedure call both pass through this trigger.
CREATE OR REPLACE FUNCTION vf_log_commit() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
    INSERT INTO user_activity_logs
        (user_id, activity_type, reference_id, activity_metadata)
    VALUES (NEW.author_user_id, 'COMMIT', NEW.commit_id,
            json_build_object('repository_id', NEW.repository_id,
                              'parent_commit_id', NEW.parent_commit_id));
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS vf_commit_activity ON commits;
CREATE TRIGGER vf_commit_activity AFTER INSERT ON commits
    FOR EACH ROW EXECUTE FUNCTION vf_log_commit();

-- Caller supplies the last head it observed. NULL denotes an empty branch.
-- The caller owns the transaction, including any rollback.
DROP PROCEDURE IF EXISTS vf_append_commit(bigint,bigint,bigint,text);
CREATE OR REPLACE PROCEDURE vf_append_commit(
    p_branch bigint, p_author bigint, p_expected_head bigint, p_message text,
    p_changes jsonb DEFAULT '[]'::jsonb
) LANGUAGE plpgsql AS $$
DECLARE
    b branches%ROWTYPE;
    new_id bigint;
    change record;
BEGIN
    IF p_message IS NULL OR p_message !~ '[^[:space:]]' THEN
        RAISE EXCEPTION 'Commit message required' USING ERRCODE = '22023';
    END IF;
    SELECT * INTO STRICT b FROM branches WHERE branch_id = p_branch FOR UPDATE;
    IF b.head_commit_id IS DISTINCT FROM p_expected_head THEN
        RAISE EXCEPTION 'Branch changed. Reload the head before retrying.'
            USING ERRCODE = '40001';
    END IF;
    IF NOT EXISTS (
        SELECT 1 FROM repositories r JOIN users u ON u.user_id = p_author
        WHERE r.repository_id = b.repository_id AND NOT r.is_deleted
          AND NOT u.is_deleted AND (r.owner_user_id = p_author OR EXISTS (
            SELECT 1 FROM repo_collaborators c
            WHERE c.repository_id = r.repository_id AND c.user_id = p_author
              AND c.access_role IN ('OWNER','MAINTAINER','WRITE')
          ))
    ) THEN
        RAISE EXCEPTION 'Active writer required' USING ERRCODE = '42501';
    END IF;
    IF b.head_commit_id IS NOT NULL AND NOT EXISTS (
        SELECT 1 FROM commits WHERE commit_id = b.head_commit_id
            AND repository_id = b.repository_id
    ) THEN
        RAISE EXCEPTION 'Branch head belongs to another repository';
    END IF;
    INSERT INTO commits(repository_id, author_user_id, parent_commit_id, commit_message)
    VALUES (b.repository_id, p_author, b.head_commit_id, p_message)
    RETURNING commit_id INTO new_id;
    IF jsonb_typeof(p_changes) IS DISTINCT FROM 'array' THEN
        RAISE EXCEPTION 'Expected a list of file changes' USING ERRCODE='22023';
    END IF;
    FOR change IN SELECT * FROM jsonb_to_recordset(p_changes)
        AS f(file_id bigint, change_type text, content jsonb)
    LOOP
        IF change.file_id IS NULL OR change.change_type IS NULL OR
           (CASE WHEN change.change_type='DELETED' THEN change.content IS NOT NULL
                ELSE jsonb_typeof(change.content) IS DISTINCT FROM 'string' END)
        THEN RAISE EXCEPTION 'Supply file ID, change type and text content except for deletions'
            USING ERRCODE='22023';
        END IF;
        -- Registration alone does not put a file on a branch. Only consider
        -- reachable additions and deletions, including merged work.
        IF change.change_type='DELETED' AND (
            SELECT v.change_type FROM vf_ancestors(p_branch) a
            JOIN file_versions v ON v.commit_id=a.id
            WHERE v.file_id=change.file_id AND v.change_type IN ('ADDED','DELETED')
            ORDER BY v.commit_id DESC LIMIT 1
        ) IS DISTINCT FROM 'ADDED' THEN
            RAISE EXCEPTION 'File is absent on this branch' USING ERRCODE='23514';
        END IF;
        INSERT INTO file_versions(repository_id,file_id,commit_id,change_type,content_hash,file_size_bytes)
        SELECT b.repository_id,change.file_id,new_id,change.change_type,
               encode(sha256(data),'hex'),octet_length(data)
        FROM (SELECT convert_to(change.content #>> '{}','UTF8') AS data) bytes;
    END LOOP;
    -- The identifier includes the assigned ID and revision metadata, never raw file contents.
    UPDATE commits SET commit_hash=left(encode(sha256(convert_to(
        jsonb_build_array(new_id,b.repository_id,b.head_commit_id,p_author,p_message,
          (SELECT jsonb_agg(jsonb_build_array(file_id,change_type,content_hash) ORDER BY file_id)
           FROM file_versions WHERE commit_id=new_id))::text,'UTF8')),'hex'),40)
    WHERE commit_id=new_id;
    UPDATE branches SET head_commit_id = new_id WHERE branch_id = p_branch;
END;
$$;

-- Follow a single-parent chain. Stop on a cycle or a cross-repository edge.
CREATE OR REPLACE FUNCTION vf_history(p_branch bigint)
RETURNS TABLE(depth integer, id bigint, parent_id bigint, message text)
LANGUAGE sql STABLE AS $$
    WITH RECURSIVE chain AS (
        SELECT 0 AS n, c.*, ARRAY[c.commit_id] AS path
        FROM branches b JOIN commits c ON c.commit_id = b.head_commit_id
            AND c.repository_id = b.repository_id
        WHERE b.branch_id = p_branch
        UNION ALL
        SELECT h.n + 1, c.*, h.path || c.commit_id
        FROM chain h JOIN commits c ON c.commit_id = h.parent_commit_id
            AND c.repository_id = h.repository_id
        WHERE NOT c.commit_id = ANY(h.path)
    )
    SELECT n, commit_id, parent_commit_id, commit_message FROM chain ORDER BY n;
$$;

CREATE OR REPLACE VIEW vf_contributors AS
WITH totals AS (
    SELECT repository_id, author_user_id, count(*) AS commit_count
    FROM commits JOIN repositories USING (repository_id) WHERE NOT is_deleted AND author_user_id IS NOT NULL
    GROUP BY repository_id, author_user_id
)
SELECT t.*, u.username,
       dense_rank() OVER (PARTITION BY repository_id ORDER BY commit_count DESC) AS position,
       round(100.0 * commit_count / sum(commit_count) OVER (PARTITION BY repository_id), 2) AS pct
FROM totals t JOIN users u ON u.user_id = t.author_user_id;

-- Aggregate each child relation first to prevent join fan-out.
CREATE MATERIALIZED VIEW IF NOT EXISTS vf_summary AS
SELECT r.repository_id, r.repository_name, coalesce(c.total,0) AS commits,
       coalesce(i.total,0) AS open_issues
FROM repositories r
LEFT JOIN (SELECT repository_id, count(*) total FROM commits GROUP BY repository_id) c
    USING (repository_id)
LEFT JOIN (SELECT repository_id, count(*) total FROM repo_issues
           WHERE status = 'OPEN' GROUP BY repository_id) i USING (repository_id)
WHERE NOT r.is_deleted;
CREATE UNIQUE INDEX IF NOT EXISTS vf_summary_pk ON vf_summary(repository_id);
REFRESH MATERIALIZED VIEW vf_summary;

-- First-parent history remains available via vf_history. UNION visits a shared ancestor once.
CREATE OR REPLACE FUNCTION vf_ancestors(p_branch bigint) RETURNS TABLE(id bigint)
LANGUAGE sql STABLE AS $$
    WITH RECURSIVE lineage(id) AS (
        SELECT head_commit_id FROM branches WHERE branch_id=p_branch AND head_commit_id IS NOT NULL
        UNION
        SELECT parent.id FROM lineage l JOIN commits c ON c.commit_id=l.id
        CROSS JOIN LATERAL (VALUES(c.parent_commit_id),(c.second_parent_id)) parent(id)
        WHERE parent.id IS NOT NULL
    )
    SELECT id FROM lineage
$$;

CREATE OR REPLACE VIEW vf_public_repositories AS
SELECT * FROM repositories WHERE visibility_type='PUBLIC' AND NOT is_deleted;

-- These routines take trusted application user IDs. The caller controls the transaction.
CREATE OR REPLACE FUNCTION vf_require_role(repo bigint, actor bigint, allow_read boolean DEFAULT false)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
    IF NOT EXISTS (
        SELECT FROM repositories r JOIN users u ON u.user_id=actor
        WHERE r.repository_id=repo AND NOT r.is_deleted AND NOT u.is_deleted
          AND (r.owner_user_id=actor OR EXISTS (
              SELECT FROM repo_collaborators rc WHERE rc.repository_id=repo AND rc.user_id=actor
              AND (allow_read OR rc.access_role IN ('OWNER','WRITE','MAINTAINER'))))
    ) THEN RAISE EXCEPTION 'Insufficient repository access' USING ERRCODE='42501'; END IF;
END;
$$;

CREATE OR REPLACE PROCEDURE vf_create_repository(actor bigint, project text, visibility text DEFAULT 'PRIVATE')
LANGUAGE plpgsql AS $$
DECLARE repo bigint; b bigint;
BEGIN
    IF NOT EXISTS (SELECT FROM users WHERE user_id=actor AND NOT is_deleted)
    THEN RAISE EXCEPTION 'Inactive owner' USING ERRCODE='42501'; END IF;
    INSERT INTO repositories(owner_user_id,repository_name,visibility_type)
    VALUES(actor,project,visibility) RETURNING repository_id INTO repo;
    INSERT INTO branches(repository_id,branch_name) VALUES(repo,'main') RETURNING branch_id INTO b;
    UPDATE repositories SET default_branch_id=b WHERE repository_id=repo;
END;
$$;

CREATE OR REPLACE PROCEDURE vf_create_branch(repo bigint, actor bigint, branch text, start_at bigint)
LANGUAGE plpgsql AS $$
BEGIN
    PERFORM vf_require_role(repo,actor);
    INSERT INTO branches(repository_id,branch_name,head_commit_id) VALUES(repo,branch,start_at);
END;
$$;

CREATE OR REPLACE PROCEDURE vf_create_issue(repo bigint, actor bigint, subject text, urgency text DEFAULT 'MEDIUM')
LANGUAGE plpgsql AS $$
BEGIN
    PERFORM vf_require_role(repo,actor,true);
    INSERT INTO repo_issues(repository_id,created_by_user_id,title,status,priority)
    VALUES(repo,actor,subject,'OPEN',urgency);
END;
$$;

CREATE OR REPLACE PROCEDURE vf_close_issue(ticket bigint, actor bigint)
LANGUAGE plpgsql AS $$
DECLARE i repo_issues%ROWTYPE;
BEGIN
    SELECT * INTO STRICT i FROM repo_issues WHERE issue_id=ticket FOR UPDATE;
    PERFORM vf_require_role(i.repository_id,actor);
    IF i.status <> 'OPEN' THEN RAISE EXCEPTION 'Issue already closed'; END IF;
    UPDATE repo_issues SET status='CLOSED',closed_at=now() WHERE issue_id=ticket;
END;
$$;

CREATE OR REPLACE PROCEDURE vf_open_pull_request(repo bigint, actor bigint, src bigint, dst bigint, subject text)
LANGUAGE plpgsql AS $$
DECLARE tip bigint;
BEGIN
    PERFORM vf_require_role(repo,actor);
    PERFORM 1 FROM branches WHERE repository_id=repo AND branch_id IN (src,dst)
    ORDER BY branch_id FOR SHARE;
    SELECT head_commit_id INTO STRICT tip FROM branches WHERE branch_id=src AND repository_id=repo;
    IF tip IS NULL OR NOT EXISTS (SELECT FROM branches WHERE repository_id=repo
            AND branch_id=dst AND head_commit_id IS NOT NULL) THEN
        RAISE EXCEPTION 'Both branches need a commit in this repository' USING ERRCODE='23514';
    END IF;
    IF EXISTS (SELECT FROM vf_ancestors(dst) WHERE id=tip) THEN
        RAISE EXCEPTION 'Source already in target history' USING ERRCODE='23514';
    END IF;
    INSERT INTO pull_requests(repository_id,created_by_user_id,source_branch_id,target_branch_id,title,status,review_head_id)
    VALUES(repo,actor,src,dst,subject,'OPEN',tip);
END;
$$;

-- Closing does not require the captured source tip to still be current.
CREATE OR REPLACE PROCEDURE vf_close_pull_request(pr bigint, actor bigint)
LANGUAGE plpgsql AS $$
DECLARE req pull_requests%ROWTYPE;
BEGIN
    SELECT * INTO STRICT req FROM pull_requests WHERE pull_request_id=pr FOR UPDATE;
    PERFORM vf_require_role(req.repository_id,actor);
    IF req.status <> 'OPEN' THEN
        RAISE EXCEPTION 'Only open requests can be closed' USING ERRCODE='23514';
    END IF;
    UPDATE pull_requests SET status='CLOSED',updated_at=clock_timestamp()
    WHERE pull_request_id=pr;
END;
$$;

CREATE OR REPLACE PROCEDURE vf_review_pull_request(pr bigint, actor bigint, decision text, note text DEFAULT NULL)
LANGUAGE plpgsql AS $$
DECLARE req pull_requests%ROWTYPE;
BEGIN
    SELECT * INTO STRICT req FROM pull_requests WHERE pull_request_id=pr FOR UPDATE;
    PERFORM vf_require_role(req.repository_id,actor,true);
    IF req.status <> 'OPEN' OR req.created_by_user_id=actor THEN
        RAISE EXCEPTION 'Review requires an open request by another user' USING ERRCODE='42501';
    END IF;
    PERFORM 1 FROM branches WHERE branch_id IN (req.source_branch_id,req.target_branch_id)
    ORDER BY branch_id FOR SHARE;
    IF EXISTS (SELECT FROM branches WHERE branch_id IN (req.source_branch_id,req.target_branch_id)
            AND head_commit_id IS NULL) THEN
        RAISE EXCEPTION 'Both branches need a commit' USING ERRCODE='23514';
    END IF;
    IF req.review_head_id IS DISTINCT FROM (SELECT head_commit_id FROM branches WHERE branch_id=req.source_branch_id)
    THEN RAISE EXCEPTION 'Source changed. Close this request before opening a replacement.' USING ERRCODE='40001'; END IF;
    INSERT INTO pull_request_reviews(repository_id,pull_request_id,reviewer_user_id,review_status,review_comment,
        reviewed_source_id,reviewed_target_id)
    VALUES(req.repository_id,pr,actor,decision,note,req.review_head_id,
        (SELECT head_commit_id FROM branches WHERE branch_id=req.target_branch_id));
END;
$$;

-- Record a merge of already resolved work. File conflicts are outside this model.
CREATE OR REPLACE PROCEDURE vf_merge_pull_request(pr bigint, actor bigint, expected_target bigint)
LANGUAGE plpgsql AS $$
DECLARE req pull_requests%ROWTYPE; src bigint; dst bigint; merged bigint;
BEGIN
    SELECT * INTO STRICT req FROM pull_requests WHERE pull_request_id=pr FOR UPDATE;
    PERFORM vf_require_role(req.repository_id,actor);
    IF req.status <> 'OPEN' THEN RAISE EXCEPTION 'Request is not open'; END IF;
    PERFORM 1 FROM branches WHERE branch_id IN (req.source_branch_id,req.target_branch_id)
    ORDER BY branch_id FOR UPDATE;
    SELECT head_commit_id INTO src FROM branches WHERE branch_id=req.source_branch_id;
    SELECT head_commit_id INTO dst FROM branches WHERE branch_id=req.target_branch_id;
    IF src IS NULL OR dst IS NULL THEN RAISE EXCEPTION 'Need two distinct branch tips'; END IF;
    IF src IS DISTINCT FROM req.review_head_id OR dst IS DISTINCT FROM expected_target THEN
        RAISE EXCEPTION 'Branch changed since review' USING ERRCODE='40001';
    END IF;
    IF EXISTS (SELECT FROM vf_ancestors(req.target_branch_id) WHERE id=src) THEN
        RAISE EXCEPTION 'Source already in target history' USING ERRCODE='23514';
    END IF;

    -- Keep membership stable until the merge finishes. Exclude disabled accounts
    -- and former collaborators, even if they approved before losing access.
    PERFORM 1 FROM repositories WHERE repository_id=req.repository_id FOR SHARE;
    PERFORM 1 FROM users WHERE user_id IN (
        SELECT reviewer_user_id FROM pull_request_reviews WHERE pull_request_id=pr
    ) OR user_id=actor ORDER BY user_id FOR SHARE;
    PERFORM 1 FROM repo_collaborators WHERE repository_id=req.repository_id
        ORDER BY user_id FOR SHARE;
    PERFORM vf_require_role(req.repository_id,actor);
    IF NOT (SELECT coalesce(bool_and(review_status='APPROVED'),false) FROM (
        SELECT DISTINCT ON (v.reviewer_user_id) v.review_status
        FROM pull_request_reviews v
        JOIN users u ON u.user_id=v.reviewer_user_id AND NOT u.is_deleted
        JOIN repositories r ON r.repository_id=req.repository_id
        WHERE v.pull_request_id=pr AND v.reviewer_user_id<>req.created_by_user_id
          AND v.review_status<>'COMMENTED'
          AND v.reviewed_source_id=src AND v.reviewed_target_id=dst
          AND (r.owner_user_id=u.user_id OR EXISTS (
              SELECT FROM repo_collaborators rc WHERE rc.repository_id=r.repository_id AND rc.user_id=u.user_id))
        ORDER BY v.reviewer_user_id,v.review_id DESC
    ) latest) THEN RAISE EXCEPTION 'Independent approval required for current revisions' USING ERRCODE='42501'; END IF;
    INSERT INTO commits(repository_id,author_user_id,parent_commit_id,second_parent_id,commit_message)
    VALUES(req.repository_id,actor,dst,src,'Merge: '||req.title) RETURNING commit_id INTO merged;
    UPDATE commits SET commit_hash=left(encode(sha256(convert_to(
        jsonb_build_array(merged,req.repository_id,dst,src,actor,commit_message)::text,'UTF8')),'hex'),40)
    WHERE commit_id=merged;
    UPDATE branches SET head_commit_id=merged WHERE branch_id=req.target_branch_id;
    INSERT INTO branch_merges(repository_id,source_branch_id,target_branch_id,merge_commit_id,merged_by_user_id,merge_strategy)
    VALUES(req.repository_id,req.source_branch_id,req.target_branch_id,merged,actor,'MERGE');
    UPDATE pull_requests SET status='MERGED',updated_at=now() WHERE pull_request_id=pr;
    UPDATE repo_issues i SET status='CLOSED',closed_at=now()
    FROM pull_request_issue_links l WHERE l.issue_id=i.issue_id AND l.pull_request_id=pr
    AND l.link_type='CLOSES' AND i.status='OPEN';
END;
$$;

CREATE OR REPLACE PROCEDURE vf_create_release(repo bigint, actor bigint, revision bigint, label text, notes text)
LANGUAGE plpgsql AS $$
DECLARE tag bigint;
BEGIN
    PERFORM vf_require_role(repo,actor);
    INSERT INTO repo_tags(repository_id,commit_id,tag_name) VALUES(repo,revision,label) RETURNING tag_id INTO tag;
    INSERT INTO repo_releases(repository_id,tag_id,created_by_user_id,release_title,release_notes)
    VALUES(repo,tag,actor,label,notes);
END;
$$;
COMMIT;
