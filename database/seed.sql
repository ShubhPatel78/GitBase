-- GitBase sample records
BEGIN;
INSERT INTO users (user_id, username, email, password_hash)
OVERRIDING SYSTEM VALUE VALUES
(1,'user1','user1@example.org','x'),
(2,'user2','u2@example.org','x'),
(3,'user3','u3@example.org','x'),
(4,'user4','u4@example.org','x'),
(5,'user5','u5@example.org','x'),
(6,'user6','u6@example.org','x'),
(7,'user7','u7@example.org','x'),
(8,'user8','u8@example.org','x'),
(9,'user9','u9@example.org','x'),
(10,'user10','u10@example.org','x');

INSERT INTO repositories (repository_id, repository_name, owner_user_id, visibility_type)
OVERRIDING SYSTEM VALUE VALUES
(1,'GitBase',1,'PUBLIC'),
(2,'CP',2,'PUBLIC'),
(3,'Algo',3,'PUBLIC'),
(4,'Web',4,'PRIVATE'),
(5,'Sys',5,'PUBLIC'),
(6,'ML',6,'PUBLIC'),
(7,'OS',7,'PUBLIC'),
(8,'DB',8,'PUBLIC'),
(9,'Graph',9,'PUBLIC'),
(11,'Graph',1,'PUBLIC'),
(12,'Graph',7,'PUBLIC'),
(10,'AI',10,'PUBLIC');

INSERT INTO commits (commit_id, repository_id, author_user_id, parent_commit_id, commit_hash, second_parent_id)
OVERRIDING SYSTEM VALUE VALUES
(1,1,1,NULL,'h1',NULL),
(2,1,2,1,'h2',NULL),
(3,2,2,NULL,'h3',NULL),
(4,3,3,NULL,'h4',NULL),
(5,4,4,NULL,'h5',NULL),
(6,5,5,NULL,'h6',NULL),
(7,1,3,2,'h7',NULL),
(8,1,4,2,'h8',7),
(9,2,2,3,'h9',NULL),
(10,3,3,4,'h10',NULL);

INSERT INTO branches (branch_id, repository_id, branch_name, head_commit_id)
OVERRIDING SYSTEM VALUE VALUES
(1,1,'main',8),
(2,1,'dev',7),
(3,2,'main',9),
(4,3,'main',10),
(5,4,'main',5),
(6,5,'main',6);

UPDATE repositories SET default_branch_id = 1 WHERE repository_id = 1;
UPDATE repositories SET default_branch_id = 3 WHERE repository_id = 2;

INSERT INTO repo_collaborators
OVERRIDING SYSTEM VALUE VALUES
(1,2,'WRITE'),
(1,3,'READ'),
(2,1,'WRITE'),
(3,4,'WRITE');

INSERT INTO repo_files (file_id, repository_id, file_name, file_path)
OVERRIDING SYSTEM VALUE VALUES
(1,1,'main.cpp','/main.cpp'),
(2,1,'util.cpp','/util.cpp'),
(3,2,'cp.cpp','/cp.cpp'),
(4,3,'graph.cpp','/graph.cpp');

INSERT INTO file_versions (repository_id,file_version_id,file_id,commit_id,content_hash,change_type)
OVERRIDING SYSTEM VALUE VALUES
(1,1,1,1,'c1','ADDED'),
(1,2,1,2,'c2','MODIFIED'),
(1,3,2,2,'c3','ADDED'),
(2,4,3,3,'c4','ADDED'),
(3,5,4,4,'c5','ADDED');

INSERT INTO file_diffs (file_id,diff_id, old_file_version_id, new_file_version_id, diff_content, diff_format)
OVERRIDING SYSTEM VALUE VALUES
(1,1,1,2,E'@@ -1 +1 @@\n-return 1;\n+return 0;','UNIFIED');

INSERT INTO repo_tags (tag_id, repository_id, commit_id, tag_name)
OVERRIDING SYSTEM VALUE VALUES
(1,1,8,'v1.0'),
(2,2,9,'v1.0');

INSERT INTO repo_releases (release_id, repository_id, tag_id, created_by_user_id)
OVERRIDING SYSTEM VALUE VALUES
(1,1,1,1),
(2,2,2,2);

INSERT INTO branch_merges (merge_id, repository_id, source_branch_id, target_branch_id, merge_commit_id, merged_by_user_id, merge_strategy)
OVERRIDING SYSTEM VALUE VALUES
(1,1,2,1,8,1,'MERGE');

