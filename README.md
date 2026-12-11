# 10X Business Academy SQL

Repository: https://github.com/sushkeerthy/10XBusinessAcademy

Sushmitha proposes SQL changes in pull requests. The deployment coordinator reviews,
implements the approved revision in Fabric, verifies it, and only then merges the PR.
A merged SQL PR acknowledges a completed, verified deployment; it does not trigger one.

## Layout

- `sql/views/`: canonical definitions for new views. Use `<schema>.<object>.sql`.
  Other new object types use `sql/tables/`, `sql/procedures/`, or `sql/functions/`.
- `changes/<YYYY-MM-DD>-<slug>/`: one logical deployment, containing `README.md`,
  `forward.sql`, `rollback.sql`, and `verify.sql`.
- `tools/check_changes.py`: static change-contract checks; no database connection.
- `tests/`: isolated tests for those checks.
- `.local/`: ignored, local-only deployment evidence and backups.

Existing root-level SQL files remain at their current paths during adoption so PR #1
can be reviewed without a competing rename. Do not execute every root SQL file:
several are alternative versions of the same view. Select the authoritative definition
with Sushmitha and compare it to Fabric before a separate, reviewed move into `sql/`.
Use Git history, not new `_vN` or `_fix` files, for subsequent versions.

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

GitHub runs these checks on every PR to `main`. They validate the repository contract,
not T-SQL compilation, SQL safety, business correctness, or a successful Fabric deployment.

## Confidentiality

The repository was public when this workflow was proposed. Until the owner changes its
visibility, treat everything committed or posted to GitHub as public. Never publish live
customer/employee data, financial results, credentials, full run logs, or database backups.
Git ignores are convenience, not a security boundary. Keep confidential evidence in
approved local or private storage and post only a sanitized verification summary.
