# GitBase

A PostgreSQL database that models how teams work together on GitHub. It connects **people, code, issues, reviews and releases** so you can follow a project from a bug report to a published version.

![Database](https://img.shields.io/badge/Database-PostgreSQL-336791?logo=postgresql&logoColor=white)
![Language](https://img.shields.io/badge/Language-PL%2FpgSQL-E76F28)
![Schema](https://img.shields.io/badge/Schema-28_tables-7952B3)
![Reports](https://img.shields.io/badge/SQL_queries-22-087EA4)
[![License](https://img.shields.io/badge/License-MIT-238636)](LICENSE)

[Features](#features) · [Sample project](#inside-the-sample-project) · [Database design](#database-design) · [Quick start](#quick-start) · [Try the demo](#try-the-demo)

---

## Features

### 👥 People & repositories

- **Profiles** show who owns a project, where they contribute and who follows them.
- **Repositories** record ownership, public or private visibility, forks, default branches and clone history.
- **Collaborator roles** distinguish owners, maintainers, writers and readers. A user can have different roles in different projects.

### 🐛 Issues & planning

- **Issues** track who reported a problem, who’s responsible for it and whether it’s still open.
- **Labels and priorities** separate bugs from feature requests and flag urgent work.
- **Milestones** group related issues under a shared goal, such as the next release.

### 🌿 Code & file history

- **Branches** let you follow separate lines of work, such as development and the stable version.
- **File versions** record when someone adds, edits, renames or deletes a file. A diff stores the changes between two versions.
- **History** follows a branch back to its first change. A merge can have two parents, one from each branch.

### 🔀 Reviews & releases

- **Pull requests** show who proposed a change, which branches it affects and which issues it addresses.
- **Reviews** record approvals, comments and requests for changes. Another active project member must approve the current revisions. If the target changes, the team needs a fresh review. Threaded replies keep discussions attached to the relevant issue, pull request or commit.
- **Merges, tags and releases** show how work came together and which version shipped with each set of release notes.

### 🔔 Community & activity

- **Stars, watches and pins** record which projects people like, follow or feature on their profiles.
- **Notifications** distinguish unread updates from ones a user has seen. Activity logs keep a record of actions across projects.
- **Moderation** tracks blocked accounts and reports of spam, abuse or fake accounts.

---

## Inside the Sample Project

The [sample database](database/seed.sql) includes 40 users, 30 repositories, 60 branches, 334 commits, 110 issues, 41 pull requests and 81 reviews. Here’s what you can find in the repository named **GitBase**.

| Question | Answer from the sample data |
| --- | --- |
| Who owns the project? | `user1` owns it. `user2` has write access and `user3` has read access. |
| Which bug was assigned to `user2`? | Issue **#1** was a high-priority export bug in milestone `v1`. |
| Who reviewed the proposed fix? | `user2` opened pull request **#1** from `dev` to `main`. `user3` approved it. |
| Did the merge close the issue? | Yes. The merge procedure rejects work already in the target branch. It closes issues linked with `CLOSES` and leaves `REFERENCES` links alone. Issue **#1** is closed. Issue **#2**, about empty input files, is still open. |
| Which file changed? | The file history shows two versions of `main.cpp`, first added and then modified. |
| Which version shipped? | Release **#1** points to tag `v1.0` on the merge at commit 8. |

[Try the full workflow](docs/DESIGN.md#working-with-the-procedures) · Create a project, report an issue, review a change, merge it and publish a release.

## Reports & Analytics

The [22 ready-to-run queries](examples/reports.sql) answer questions about the whole platform. You can find the five most starred repositories, see who follows whom, check review decisions, list unread notifications or spot projects with no code yet.

Two views give you a quick look at a project without writing a long query.

| View | What it shows |
| --- | --- |
| `vf_summary` | A snapshot of each active repository’s commit count and open issues. Refresh it after changes. |
| `vf_contributors` | Each contributor’s rank and share of the work, measured by commits with a known author. Tied contributors share a rank. |

---

### Sample output

The [quick start](#quick-start) queries return these results on a fresh database.

| repository_name | commits | open_issues |
| --- | ---: | ---: |
| GitBase | 4 | 1 |

| username | commit_count | position | pct |
| --- | ---: | ---: | ---: |
| user1 | 1 | 1 | 25.00 |
| user2 | 1 | 1 | 25.00 |
| user3 | 1 | 1 | 25.00 |
| user4 | 1 | 1 | 25.00 |

All four contributors share first place because each authored one of the four commits.

## Database Design

The [28 tables](database/DDL.sql) connect through shared IDs. For example, one pull request can address several issues. A separate table stores those links, so each issue keeps its own assignee, priority and discussion.

[Original ER diagram](docs/diagrams/ERD.png) · [Current schema](database/DDL.sql) · [Design decisions](docs/DESIGN.md) · [Normalization](docs/normalization.md)

### How PostgreSQL keeps the data consistent

| Database feature | What it does here |
| --- | --- |
| Foreign keys and checks | Keep branches in the correct repository and attach each comment to exactly one discussion. |
| Transactions and triggers | Save a change, log the activity and update the branch together. If the transaction fails, all three changes roll back. |
| Row locks | Prevent two writers from silently overwriting each other’s branch updates. |
| Recursive queries | Follow a branch’s history and stop if a record appears twice. |
| Window functions | Rank contributors separately in each repository. |
| Indexes | Help PostgreSQL find recent changes and open issues without scanning every row. |

**Scope.** You interact with GitBase through SQL. It stores GitHub-style records and relationships. It doesn’t host Git repositories, authenticate users or send notifications. The [write procedure](database/advanced.sql) checks the role of the supplied user ID.

---

## Project Structure

| Folder | Contents |
| --- | --- |
| [database/](database/) | Schema, sample records, stored procedures, views and indexes |
| [examples/](examples/) | A guided commit demo and reporting queries |
| [docs/](docs/) | Diagrams, normalization and a two-session concurrency exercise |
| [tests/](tests/) | Transaction checks, locking tests and an indexing benchmark |

---

## Quick Start

You’ll need Git, a running PostgreSQL server, `createdb`, `psql` and permission to create a database.

```sh
git clone https://github.com/ShubhPatel78/GitBase.git &&
cd GitBase &&
createdb gitbase_demo &&
psql -X -v ON_ERROR_STOP=1 -d gitbase_demo -f database/setup.sql &&
psql -X -d gitbase_demo
```

> Use a fresh demo database. Running `DDL.sql` directly drops project tables and their dependent objects.

### Explore a repository

Paste these queries into the PostgreSQL prompt to see the project summary and contributor rankings.

```sql
SELECT repository_name, commits, open_issues
FROM vf_summary
WHERE repository_id = 1;

SELECT username, commit_count, position, pct
FROM vf_contributors
WHERE repository_id = 1
ORDER BY position, username;
```

You should see **4 commits and 1 open issue**. All four contributors share first place, with **25%** each.

To explore all 22 reports, enter `\i examples/reports.sql` at the same prompt. Use `\q` to return to your terminal.

### Try the demo

[The commit example](examples/first_commit.sql) updates `main.cpp`, shows the commit ID, file hash and byte count, then rolls back. The optional fifth argument to `vf_append_commit` lists changes to registered files. Omit it for a commit without file changes. The database stores file metadata and hashes. Its commit hashes are local identifiers, not Git object IDs.

<details>
<summary><strong>Demo commands, tests and query performance</strong></summary>

Run these from the repository folder with the original sample data. The first demo adds a change and then undoes it. The last command needs a POSIX shell.

```sh
export PGDATABASE=gitbase_demo
psql -X -v ON_ERROR_STOP=1 -f examples/first_commit.sql
psql -X -v ON_ERROR_STOP=1 -f tests/transactions.sql
psql -X -v ON_ERROR_STOP=1 -f tests/benchmark.sql
sh tests/concurrency.sh
```

The [benchmark suite](tests/benchmark.sql) measures open issues, contributor rankings, review joins and the cost of inserting 10,000 rows with and without an index.

The [indexing benchmark](tests/benchmark.sql) finds the 20 newest changes for one repository among 100,000 rows. It prints the PostgreSQL version and memory settings, runs one warmup per plan and reports minimum, median and maximum execution times across nine trials each. Compare the medians on the same machine. Planning and index creation are excluded. Cache state and hardware affect the results.

[Two-session walkthrough](docs/isolation.md) · [PostgreSQL CI](https://github.com/ShubhPatel78/GitBase/actions/workflows/postgres.yml)

</details>

---

[MIT License](LICENSE)
