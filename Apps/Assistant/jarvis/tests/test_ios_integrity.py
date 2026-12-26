"""Integrity & static verification tests for the jarvis-ios Xcode project."""

from __future__ import annotations

import plistlib
import re
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

_REPO_ROOT = Path(__file__).resolve().parent.parent.parent
_IOS_ROOT = _REPO_ROOT / "jarvis-ios"
_IOS_SRC = _IOS_ROOT / "JARVIS"
_PBXPROJ = _IOS_ROOT / "JARVIS.xcodeproj" / "project.pbxproj"
_INFO_PLIST = _IOS_SRC / "Resources" / "Info.plist"


class TestIOSIntegrity(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.swift_files = sorted(_IOS_SRC.rglob("*.swift"))

    def test_swift_files_exist(self) -> None:
        names = {p.name for p in self.swift_files}
        for required in (
            "JARVISApp.swift",
            "JarvisEngine.swift",
            "SafetyGuard.swift",
            "CompanionLinkService.swift",
            "RoutineScheduler.swift",
            "SkillCatalog.swift",
            "FilesWorkspaceView.swift",
            "OperationsHubView.swift",
            "ContextDossierView.swift",
        ):
            self.assertIn(required, names)

    def test_swiftc_parse_all_files(self) -> None:
        swiftc = shutil.which("swiftc")
        if not swiftc:
            self.skipTest("swiftc not installed")
        cmd = [swiftc, "-parse", *[str(p) for p in self.swift_files]]
        proc = subprocess.run(cmd, capture_output=True, text=True, timeout=60)
        self.assertEqual(
            proc.returncode,
            0,
            msg=f"swiftc -parse failed:\n{proc.stderr}\n{proc.stdout}",
        )

    def test_swiftc_typecheck_iphonesimulator(self) -> None:
        swiftc = shutil.which("swiftc")
        xcrun = shutil.which("xcrun")
        if not swiftc or not xcrun:
            self.skipTest("swiftc/xcrun not installed")

        sdk_proc = subprocess.run(
            [xcrun, "--sdk", "iphonesimulator", "--show-sdk-path"],
            capture_output=True,
            text=True,
            timeout=15,
        )
        if sdk_proc.returncode != 0 or not sdk_proc.stdout.strip():
            self.skipTest("iphonesimulator SDK not available")
        sdk_path = sdk_proc.stdout.strip()

        cache_dir = Path(tempfile.gettempdir()) / "jarvis_ios_swift_modcache"
        cache_dir.mkdir(parents=True, exist_ok=True)
        cmd = [
            swiftc,
            "-typecheck",
            "-sdk",
            sdk_path,
            "-target",
            "arm64-apple-ios18.0-simulator",
            "-Xfrontend",
            "-disable-sandbox",
            "-module-cache-path",
            str(cache_dir),
            *[str(p) for p in self.swift_files],
        ]
        proc = subprocess.run(cmd, capture_output=True, text=True, timeout=360)
        self.assertEqual(
            proc.returncode,
            0,
            msg=f"swiftc -typecheck failed:\n{proc.stderr}\n{proc.stdout}",
        )

    def test_pbxproj_references_and_unique_ids(self) -> None:
        text = _PBXPROJ.read_text(encoding="utf-8")

        # 1. Check zero duplicate 24-char hex object definitions
        object_ids = re.findall(r"^\t\t([0-9A-F]{24})\s*/\*[^*]+\*/\s*=\s*\{", text, re.M)
        self.assertGreater(len(object_ids), 20)
        duplicates = {oid for oid in object_ids if object_ids.count(oid) > 1}
        self.assertEqual(duplicates, set(), msg=f"Duplicate pbxproj object IDs: {duplicates}")

        # 2. Extract PBXFileReference and PBXSourcesBuildPhase sections
        file_ref_match = re.search(
            r"/\* Begin PBXFileReference section \*/(.*?)/\* End PBXFileReference section \*/",
            text,
            re.S,
        )
        sources_match = re.search(
            r"/\* Begin PBXSourcesBuildPhase section \*/(.*?)/\* End PBXSourcesBuildPhase section \*/",
            text,
            re.S,
        )
        self.assertIsNotNone(file_ref_match)
        self.assertIsNotNone(sources_match)
        assert file_ref_match is not None and sources_match is not None

        file_ref_section = file_ref_match.group(1)
        sources_section = sources_match.group(1)

        ref_names = set(re.findall(r"path\s*=\s*\"?([A-Za-z0-9_.-]+\.swift)\"?;", file_ref_section))
        source_names = set(re.findall(r"/\*\s*([A-Za-z0-9_.-]+\.swift)\s+in Sources\s*\*/", sources_section))

        disk_names = {p.name for p in self.swift_files}
        self.assertEqual(
            disk_names - ref_names,
            set(),
            msg=f"Swift files missing from PBXFileReference: {disk_names - ref_names}",
        )
        self.assertEqual(
            disk_names - source_names,
            set(),
            msg=f"Swift files missing from PBXSourcesBuildPhase: {disk_names - source_names}",
        )

    def test_info_plist_ats_and_ios_contracts(self) -> None:
        with open(_INFO_PLIST, "rb") as f:
            plist = plistlib.load(f)

        ats = plist.get("NSAppTransportSecurity", {})
        self.assertTrue(ats.get("NSAllowsLocalNetworking"))
        self.assertFalse(ats.get("NSAllowsArbitraryLoads", False))

        companion = (_IOS_SRC / "Core" / "CompanionLinkService.swift").read_text(encoding="utf-8")
        self.assertIn("X-Jarvis-Phone", companion)
        self.assertIn(".ts.net", companion)
        self.assertIn("0x6440_0000", companion)
        self.assertIn("tailscale serve", companion)

        safety = (_IOS_SRC / "Core" / "SafetyGuard.swift").read_text(encoding="utf-8")
        self.assertIn("safety_audit.json", safety)
        self.assertIn("isLuhnValid", safety)
        self.assertIn("pendingConfirmation", safety)

        routines = (_IOS_SRC / "Core" / "RoutineScheduler.swift").read_text(encoding="utf-8")
        self.assertIn("routines.json", routines)
        self.assertIn("RoutineTool", routines)

        skills = (_IOS_SRC / "Core" / "SkillCatalog.swift").read_text(encoding="utf-8")
        self.assertIn("SKILL.md", skills)
        self.assertIn("findCyclicSkillNames", skills)
        self.assertIn("scanForPromptInjection", skills)

        engine = (_IOS_SRC / "Core" / "JarvisEngine.swift").read_text(encoding="utf-8")
        for symbol in ("SafetyGuard", "CompanionLinkService", "RoutineScheduler", "SkillCatalog"):
            self.assertIn(symbol, engine)


if __name__ == "__main__":
    unittest.main()