INSERT INTO pull_requests (pull_request_id, repository_id, source_branch_id, target_branch_id, created_by_user_id, status, title, review_head_id)
OVERRIDING SYSTEM VALUE VALUES
(1,1,2,1,2,'MERGED','Return success after export',7);

INSERT INTO pull_request_reviews (review_id, pull_request_id, reviewer_user_id, review_status, repository_id, reviewed_source_id, reviewed_target_id)
OVERRIDING SYSTEM VALUE VALUES
(1,1,3,'APPROVED',1,7,2);

INSERT INTO milestones (milestone_id, repository_id, title, status)
OVERRIDING SYSTEM VALUE VALUES
(1,1,'v1','OPEN');

INSERT INTO repo_issues (issue_id, repository_id, created_by_user_id, assigned_to_user_id, status, priority, milestone_id, title, closed_at)
OVERRIDING SYSTEM VALUE VALUES
(1,1,1,2,'CLOSED','HIGH',1,'Exporter returns an error on success',now()),
(2,1,1,2,'OPEN','MEDIUM',1,'Handle empty input files',NULL);

INSERT INTO discussion_comments (repository_id,comment_id,user_id,issue_id,comment_body)
OVERRIDING SYSTEM VALUE VALUES
(1,1,2,1,'I can reproduce this on an empty export.');

INSERT INTO discussion_comments (repository_id,comment_id,user_id,commit_id,comment_body)
OVERRIDING SYSTEM VALUE VALUES
(1,2,3,1,'Can we add a test for the exit code?');

INSERT INTO discussion_comments (repository_id,comment_id,user_id,pull_request_id,comment_body)
OVERRIDING SYSTEM VALUE VALUES
(1,3,4,1,'The export now exits successfully.');

INSERT INTO repo_stars
OVERRIDING SYSTEM VALUE VALUES
(2,1),(3,1),(4,1),(5,2);

INSERT INTO user_follows
OVERRIDING SYSTEM VALUE VALUES
(1,2),(2,3),(3,4),(1,3),(1,7),(7,1),(2,4),(3,2);

INSERT INTO repo_watchers
OVERRIDING SYSTEM VALUE VALUES
(1,1,'ALL'),(2,1,'ALL');

INSERT INTO notifications (notification_id,user_id,notification_type,reference_id)
OVERRIDING SYSTEM VALUE VALUES
(1,1,'PR',1),
(2,2,'ISSUE',1);

INSERT INTO user_activity_logs (activity_id,user_id,activity_type,reference_id)
OVERRIDING SYSTEM VALUE VALUES
(1,1,'CREATE_REPOSITORY',1),
(2,2,'COMMIT',2);

INSERT INTO issue_labels (label_id, repository_id, label_name, label_color)
OVERRIDING SYSTEM VALUE VALUES
(1,1,'bug','#ff0000'),
(2,1,'feature','#00ff00');

INSERT INTO issue_label_mappings (issue_id,label_id,repository_id) VALUES (1,1,1),(2,2,1);

INSERT INTO user_reports (report_id,reported_user_id,reporter_user_id,report_reason,report_status)
OVERRIDING SYSTEM VALUE VALUES
(1,2,1,'SPAM','OPEN');

INSERT INTO user_blocks
OVERRIDING SYSTEM VALUE VALUES
(1,3);

INSERT INTO repo_clones (clone_id,repository_id,cloned_by_user_id,clone_type)
OVERRIDING SYSTEM VALUE VALUES
(1,1,2,'HTTPS');

INSERT INTO user_pinned_repos
OVERRIDING SYSTEM VALUE VALUES
(1,1),(2,2);

INSERT INTO pull_request_issue_links
OVERRIDING SYSTEM VALUE VALUES
(1,1,'CLOSES',1);

SELECT setval(pg_get_serial_sequence('pull_request_reviews','review_id'),1);
SELECT setval(pg_get_serial_sequence('discussion_comments','comment_id'),3);
-- Synthetic teams for reporting. Explicit IDs keep the examples reproducible.
UPDATE commits SET commit_message=(ARRAY['Initialize exporter','Fix return code','Add sorting exercises',
 'Load graph fixtures','Start landing page','Read service settings','Test empty exports',
 'Merge export fix','Add complexity notes','Handle disconnected graphs'])[commit_id],
 commit_hash=md5('demo-'||commit_id)||lpad(commit_id::text,8,'0'),
 committed_at=now()-(11-commit_id)*interval '1 day';
