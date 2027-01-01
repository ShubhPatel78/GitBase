# GitBase normalization analysis

## First normal form

Each row represents one fact. An issue with three labels has three rows in `issue_label_mappings`. Each stores one issue ID and one label ID. A query can match a label by equality without parsing a list.

## Second normal form

Attributes outside a candidate key must depend on the entire key. For example, the role in `repo_collaborators` belongs to the pair (repository_id, user_id). One person can have different roles in two repositories, and one repository can have collaborators with different roles. The username belongs in `users` because the user ID alone determines it.

## Third normal form

A repository identifies its owner through `owner_user_id`. The owner’s email depends on that user ID and stays in `users`. Changing an email therefore requires one update even when the account owns several repositories.

## Boyce–Codd normal form

Every determinant of a nontrivial functional dependency must be a superkey. In `repositories`, both repository_id and the pair (owner_user_id, repository_name) identify a row. A name alone does not. The sample data demonstrates this with multiple owners of repositories named Graph.

The pair `(pull_request_id, issue_id)` determines `link_type` in `pull_request_issue_links`. Neither ID alone determines how the two records are linked. The extra `repository_id` depends on either ID alone. This intentional redundancy lets PostgreSQL enforce two composite foreign keys, but it violates 2NF for that relation.

## Dependency review

| Relation | Key or determinant | Consequence |
| --- | --- | --- |
| users | user_id, username and email are separate candidate keys | Each identifies one profile. |
| repositories | repository_id or (owner_user_id, repository_name) | Neither name nor owner is unique alone. |
| branches | branch_id or (repository_id, branch_name) | Branch names are mandatory and unique per project. |
| repo_collaborators | (repository_id, user_id) → access_role | A role applies to one membership. |
| issue_label_mappings | issue_id → repository_id and label_id → repository_id | Partial dependency for repository validation, as in the PR link table. |
| discussion_comments | comment_id → discussion target → repository_id | Repeating the repository ID ensures an attached file belongs to the discussion’s project. |
| file_versions | (file_id, commit_id) → change_type, file_id → repository_id | Repository scope is repeated to reject changes across projects. |
| pull_request_reviews | review_id → pull_request_id → repository_id | Repeating the repository ID keeps both reviewed commits in the same project as the request. |
| repo_releases | release_id → tag_id → repository_id | A transitive dependency is retained for a checked repository reference. |

A normalized alternative derives repository ownership through joins. Enforcing agreement across both sides then needs an additional check, such as a constraint trigger that also handles changes to the referenced records.

## Limits of the analysis

A surrogate primary key alone cannot prove BCNF. Check business rules that span tables before asserting it for the entire schema. For example, if a tag always determines its repository, storing the repository again on a release creates a potential redundancy. Derive the repository through the tag where possible, or validate that the two references agree.
