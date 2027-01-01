-- Branch 1 is main. Its latest commit in the sample data is 8.
SELECT id AS commit_id, parent_id FROM vf_history(1) ORDER BY depth;

-- Add a change as user 1. Refuse to write if someone has moved main since commit 8.
BEGIN;
CALL vf_append_commit(1, 1, 8, 'Update the export example',
    '[{"file_id":1,"change_type":"MODIFIED","content":"int main() { return 0; }"}]');
SELECT c.commit_hash, f.file_path, v.content_hash, v.file_size_bytes
FROM branches b JOIN commits c ON c.commit_id=b.head_commit_id
JOIN file_versions v ON v.commit_id=c.commit_id
JOIN repo_files f ON f.file_id=v.file_id WHERE b.branch_id=1;
SELECT id AS commit_id, parent_id, message
FROM vf_history(1) WHERE depth = 0;
ROLLBACK;

-- The new row is gone and main points to 8 again. IDs can still skip numbers.
SELECT head_commit_id AS restored_head FROM branches WHERE branch_id = 1;