UPDATE repo_releases SET release_title='First stable release',release_notes='Initial public version.';
INSERT INTO users(user_id,username,email,password_hash) OVERRIDING SYSTEM VALUE
SELECT n, name, name||'@example.org','disabled'
FROM unnest(ARRAY['mira','kabir','noor','alex','riya','sam','kai','asha','neil','maya','sana','dev','jay','ira','zoe','li','tara','avi','leo','nik','arun','jia','erin','tia','omar','mia','ira_s','neil_s','ishan','nikita']) WITH ORDINALITY x(name,i)
CROSS JOIN LATERAL (SELECT i+10 AS n) u;

INSERT INTO repositories(repository_id,owner_user_id,repository_name,visibility_type)
OVERRIDING SYSTEM VALUE
SELECT i+12,i+10,name,CASE WHEN i%4=0 THEN 'PRIVATE' ELSE 'PUBLIC' END
FROM unnest(ARRAY['campus-map','bus-schedule','course-search','library-catalog','event-calendar',
 'study-groups','room-booking','lab-inventory','attendance','meal-planner','paper-archive',
 'club-directory','hostel-help','lost-and-found','student-forum','bike-share','exam-planner','notice-board'])
 WITH ORDINALITY x(name,i);

INSERT INTO repo_collaborators(repository_id,user_id,access_role)
SELECT r,r+k,CASE WHEN k=1 THEN 'WRITE' ELSE 'MAINTAINER' END
FROM generate_series(13,30) r CROSS JOIN generate_series(1,2) k;

-- Each project has a main line and two independent feature branches.
INSERT INTO commits(commit_id,repository_id,author_user_id,parent_commit_id,commit_message,committed_at)
OVERRIDING SYSTEM VALUE
SELECT r*100+n,r,CASE WHEN n<9 THEN r-2 WHEN n<14 THEN r+1 ELSE r+2 END,
 CASE WHEN n=1 THEN NULL WHEN n=14 THEN r*100+8 ELSE r*100+n-1 END,
 (ARRAY['Create project','Define schema','Import sample records','Validate input','Add search',
 'Handle missing results','Add smoke tests','Document setup','Add CSV export','Check column order',
 'Quote fields','Handle empty exports','Test export','Add filters','Sort results','Paginate results',
 'Test pagination','Handle invalid page numbers'])[n],now()-(20-n)*interval '1 day'
FROM generate_series(13,30) r CROSS JOIN generate_series(1,18) n;
INSERT INTO branches(branch_id,repository_id,branch_name,head_commit_id) OVERRIDING SYSTEM VALUE
SELECT r*10+k,r,(ARRAY['main','export','filters'])[k],r*100+(ARRAY[8,13,18])[k]
FROM generate_series(13,30) r CROSS JOIN generate_series(1,3) k;
UPDATE repositories SET default_branch_id=repository_id*10+1 WHERE repository_id>=13;

INSERT INTO repo_issues(issue_id,repository_id,created_by_user_id,assigned_to_user_id,title,status,priority,closed_at)
OVERRIDING SYSTEM VALUE
SELECT r*10+k,r,r-2,r+1,(ARRAY['Fix duplicate search results','Add CSV download','Preserve filters',
 'Support keyboard navigation','Validate empty names','Document import format'])[k],
 CASE WHEN k<=2 THEN 'CLOSED' ELSE 'OPEN' END,(ARRAY['HIGH','MEDIUM','LOW'])[1+(k+r)%3],
 CASE WHEN k<=2 THEN now() END
FROM generate_series(13,30) r CROSS JOIN generate_series(1,6) k;
INSERT INTO pull_requests(pull_request_id,repository_id,source_branch_id,target_branch_id,created_by_user_id,title,status,review_head_id)
OVERRIDING SYSTEM VALUE
SELECT r*10+k,r,r*10+1+k,r*10+1,r+k,(ARRAY['Export results as CSV','Filter results by date'])[k],
 CASE WHEN k=2 AND r%3=0 THEN 'CLOSED' ELSE 'OPEN' END,r*100+CASE WHEN k=1 THEN 13 ELSE 18 END
