"""Validate repository change folders without connecting to a database."""

import argparse
from datetime import date
import os
from pathlib import Path, PurePosixPath
import re
import subprocess


REQUIRED_FILES = ("README.md", "forward.sql", "rollback.sql", "verify.sql")
FOLDER_NAME = re.compile(r"[0-9]{4}-[0-9]{2}-[0-9]{2}-[a-z0-9]+(?:-[a-z0-9]+)*")
PRIVATE_SUFFIXES = {".bak", ".bacpac", ".csv", ".tsv", ".parquet", ".xlsx", ".log", ".jsonl"}


def changed_paths(root: Path, base: str) -> tuple[set[str], set[str]]:
    """Return (changed paths, repository-only SQL paths) relative to where HEAD left `base`.

    Diffing against the merge-base keeps a branch that is behind `base` from reporting
    the newer commits on `base` as its own changes. Exact moves (100% similarity) of
    root-level legacy SQL into `sql/` and deletions of root-level legacy SQL cannot change
    Fabric, so they are reported as repository-only and need no deployment folder.
    """
    merge_base = subprocess.check_output(["git", "merge-base", base, "HEAD"], cwd=root, text=True).strip()
    paths, repository_only = set(), set()
    fields = subprocess.check_output(
        ["git", "diff", "--name-status", "-M100%", "-z", merge_base, "--"], cwd=root
    ).split(b"\0")
    index = 0
    while index < len(fields) and fields[index]:
        status = os.fsdecode(fields[index])
        count = 2 if status[0] in "RC" else 1
        names = [os.fsdecode(name) for name in fields[index + 1:index + 1 + count]]
        index += 1 + count
        paths.update(names)
        if (status == "R100" and len(PurePosixPath(names[0]).parts) == 1
                and PurePosixPath(names[1]).parts[0] == "sql"):
            repository_only.update(names)
        elif status == "D" and len(PurePosixPath(names[0]).parts) == 1:
            repository_only.add(names[0])
    output = subprocess.check_output(["git", "ls-files", "--others", "--exclude-standard", "-z"], cwd=root)
    paths.update(os.fsdecode(path) for path in output.split(b"\0") if path)
    return paths, repository_only


def validate(root: Path, paths: set[str], repository_only: frozenset[str] | set[str] = frozenset()) -> list[str]:
    errors = []
    folders = set()
    object_sql = []
    for relative in sorted(paths):
        path = PurePosixPath(relative)
        if (
            {".local", "before", "runs"}.intersection(path.parts)
            or path.name == ".env"
            or path.name.startswith(".env.")
            or path.suffix.lower() in PRIVATE_SUFFIXES
        ) and (root / relative).exists():
            errors.append(f"{relative}: deployment evidence/data/credentials must stay private")
        if path.parts[0] == "changes":
            if len(path.parts) >= 3:
                folders.add(path.parts[1])
            elif path.suffix.lower() == ".sql":
                errors.append(f"{relative}: put executable SQL in a dated change folder")
        elif path.suffix.lower() == ".sql" and relative not in repository_only:
            object_sql.append(relative)

    if object_sql and not folders:
        errors.append("SQL edits/removals require a changed deployment folder: " + ", ".join(object_sql))
    for folder in sorted(folders):
        if not FOLDER_NAME.fullmatch(folder):
            errors.append(f"changes/{folder}: expected YYYY-MM-DD-lowercase-slug")
        else:
            try:
                date.fromisoformat(folder[:10])
            except ValueError:
                errors.append(f"changes/{folder}: invalid calendar date in YYYY-MM-DD prefix")
        for filename in REQUIRED_FILES:
            path = root / "changes" / folder / filename
            if not path.is_file():
                errors.append(f"changes/{folder}/{filename}: required file missing")
            elif not path.read_text(encoding="utf-8").strip():
                errors.append(f"changes/{folder}/{filename}: required file is empty")
    return errors


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--base", required=True, help="Git base ref or SHA to compare with")
    args = parser.parse_args()
    root = Path(__file__).resolve().parents[1]
    errors = validate(root, *changed_paths(root, args.base))
    if errors:
        for error in errors:
            print(f"ERROR: {error}")
        return 1
    print("PASS: change-folder contract (static only; no SQL or Fabric deployment verified)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
