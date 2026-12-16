## Business intent

Describe the behavior this change should deliver and what must remain unchanged.

## Change type

- [ ] SQL / DDL / DML change
- [ ] Repository-only change; no Fabric write

## Scope and proposed target

List affected objects, proposed workspace/database/environment, dependencies, and order.
The coordinator must resolve the exact target and ownership before deployment.

## Change folder and verification

Link the change folder. Describe rollback, baseline/invariants, acceptance cases, and
expected results, including boundaries and error paths affected by this change.
Do not paste customer/employee records or confidential financial results.

## Author and review checklist

- [ ] Canonical definitions and forward SQL agree; all affected callers are included.
- [ ] Executable rollback and read-only verification are prepared in the change folder.
- [ ] Independent review is complete; substantive corrections were agreed with the author.
- [ ] `change-contract` passes. Static checks do not establish deployment success.

## Deployment gate — coordinator only

For SQL changes: record the verified head SHA, target, deployment time, and sanitized
verification outcome after the approved deployment. Keep backups and raw results private.

- [ ] Preflight, ownership, drift, dependencies, and baselines checked.
- [ ] Exact revision approved, deployed, and verified; affected consumers checked.
- [ ] Receipt identifies the current head SHA; no subsequent conflicting deployment.
- [ ] Head/base rechecked; merge uses a head-SHA guard.

For repository-only changes, state that no Fabric deployment was required.
