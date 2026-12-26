"""Unit tests for Milestone 5 packaging metadata (pyproject.toml, requirements.txt) and docs."""

from __future__ import annotations

import re
import tomllib
import unittest
from pathlib import Path

import jarvis

_REPO_ROOT = Path(__file__).resolve().parent.parent.parent


class TestPackagingAndDocs(unittest.TestCase):
    def test_pyproject_matches_package_and_requirements(self) -> None:
        pyproject_path = _REPO_ROOT / "pyproject.toml"
        req_path = _REPO_ROOT / "jarvis" / "requirements.txt"

        self.assertTrue(pyproject_path.is_file())
        self.assertTrue(req_path.is_file())

        data = tomllib.loads(pyproject_path.read_text(encoding="utf-8"))
        project = data["project"]
        self.assertEqual(project["name"], "jarvis-assistant")
        self.assertEqual(project["version"], jarvis.__version__)
        self.assertTrue(bool(jarvis.__codename__))
        self.assertEqual(project["scripts"]["jarvis"], "jarvis.__main__:main")

        pkg_find = data["tool"]["setuptools"]["packages"]["find"]
        self.assertIn("jarvis*", pkg_find["include"])
        self.assertIn("jarvis.tests*", pkg_find["exclude"])

        req_lines = [
            line.strip()
            for line in req_path.read_text(encoding="utf-8").splitlines()
            if line.strip() and not line.strip().startswith("#")
        ]
        self.assertEqual(set(project["dependencies"]), set(req_lines))

    def test_docs_exist_cover_all_forms_and_have_no_stale_root_paths(self) -> None:
        root_readme = _REPO_ROOT / "README.md"
        inventory = _REPO_ROOT / "INTEGRATION_INVENTORY.md"
        jarvis_readme = _REPO_ROOT / "jarvis" / "README.md"
        ios_readme = _REPO_ROOT / "jarvis-ios" / "README.md"

        for doc in (root_readme, inventory, jarvis_readme, ios_readme):
            with self.subTest(doc=doc.name):
                self.assertTrue(doc.is_file(), f"Missing doc: {doc}")
                text = doc.read_text(encoding="utf-8")
                self.assertGreater(len(text), 400)
                # Ensure no stale `Assistant/jarvis` path outside `Apps/Assistant/jarvis`
                stale = re.findall(r"(?<!Apps/)Assistant/jarvis", text)
                self.assertEqual(stale, [], msg=f"Stale root path typo in {doc}: {stale}")

        root_text = root_readme.read_text(encoding="utf-8")
        for needle in (
            "Form A",
            "Form B",
            "Form C",
            "Form D",
            "Form E",
            "JARVIS_HOME",
            "jarvis.web.app",
            "jarvis.daemon",
            "jarvis.desktop",
            "jarvis-ios",
        ):
            self.assertIn(needle, root_text)

        inv_text = inventory.read_text(encoding="utf-8")
        for source in ("OpenJarvis", "OpenUltron", "Apps/Assistant"):
            self.assertIn(source, inv_text)


if __name__ == "__main__":
    unittest.main()
