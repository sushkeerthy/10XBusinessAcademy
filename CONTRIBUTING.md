# Contribution and deployment agreement

## Responsibilities

- **Sushmitha / change author:** describe the intended business behavior, update the
  canonical object definition, and open one PR per logical change. Clarify business
  ambiguity and review substantive corrections to the proposal.
- **Deployment coordinator:** prepare the change folder, inspect the exact Fabric target,
  resolve dependencies, apply the reviewed revision, verify, and merge. This is the
  only agent permitted to write to Fabric for that deployment.
- **Independent reviewer:** review SQL, grain, dependencies, rollback, and edge cases.
  Read-only: no Fabric writes, branch changes, or merges.
- **Sai / approver:** accept the deployment plan and approve each Fabric write through
  the confirmation hook. GitHub access never establishes Fabric ownership or permission.

Use one project checkout tracking `origin/main` and one isolated worktree per PR.
Parallelize read-only review, not writes. Process one deployment at a time per target
workspace/database, including PRs whose objects overlap indirectly.

## Authoring a PR

1. Branch from current `main`; canonical definitions live in `sql/<type>/<schema>.<object>.sql`.
   Root-level SQL files are non-authoritative legacy copies; do not edit them (see README).
2. Update the canonical definition, not another version-suffixed copy. For removals,
   explicitly describe the affected consumers and destructive consequences.
3. Supply business intent, affected objects, the proposed target, and acceptance cases
   in the PR template. The coordinator can add the executable change folder to the same
   PR before review; it must be present before the SQL change is mergeable.
4. Prepare `changes/<YYYY-MM-DD>-<slug>/` as specified in `changes/README.md`. Keep its
   execution SQL consistent with the canonical definitions. Include all related callers
   and objects in dependency order; do not split an inseparable deployment across PRs.
5. Do not commit generated backups or live query output. A static green check is not
   SQL approval or evidence of deployment.

## Deployment gates

1. **Pin and review.** Record the PR number, base commit, exact head SHA, change folder,
   and intended object list. Finish independent review and author clarification before
   proposing a write. Any new commit invalidates the earlier review and deployment proof,
   except an update from `main` handled as described in gate 6.
2. **Preflight.** Resolve signed-in identity, exact workspace/item/database, environment,
   ownership, and writability with the FabricDev preflight skill. Never infer the target
   from the PR title. Do not modify another team's Fabric items.
3. **Drift, impact, and baseline.** Compare live definitions with the repository baseline;
   explain differences before applying. Capture backups, same-database dependents, Fabric
   item references, grain/count/KPI baselines, and explicit verification expectations.
   For a materialized table, find its writers (loaders) as well as its readers, and plan
   any loader edits with their owner as described in `changes/README.md`.
   Use `COLLATE` for cross-database text joins. Test in an existing dev/test target first
   where available; otherwise document and approve the production-only exception.
4. **Prepare and approve.** Complete rollback and verification. Run the local FabricDev
   `change_check` on the folder. Show the actual SQL, target, impact, and rollback to Sai;
   each write remains subject to its confirmation hook. Do not deploy untrusted PR SQL
   merely because GitHub Actions passed.
5. **Apply and verify.** Use the SQL-change skill and `apply_change` for one logical
   change, with each `verify.sql` check in its own `GO` batch. Apply loader edits in the
   folder's stated order, one confirmed write at a time, and run post-refresh checks after
   the refresh. Verify the new definitions, acceptance cases, preserved grain/KPIs, and
   affected consumers. Before/after query output must be assessed against expectations, not
   just collected. Do not assume every DDL/data operation is reversible or transactional.
6. **Receipt and merge.** Recheck the PR head SHA and current base immediately before
   merging. If `main` advanced, reassess dependencies and integration before merging.
   To update the branch from `main`, use a merge commit, not a rebase, so the deployed head
   stays in history. If `git diff <deployed-head> <new-head>` changes none of this PR's
   change folder or canonical files, rerun the read-only checks and merge the new head with a
   receipt addendum naming the deployed head, the new head, and that re-verification.
   Otherwise reassess and redeploy as needed.
   Confirm the approved definitions are still live and no conflicting deployment occurred.
   Post a sanitized receipt and merge using a merge commit and a head-SHA guard, so the
   deployed head stays in `main`'s history:
   `gh pr merge <number> --merge --match-head-commit <verified-head-sha>`.
   Record the resulting merge commit in the private deployment record.

A receipt identifies the PR, deployed head SHA, target/environment, deployment time,
verification outcome, and private evidence/rollback reference. Do not publish confidential
numbers or paths. If deployment succeeded but merge failed, preserve the receipt and
reconcile the PR; do not blindly run the change again. Failed verification blocks merging;
report the failure and propose rollback, which requires a separate write approval.

Repository-only changes, such as this workflow setup, require review and static checks
but no Fabric deployment receipt. Do not report those PRs as Fabric deployments.

## GitHub owner configuration

These settings require repository admin access; CODEOWNERS alone does not enforce them.

- Make the repository private before publishing internal definitions or deployment evidence.
  Confirm that the GitHub plan supports the required protection rules for a private repo.
- Protect `main`: PRs only, at least one approving review, required code-owner review,
  dismissal of stale approvals, resolution of review conversations, no force pushes or
  branch deletion, and enforcement for administrators where supported.
- Require the `change-contract` status check and an up-to-date branch before merging.
  GitHub creates that check after the workflow first runs.
- Do not configure auto-merge or deployment on merge. The coordinator enforces the
  separate Fabric deployment/verification gate; the static check cannot enforce it.
- Only enable unattended deployment in a separate approved change with an authenticated
  deployment identity, target controls, concurrency control, and protected approvals.

The setup was prepared with write access, not admin access. Until the owner enables
protection, these merge rules are a working agreement rather than technical enforcement.
