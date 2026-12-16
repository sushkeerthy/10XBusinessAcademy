# 10X Business Academy SQL

Repository: https://github.com/sushkeerthy/10XBusinessAcademy

Sushmitha proposes SQL changes in pull requests. The deployment coordinator reviews,
implements the approved revision in Fabric, verifies it, and only then merges the PR.
A merged SQL PR acknowledges a completed, verified deployment; it does not trigger one.

## Layout

- `sql/views/`: canonical definitions. Use `<schema>.<object>.sql`. Other object types use
  `sql/tables/`, `sql/procedures/`, or `sql/functions/`. The coaching summary computation
  is `sql/views/ba_reporting.vwBACoachingClientSummary_logic.sql`.
- `changes/<YYYY-MM-DD>-<slug>/`: one logical deployment, containing `README.md`,
  `forward.sql`, `rollback.sql`, and `verify.sql`.
- `tools/check_changes.py`: static change-contract checks; no database connection.
- `tests/`: isolated tests for those checks.
- `.local/`: ignored, local-only deployment evidence and backups.

Root-level SQL files are legacy copies and **not authoritative**. Do not execute or edit
them: several are alternative versions of the same view, and `vwBACoachingClientSummary*.sql`
predate the live design, where `ba_reporting.vwBACoachingClientSummary` is a `SELECT *`
wrapper over the materialized `ba_reporting.BACoachingClientSummary` table. To adopt one,
compare it with the live definition and agree on it with Sushmitha, then move it into
`sql/` with an exact rename (`git mv`, no edits) in its own PR; exact moves and deletions of
root copies need no change folder. Use Git history, not new `_vN` or `_fix` files, for
subsequent versions.

## Working agreement

See [CONTRIBUTING.md](CONTRIBUTING.md) for author responsibilities, deployment gates,
verification evidence, and the owner configuration checklist. Agent boundaries are in
[AGENTS.md](AGENTS.md). Change-folder requirements are in [changes/README.md](changes/README.md).

## Local checks

Python 3.10 or newer; no third-party packages or Azure sign-in required:

```sh
python3 tools/check_changes.py --base origin/main
python3 -m unittest discover -s tests -v
```

The local check compares against the point where your branch left `--base`, so a branch
that is behind `main` is not blamed for newer commits on `main`. GitHub runs these checks
on every PR to `main`. They validate the repository contract, not T-SQL compilation, SQL
safety, business correctness, or a successful Fabric deployment.

## Confidentiality

The repository was public when this workflow was proposed. Until the owner changes its
visibility, treat everything committed or posted to GitHub as public. Never publish live
customer/employee data, financial results, credentials, full run logs, or database backups.
Git ignores are convenience, not a security boundary. Keep confidential evidence in
approved local or private storage and post only a sanitized verification summary.
