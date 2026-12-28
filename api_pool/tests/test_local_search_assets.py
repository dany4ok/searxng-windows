"""Regression tests for the local search fixes (keyless engine pool, fast start assets)."""

import importlib.util
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]


def load_install_locked():
    spec = importlib.util.spec_from_file_location(
        "install_locked_local_test", REPO_ROOT / "scripts" / "install_locked.py"
    )
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


class TestLocalSearchFixes(unittest.TestCase):
    def setUp(self):
        self.il = load_install_locked()

    def test_cmd_helpers_and_patch_are_shipped(self):
        self.assertTrue(self.il.allowed_entry("scripts/fast-start.cmd"))
        shipped = {f.as_posix() for f in self.il.ship_files(REPO_ROOT)}
        self.assertIn("scripts/fast-start.cmd", shipped)
        self.assertIn("patches/version_frozen.py", shipped)

    def test_settings_template_enables_working_keyless_engine(self):
        text = (REPO_ROOT / "config" / "settings.example.yml").read_text(encoding="utf-8")
        lines = [line.strip() for line in text.split("engines:", 1)[1].splitlines() if line.strip()]

        def state(name):
            index = lines.index(f"- name: {name}")
            for line in lines[index + 1:index + 4]:
                if line.startswith("disabled:"):
                    return line.split(":", 1)[1].strip()
            return None

        self.assertEqual(state("duckduckgo"), "false")
        self.assertEqual(state("bing"), "true")
        self.assertEqual(state("brave"), "true")
        self.assertEqual(state("google cse"), "true")
        self.assertEqual(state("360search"), "false")

    def test_search_ps1_has_expected_guards(self):
        text = (REPO_ROOT / "scripts" / "search.ps1").read_text(encoding="utf-8")
        for token in ("Global\\SearxngFastStart", "Protect-Logs", "Test-ManagedStart", "BeginConnect"):
            self.assertIn(token, text)

    def test_patch_installs_frozen_version(self):
        text = (REPO_ROOT / "scripts" / "apply-windows-patch.ps1").read_text(encoding="utf-8")
        self.assertIn("patches\\version_frozen.py", text)
        self.assertTrue((REPO_ROOT / "patches" / "version_frozen.py").is_file())


if __name__ == "__main__":
    unittest.main()
