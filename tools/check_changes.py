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


def changed_paths(root: Path, base: str) -> set[str]:
    paths = set()
    for command in (
        ["git", "diff", "--name-only", "--no-renames", "-z", base, "--"],
        ["git", "ls-files", "--others", "--exclude-standard", "-z"],
    ):
        output = subprocess.check_output(command, cwd=root)
        paths.update(os.fsdecode(path) for path in output.split(b"\0") if path)
    return paths


def validate(root: Path, paths: set[str]) -> list[str]:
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
        elif path.suffix.lower() == ".sql":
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
    errors = validate(root, changed_paths(root, args.base))
    if errors:
        for error in errors:
            print(f"ERROR: {error}")
        return 1
    print("PASS: change-folder contract (static only; no SQL or Fabric deployment verified)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
