# SQL change folders

Every PR that changes SQL outside `changes/` must include a changed deployment folder:
`changes/<YYYY-MM-DD>-<lowercase-hyphenated-slug>/`.

One folder describes one logical deployment; retain applied folders as history.
The author or coordinator supplies these files in the PR before final review:

| File | Required content |
| --- | --- |
| `README.md` | Business intent; exact workspace/database/environment and object list; dependency order; impact and baseline queries; expected verification results; rollback risks; approval requirements. |
| `forward.sql` | The actual deployable SQL, in dependency order, consistent with the canonical definitions. |
| `rollback.sql` | Executable reversal/restoration for the affected objects or data. Explain irreversible effects and required backups in the plan; never substitute a no-op. |
| `verify.sql` | Read-only before/after measurements, grain and business invariants, and checks of the intended change. Put each check in its own `GO` batch: `apply_change` records only the first result set of each batch, and manual runs must execute one batch at a time. State acceptance criteria in the plan. |

### Materialized objects and loaders

If the change affects a table that a notebook, pipeline, or procedure fills, the folder
must also cover that loader:

- Name every writer found and its owner; state if other writers were not ruled out.
- Check whether the loader embeds its own SQL or inserts by position. A positional
  `INSERT ... SELECT` breaks when columns are added, so switch it to an explicit column
  list in a first, schema-compatible step.
- Supply the proposed loader edits (for example `notebook/step1_*.sql`) and an execution
  order that keeps loader and table schema compatible at every step, plus the rollback order.
- Keep checks that need new columns or a refresh out of `verify.sql`, which also runs
  before the change and after rollback. Put them in a separate file (for example
  `verify_post_refresh.sql`) that must pass after the refresh and before merging.

Extra files like these are allowed beside the four required ones.

The GitHub `change-contract` check requires the four files to exist and contain text.
It rejects additions/edits under `.local/`, `before/`, and `runs/`, environment files,
and files ending in `.bak`, `.bacpac`, `.csv`, `.tsv`, `.parquet`, `.xlsx`, `.log`, or
`.jsonl`. It rejects SQL edits without a changed folder. Two repository-only cases are
exempt: exact moves (`git mv` without edits) of root-level legacy SQL into `sql/`, and
deletions of root-level legacy SQL files.
It does **not** detect all confidential content (including data embedded in `.json`,
`.txt`, or `.sql`), parse SQL, prove the rollback works, associate every object with its
folder, or prove a Fabric deployment happened. Reviewers must check those separately.

Before deployment, use the local FabricDev `change_check` and the matching SQL-change
skill. The FabricDev apply tool can create `before/` and `runs/` beneath the folder; those
are ignored and remain private. Never check them in. Verification output alone is not a
pass: the coordinator must evaluate it against the plan's explicit expectations.

Do not add empty template SQL files to a PR to satisfy the check. Keep any template or
scratch material outside executable change folders.
