"""Consumer-visible failures in the static change-folder contract."""

from pathlib import Path
import tempfile
import unittest

from tools.check_changes import REQUIRED_FILES, validate


class ChangeContractTests(unittest.TestCase):
    def setUp(self):
        self.directory = tempfile.TemporaryDirectory()
        self.addCleanup(self.directory.cleanup)
        self.root = Path(self.directory.name)
        self.folder = "changes/2026-12-10-update-coaching-view"

    def write(self, relative, text):
        path = self.root / relative
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding="utf-8")

    def complete_folder(self):
        contents = {
            "README.md": "Update coaching view; restore prior definition on failure.",
            "forward.sql": "CREATE OR ALTER VIEW ba_reporting.vwExample AS SELECT 2 AS n;",
            "rollback.sql": "CREATE OR ALTER VIEW ba_reporting.vwExample AS SELECT 1 AS n;",
            "verify.sql": "SELECT n FROM ba_reporting.vwExample;",
        }
        for filename, text in contents.items():
            self.write(f"{self.folder}/{filename}", text)

    def test_complete_sql_change_passes(self):
        self.complete_folder()
        self.assertEqual(validate(self.root, {
            "sql/views/ba_reporting.vwExample.sql", f"{self.folder}/forward.sql"
        }), [])

    def test_repository_only_change_needs_no_deployment(self):
        self.assertEqual(validate(self.root, {"README.md", ".github/CODEOWNERS"}), [])

    def test_sql_change_without_folder_fails(self):
        self.assertEqual(validate(self.root, {"vwExample.sql"}), [
            "SQL edits/removals require a changed deployment folder: vwExample.sql"
        ])

    def test_removed_object_still_requires_deployment_folder(self):
        self.assertEqual(validate(self.root, {"sql/views/ba_reporting.vwOld.sql"}), [
            "SQL edits/removals require a changed deployment folder: sql/views/ba_reporting.vwOld.sql"
        ])

    def test_missing_required_files_fail_individually(self):
        for filename in REQUIRED_FILES:
            with self.subTest(filename=filename):
                self.complete_folder()
                (self.root / self.folder / filename).unlink()
                self.assertEqual(validate(self.root, {f"{self.folder}/forward.sql"}), [
                    f"{self.folder}/{filename}: required file missing"
                ])

    def test_blank_required_files_fail_individually(self):
        for filename in REQUIRED_FILES:
            with self.subTest(filename=filename):
                self.complete_folder()
                self.write(f"{self.folder}/{filename}", " \n\t")
                self.assertEqual(validate(self.root, {f"{self.folder}/forward.sql"}), [
                    f"{self.folder}/{filename}: required file is empty"
                ])

    def test_unchanged_folder_cannot_cover_new_sql(self):
        self.complete_folder()
        self.assertEqual(validate(self.root, {"vwExample.sql"}), [
            "SQL edits/removals require a changed deployment folder: vwExample.sql"
        ])

    def test_invalid_folder_name_fails(self):
        self.folder = "changes/new-view"
        self.complete_folder()
        self.assertEqual(validate(self.root, {f"{self.folder}/forward.sql"}), [
            "changes/new-view: expected YYYY-MM-DD-lowercase-slug"
        ])

    def test_impossible_calendar_dates_fail(self):
        for prefix in ("2026-13-40", "2026-02-29", "2026-04-31"):
            with self.subTest(prefix=prefix):
                self.folder = f"changes/{prefix}-update-view"
                self.complete_folder()
                self.assertEqual(validate(self.root, {f"{self.folder}/forward.sql"}), [
                    f"{self.folder}: invalid calendar date in YYYY-MM-DD prefix"
                ])

    def test_valid_leap_day_passes(self):
        self.folder = "changes/2028-02-29-update-view"
        self.complete_folder()
        self.assertEqual(validate(self.root, {f"{self.folder}/forward.sql"}), [])

    def test_loose_migration_sql_fails(self):
        self.assertEqual(validate(self.root, {"changes/forward.sql"}), [
            "changes/forward.sql: put executable SQL in a dated change folder"
        ])

    def test_private_artifacts_fail_even_if_force_added(self):
        for relative in (".local/receipt.txt", "changes/x/before/view.sql", "changes/x/runs/output.json",
                         ".env.production", "customers.CSV", "backup.bak", "database.bacpac",
                         "run.log", "query-results.jsonl"):
            with self.subTest(relative=relative):
                self.write(relative, "confidential fixture")
                self.assertIn(
                    f"{relative}: deployment evidence/data/credentials must stay private",
                    validate(self.root, {relative}),
                )

    def test_removing_private_artifact_is_allowed(self):
        self.assertEqual(validate(self.root, {"customers.csv"}), [])


if __name__ == "__main__":
    unittest.main()
