# GitBase database design

A repository has an owner, but each commit records its own author. To list contributors, group the repository’s commits by author. Joining through the owner instead would assign every change to one person.

## Identity and relationships

| Table | Primary key | Relationship |
| --- | --- | --- |
| users | user_id | Username and email are independently unique. |
| repositories | repository_id | Each owner can use a repository name once. A fork point must belong to the specified parent repository. |
| commits | commit_id | Each commit belongs to one repository. Its author and parent are optional. |
| branches | branch_id | Each branch belongs to a repository. A repository may select a default branch. |

## From a change to a review

1. Create a repository for an existing user. Leave the default branch unset until the branch exists.
2. Create a root commit with no parent. Create the main branch and select it as the repository default.
3. Record a feature change as a child commit. Keep the file identity in `repo_files` and the revision in `file_versions` so earlier revisions remain available.
4. Open a pull request from the feature branch to main. Link related issues through `pull_request_issue_links` so one change can address several issues without duplicating the request.

## Integrity checks

- Two owners can each create a repository named demo. A second demo for the same owner must fail.
- A commit with an unknown repository must fail. A commit without an associated user remains valid.
- Check that the default branch belongs to the selected repository. A branch ID alone cannot guarantee this.
- When counting commits alongside linked issues, count distinct commit IDs to avoid counting a change once per issue.

## Working with the procedures

Use the sample IDs after setup. Try the full workflow without changing the sample rows. The example assumes one session and uses psql variables to capture generated IDs.

```sql
BEGIN;
CALL vf_create_repository(1,'export-demo');
SELECT repository_id AS repo, default_branch_id AS base FROM repositories
WHERE owner_user_id=1 AND repository_name='export-demo' \gset
INSERT INTO repo_collaborators(repository_id,user_id,access_role)
VALUES (:repo,2,'WRITE'),(:repo,3,'READ');
CALL vf_append_commit(:base,1,NULL,'Start');
SELECT head_commit_id AS original FROM branches WHERE branch_id=:base \gset
CALL vf_create_branch(:repo,2,'export',:original);
SELECT branch_id AS feature FROM branches WHERE repository_id=:repo AND branch_name='export' \gset
CALL vf_create_issue(:repo,3,'Support CSV export');
SELECT issue_id AS ticket FROM repo_issues WHERE repository_id=:repo \gset
CALL vf_append_commit(:feature,2,:original,'Add CSV export');
CALL vf_open_pull_request(:repo,2,:feature,:base,'Export results');
SELECT pull_request_id AS pr FROM pull_requests WHERE repository_id=:repo \gset
INSERT INTO pull_request_issue_links(repository_id,pull_request_id,issue_id,link_type)
VALUES (:repo,:pr,:ticket,'CLOSES');
CALL vf_review_pull_request(:pr,3,'APPROVED');
CALL vf_merge_pull_request(:pr,1,:original);
SELECT head_commit_id AS revision FROM branches WHERE branch_id=:base \gset
CALL vf_create_release(:repo,1,:revision,'v1.0','CSV export');
SELECT title,status FROM repo_issues WHERE issue_id=:ticket;
SELECT * FROM vf_ancestors(:base);
ROLLBACK;
```

The issue should be closed and the graph should contain three distinct commits. For an unrelated issue use `CALL vf_close_issue(issue_id, actor_id)` with an active writer. Direct SQL access is trusted. These routines neither authenticate users nor resolve file conflicts.

A file must have been added on the branch or in merged work before it can be deleted. The append procedure uses the highest reachable commit ID with an addition or deletion for that file. This assumes procedure-generated commit order. Imported histories with out-of-order IDs need separate validation.

## Review and merge

```mermaid
flowchart LR
    A[Open issue] --> B[Propose change]
    B --> C{Independent review}
    C -->|Changes requested| D[Revise and resubmit]
    D --> B
    C -->|Approved| E[Merge]
    E --> F[Close linked issues]
    E --> G[Tag release]
```

Both branches need a commit before opening or reviewing a request. The opening procedure captures the source tip. Only one request can be open for each source and target branch pair. If the source changes, a writer can run `CALL vf_close_pull_request(pr_id, actor_id);` and open a replacement. Closing preserves the reviews and leaves the branches and issues unchanged. Each review records both branch tips. If the target advances, review the new pair again on the same request. Only the latest non-comment decision per reviewer for the current pair counts. A reviewer must be active and still own or belong to the project at merge time. Read access permits review. The author cannot approve their own request. Restoring access makes an earlier approval eligible again if both tips still match. At least one approval is required. An outstanding change request blocks the merge. Both branch rows lock in ascending ID order. Opening and merging both check whether the target already contains the source, including through a second parent. Only links marked `CLOSES` change issue state.

## Two-parent history

```mermaid
flowchart LR
    A[Shared start] --> B[Main change]
    A --> C[Feature change]
    B --> D[Merge]
    C --> D
    D --> E[Release tag]
```

`vf_history` follows the first parent. `vf_ancestors` includes the second parent and deduplicates shared history. Both terminate on cycles. Parent links, commit IDs and repository membership are immutable after insertion. A statement trigger checks both parent links across each inserted batch and rejects cycles, including forward references in a bulk import. More than two parents would require a junction table.

## Schema reference

The [original ER diagram](diagrams/ERD.png) shows the starting design. For the current GitBase schema, see the [column list](diagrams/Schema.png) and [table definitions](../database/DDL.sql). These include repository-specific constraints, two parents for merge commits and the revisions recorded at review time.