FROM generate_series(13,30) r CROSS JOIN generate_series(1,2) k;
-- Older proposals closed without merging.
INSERT INTO pull_requests(pull_request_id,repository_id,source_branch_id,target_branch_id,created_by_user_id,title,status,review_head_id)
OVERRIDING SYSTEM VALUE
SELECT r*10+3,r,r*10+2,r*10+1,r+1,'Prototype export layout','CLOSED',r*100+10
FROM generate_series(13,16) r;
INSERT INTO pull_request_reviews(pull_request_id,reviewer_user_id,review_status,review_comment,repository_id,reviewed_source_id,reviewed_target_id)
SELECT pull_request_id,repository_id-2,CASE WHEN pull_request_id%2=0 THEN 'CHANGES_REQUESTED' ELSE 'APPROVED' END,
 CASE WHEN pull_request_id%2=0 THEN 'Please test an empty range.' ELSE 'Verified the CSV column order.' END,
 repository_id,review_head_id,(SELECT head_commit_id FROM branches WHERE branch_id=target_branch_id)
FROM pull_requests WHERE repository_id>=13;
INSERT INTO pull_request_reviews(pull_request_id,reviewer_user_id,review_status,review_comment,repository_id,reviewed_source_id,reviewed_target_id)
SELECT pull_request_id,CASE WHEN created_by_user_id=repository_id+1 THEN repository_id+2 ELSE repository_id+1 END,'COMMENTED','Please include a usage example.',
 repository_id,review_head_id,(SELECT head_commit_id FROM branches WHERE branch_id=target_branch_id)
FROM pull_requests WHERE repository_id>=13;
INSERT INTO discussion_comments(repository_id,user_id,issue_id,comment_body)
SELECT repository_id,assigned_to_user_id,issue_id,'Tracking this for the next release.'
FROM repo_issues WHERE repository_id>=13;
INSERT INTO discussion_comments(repository_id,user_id,issue_id,parent_comment_id,comment_body)
SELECT i.repository_id,i.created_by_user_id,i.issue_id,c.comment_id,'I can help verify the fix.'
FROM repo_issues i JOIN discussion_comments c USING(issue_id) WHERE i.repository_id>=13 AND i.status='OPEN';
INSERT INTO repo_stars(user_id,repository_id)
SELECT u,r FROM generate_series(13,30) r CROSS JOIN generate_series(11,40) u WHERE (u*r)%11<3 AND u<>r-2;

-- Advance identity sequences past explicit fixture IDs.
SELECT setval(pg_get_serial_sequence('branch_merges', 'merge_id'), max(merge_id)) FROM branch_merges;
SELECT setval(pg_get_serial_sequence('branches', 'branch_id'), max(branch_id)) FROM branches;
SELECT setval(pg_get_serial_sequence('commits', 'commit_id'), max(commit_id)) FROM commits;
SELECT setval(pg_get_serial_sequence('discussion_comments', 'comment_id'), max(comment_id)) FROM discussion_comments;
SELECT setval(pg_get_serial_sequence('file_diffs', 'diff_id'), max(diff_id)) FROM file_diffs;
SELECT setval(pg_get_serial_sequence('file_versions', 'file_version_id'), max(file_version_id)) FROM file_versions;
SELECT setval(pg_get_serial_sequence('issue_labels', 'label_id'), max(label_id)) FROM issue_labels;
SELECT setval(pg_get_serial_sequence('milestones', 'milestone_id'), max(milestone_id)) FROM milestones;
SELECT setval(pg_get_serial_sequence('notifications', 'notification_id'), max(notification_id)) FROM notifications;
SELECT setval(pg_get_serial_sequence('pull_request_reviews', 'review_id'), max(review_id)) FROM pull_request_reviews;
SELECT setval(pg_get_serial_sequence('pull_requests', 'pull_request_id'), max(pull_request_id)) FROM pull_requests;
SELECT setval(pg_get_serial_sequence('repo_clones', 'clone_id'), max(clone_id)) FROM repo_clones;
SELECT setval(pg_get_serial_sequence('repo_files', 'file_id'), max(file_id)) FROM repo_files;
SELECT setval(pg_get_serial_sequence('repo_issues', 'issue_id'), max(issue_id)) FROM repo_issues;
SELECT setval(pg_get_serial_sequence('repo_releases', 'release_id'), max(release_id)) FROM repo_releases;
SELECT setval(pg_get_serial_sequence('repo_tags', 'tag_id'), max(tag_id)) FROM repo_tags;
SELECT setval(pg_get_serial_sequence('repositories', 'repository_id'), max(repository_id)) FROM repositories;
SELECT setval(pg_get_serial_sequence('user_activity_logs', 'activity_id'), max(activity_id)) FROM user_activity_logs;
SELECT setval(pg_get_serial_sequence('user_reports', 'report_id'), max(report_id)) FROM user_reports;
SELECT setval(pg_get_serial_sequence('users', 'user_id'), max(user_id)) FROM users;
COMMIT;
