#!/usr/bin/env python3
"""ADR-006 machine-enforceable architectural governance gates.

Runs in CI (`spec-parity`) with zero third-party dependencies. Includes both
live repository verification and negative self-tests proving every guard catches
synthetic violations.
"""

from __future__ import annotations

import json
import pathlib
import re
import tempfile
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[1]

FORBIDDEN_CORE_IMPORTS = (
    "SpriteKit",
    "SwiftUI",
    "UIKit",
    "AVFoundation",
    "CoreHaptics",
    "AudioToolbox",
    "QuartzCore",
    "Metal",
    "SceneKit",
    "AppKit",
)

FORBIDDEN_CORE_PATTERNS = (
    (r"\.random\s*\(", "unseeded .random(...)"),
    (r"\bSystemRandomNumberGenerator\b", "SystemRandomNumberGenerator"),
    (r"\barc4random\w*\b", "arc4random"),
    (r"\bdrand48\b", "drand48"),
    (r"\bUUID\s*\(", "UUID() generation"),
    (r"\bProcessInfo\b", "ProcessInfo ambient environment read"),
    (r"\bDispatchQueue\b", "DispatchQueue concurrency"),
    (r"\bTask\.sleep\b", "Task.sleep nondeterministic delay"),
    (r"\bCFAbsoluteTimeGetCurrent\b", "CFAbsoluteTimeGetCurrent wall-clock"),
    (r"\bCACurrentMediaTime\b", "CACurrentMediaTime wall-clock"),
    (r"\bDate\s*\(\s*\)", "Date() ambient wall-clock"),
)

PRESENTATION_TYPES = (
    "HUDLayout",
    "PresentationSnapshot",
    "AudioProjector",
    "VFXProjector",
    "AmbientMotion",
    "ClipCatalog",
    "ClipFrameLibrary",
    "VisualLanguage",
    "ArenaPresentation",
    "RunCard",
    "FeelPassPresenter",
    "TelegraphProjection",
    "CameraHUDProjector",
    "HeatCaptionProjector",
    "QuietApproachProjector",
    "DailyRun",
    "DailyFlavour",
    "GhostRun",
)

DOMAIN_SUBDIRS = (
    "Acceptance",
    "Arena",
    "Camera",
    "Combat",
    "Determinism",
    "Enemies",
    "Events",
    "Exposure",
    "Geometry",
    "Player",
    "World",
)

STALE_SCRIPT_TOKENS = (
    "civic-seam-arena-004",
    "presentation-assets-002",
    "scrimshawlife-ctrl/SS-specs",
)

GLOBAL_SWIFT_LOC_LIMIT = 2000
SIMULATION_FILE_LOC_LIMIT = 750
GAMESCENE_LOC_LIMIT = 1350


def strip_swift_comments_and_strings(source: str) -> str:
    """Strip Swift line/block comments and single/multiline string literals."""
    out: list[str] = []
    i = 0
    n = len(source)
    while i < n:
        if source.startswith("//", i):
            nl = source.find("\n", i + 2)
            if nl == -1:
                break
            out.append("\n")
            i = nl + 1
        elif source.startswith("/*", i):
            end = source.find("*/", i + 2)
            if end == -1:
                break
            out.append("\n" * source.count("\n", i, end + 2))
            i = end + 2
        elif source.startswith('"""', i):
            end = source.find('"""', i + 3)
            if end == -1:
                break
            out.append('""' + ("\n" * source.count("\n", i, end + 3)))
            i = end + 3
        elif source[i] == '"':
            j = i + 1
            while j < n:
                if source[j] == "\\":
                    j += 2
                    continue
                if source[j] == '"':
                    j += 1
                    break
                j += 1
            out.append('""')
            i = j
        else:
            out.append(source[i])
            i += 1
    return "".join(out)


def check_core_purity(root: pathlib.Path) -> list[str]:
    violations: list[str] = []
    core_dir = root / "Sources" / "SurveillanceCore"
    for path in sorted(core_dir.rglob("*.swift")):
        rel = path.relative_to(root)
        cleaned = strip_swift_comments_and_strings(path.read_text(encoding="utf-8"))
        for fw in FORBIDDEN_CORE_IMPORTS:
            if re.search(rf"^\s*import\s+{re.escape(fw)}\b", cleaned, re.MULTILINE):
                violations.append(f"{rel}: forbidden import {fw} in SurveillanceCore")
        for pattern, label in FORBIDDEN_CORE_PATTERNS:
            if re.search(pattern, cleaned):
                violations.append(f"{rel}: forbidden {label} in SurveillanceCore")
    return violations


def check_layer_dag_and_targets(root: pathlib.Path) -> list[str]:
    violations: list[str] = []
    core_dir = root / "Sources" / "SurveillanceCore"
    type_regex = re.compile(r"\b(" + "|".join(re.escape(t) for t in PRESENTATION_TYPES) + r")\b")
    for sub in DOMAIN_SUBDIRS:
        subdir = core_dir / sub
        if not subdir.exists():
            continue
        for path in sorted(subdir.rglob("*.swift")):
            rel = path.relative_to(root)
            cleaned = strip_swift_comments_and_strings(path.read_text(encoding="utf-8"))
            for match in type_regex.finditer(cleaned):
                violations.append(
                    f"{rel}: domain layer '{sub}' references Presentation type '{match.group(1)}'"
                )

    autopilot_dir = root / "Sources" / "SurveillanceAutopilot"
    if autopilot_dir.exists():
        for path in sorted(autopilot_dir.rglob("*.swift")):
            rel = path.relative_to(root)
            cleaned = strip_swift_comments_and_strings(path.read_text(encoding="utf-8"))
            if "@testable" in cleaned:
                violations.append(f"{rel}: @testable import forbidden in library target")

    session_file = root / "App" / "GameSession.swift"
    if not session_file.exists():
        violations.append("App/GameSession.swift: missing extracted session coordinator")
    else:
        cleaned = strip_swift_comments_and_strings(session_file.read_text(encoding="utf-8"))
        for fw in ("SpriteKit", "UIKit", "SwiftUI"):
            if re.search(rf"^\s*import\s+{fw}\b", cleaned, re.MULTILINE):
                violations.append(f"App/GameSession.swift: forbidden UI framework import {fw}")

    project_yml = root / "project.yml"
    if project_yml.exists():
        yml_lines = [
            ln.split("#", 1)[0]
            for ln in project_yml.read_text(encoding="utf-8").splitlines()
        ]
        if any("Tests/" in ln for ln in yml_lines):
            violations.append("project.yml: must not compile files directly from Tests/")
    return violations


def check_version_and_pin_parity(root: pathlib.Path) -> list[str]:
    violations: list[str] = []
    pin_txt = (root / "Sources" / "SurveillanceCore" / "Resources" / "SPEC_PIN.txt").read_text(encoding="utf-8")
    pin_fields: dict[str, str] = {}
    for line in pin_txt.splitlines():
        parts = line.strip().split()
        if parts[:2] == ["SS-specs", "commit"] and len(parts) == 3:
            pin_fields["commit"] = parts[2]
        elif len(parts) == 2:
            pin_fields[parts[0]] = parts[1]

    cv_txt = (root / "Sources" / "SurveillanceCore" / "ContractVersions.swift").read_text(encoding="utf-8")

    def cv_const(name: str) -> str | None:
        m = re.search(rf'static\s+let\s+{re.escape(name)}\s*=\s*"([^"]+)"', cv_txt)
        return m.group(1) if m else None

    cv_map = {
        "commit": cv_const("specificationCommit"),
        "ruleset": cv_const("ruleset"),
        "content": cv_const("content"),
        "arena": cv_const("arena"),
        "replaySchema": cv_const("replaySchema"),
    }
    for key, expected in pin_fields.items():
        if key in cv_map and cv_map[key] != expected:
            violations.append(
                f"ContractVersions.swift mismatch for {key}: {cv_map[key]!r} != SPEC_PIN {expected!r}"
            )

    versions = json.loads(
        (root / "Sources" / "SurveillanceCore" / "Resources" / "contracts" / "versions.json").read_text(
            encoding="utf-8"
        )
    )
    versions_map = {
        "ruleset": versions.get("rulesetVersion"),
        "content": versions.get("contentVersion"),
        "arena": versions.get("arenaVersion"),
        "replaySchema": versions.get("schemaVersion"),
    }
    for key, actual in versions_map.items():
        if pin_fields.get(key) != actual:
            violations.append(f"versions.json mismatch for {key}: {actual!r} != SPEC_PIN {pin_fields.get(key)!r}")

    catalog = json.loads(
        (root / "Sources" / "SurveillanceCore" / "Resources" / "contracts" / "asset-catalog-001.json").read_text(
            encoding="utf-8"
        )
    )
    if catalog.get("specificationCommit") != pin_fields.get("commit"):
        violations.append(
            f"asset-catalog-001.json specificationCommit {catalog.get('specificationCommit')!r} != {pin_fields.get('commit')!r}"
        )

    baseline_md = (root / "SPEC_BASELINE.md").read_text(encoding="utf-8")
    for key in ("commit", "ruleset", "content", "arena", "replaySchema"):
        val = pin_fields.get(key, "")
        if f"`{val}`" not in baseline_md:
            violations.append(f"SPEC_BASELINE.md missing active {key} `{val}`")

    readme_md = (root / "README.md").read_text(encoding="utf-8")
    for key in ("ruleset", "content", "arena", "replaySchema"):
        val = pin_fields.get(key, "")
        if f"`{val}`" not in readme_md:
            violations.append(f"README.md missing active {key} `{val}`")

    scripts_dir = root / "scripts"
    if scripts_dir.exists():
        for script in sorted(scripts_dir.glob("*.py")):
            if script.name.startswith("test_"):
                continue
            text = script.read_text(encoding="utf-8")
            for stale in STALE_SCRIPT_TOKENS:
                if stale in text:
                    violations.append(f"scripts/{script.name}: contains stale hardcoded token '{stale}'")
    return violations


def check_release_hygiene_and_safety(root: pathlib.Path) -> list[str]:
    violations: list[str] = []
    for gated_rel in ("App/BenchmarkReviewArt.swift", "App/WorldRenderer+Benchmark.swift"):
        gated = root / gated_rel
        if not gated.exists():
            violations.append(f"{gated_rel}: expected gated benchmark file missing")
            continue
        lines = [ln.strip() for ln in gated.read_text(encoding="utf-8").splitlines() if ln.strip()]
        if not lines or lines[0] != "#if DEBUG || SS_RENDERER_TEST_SUPPORT" or lines[-1] != "#endif":
            violations.append(
                f"{gated_rel}: must be wrapped top-to-bottom in `#if DEBUG || SS_RENDERER_TEST_SUPPORT ... #endif`"
            )

    strict_no_force_try_dirs = [
        root / "App",
        root / "Sources" / "SurveillanceAutopilot",
        root / "Sources" / "SurveillanceCore" / "World",
    ]
    for directory in strict_no_force_try_dirs:
        if not directory.exists():
            continue
        for path in sorted(directory.rglob("*.swift")):
            rel = path.relative_to(root)
            cleaned = strip_swift_comments_and_strings(path.read_text(encoding="utf-8"))
            if re.search(r"\btry!", cleaned):
                violations.append(f"{rel}: force-try (`try!`) is forbidden")

    app_dir = root / "App"
    if app_dir.exists():
        for path in sorted(app_dir.rglob("*.swift")):
            rel = path.relative_to(root)
            cleaned = strip_swift_comments_and_strings(path.read_text(encoding="utf-8"))
            for line_no, line in enumerate(cleaned.splitlines(), start=1):
                if "addObserver(" in line and "=" not in line:
                    violations.append(f"{rel}:{line_no}: NotificationCenter observer token must be stored")
    return violations


def check_module_size_ceilings(root: pathlib.Path) -> list[str]:
    violations: list[str] = []
    for sub in ("Sources", "App"):
        base = root / sub
        if not base.exists():
            continue
        for path in sorted(base.rglob("*.swift")):
            rel = path.relative_to(root)
            with path.open(encoding="utf-8") as fh:
                loc = sum(1 for _ in fh)
            if loc > GLOBAL_SWIFT_LOC_LIMIT:
                violations.append(f"{rel}: {loc} LOC exceeds global {GLOBAL_SWIFT_LOC_LIMIT} LOC ceiling")
            if path.parent == root / "Sources" / "SurveillanceCore" / "World" and path.name.startswith("Simulation"):
                if loc > SIMULATION_FILE_LOC_LIMIT:
                    violations.append(
                        f"{rel}: {loc} LOC exceeds Simulation slice ceiling ({SIMULATION_FILE_LOC_LIMIT} LOC)"
                    )
            if rel.as_posix() == "App/GameScene.swift" and loc > GAMESCENE_LOC_LIMIT:
                violations.append(f"{rel}: {loc} LOC exceeds GameScene ceiling ({GAMESCENE_LOC_LIMIT} LOC)")
    return violations


class ArchitectureGovernanceTests(unittest.TestCase):
    def test_core_purity(self) -> None:
        self.assertEqual(check_core_purity(ROOT), [])

    def test_layer_dag_and_targets(self) -> None:
        self.assertEqual(check_layer_dag_and_targets(ROOT), [])

    def test_version_and_pin_parity(self) -> None:
        self.assertEqual(check_version_and_pin_parity(ROOT), [])

    def test_release_hygiene_and_safety(self) -> None:
        self.assertEqual(check_release_hygiene_and_safety(ROOT), [])

    def test_module_size_ceilings(self) -> None:
        self.assertEqual(check_module_size_ceilings(ROOT), [])


class NegativeGovernanceDetectionTests(unittest.TestCase):
    """Proves every guard actually fails when its invariant is violated."""

    def _minimal_valid_tree(self, tmp: pathlib.Path) -> None:
        (tmp / "Sources" / "SurveillanceCore" / "World").mkdir(parents=True)
        (tmp / "Sources" / "SurveillanceCore" / "Resources" / "contracts").mkdir(parents=True)
        (tmp / "Sources" / "SurveillanceAutopilot").mkdir(parents=True)
        (tmp / "App").mkdir(parents=True)
        (tmp / "scripts").mkdir(parents=True)

        (tmp / "Sources" / "SurveillanceCore" / "World" / "Simulation.swift").write_text(
            'public struct Simulation { let note = "ProcessInfo in string is ignored" }\n',
            encoding="utf-8",
        )
        (tmp / "Sources" / "SurveillanceAutopilot" / "ProbePilot.swift").write_text(
            "import SurveillanceCore\npublic struct ProbePilot {}\n",
            encoding="utf-8",
        )
        (tmp / "App" / "GameSession.swift").write_text(
            "import Foundation\nimport SurveillanceCore\nfinal class GameSession {}\n",
            encoding="utf-8",
        )
        (tmp / "App" / "GameScene.swift").write_text(
            "import SpriteKit\nfinal class GameScene: SKScene {}\n",
            encoding="utf-8",
        )
        for name in ("BenchmarkReviewArt.swift", "WorldRenderer+Benchmark.swift"):
            (tmp / "App" / name).write_text(
                "#if DEBUG || SS_RENDERER_TEST_SUPPORT\nstruct Stub {}\n#endif\n",
                encoding="utf-8",
            )
        (tmp / "project.yml").write_text("targets:\n  SSRuntime:\n    sources: [App]\n", encoding="utf-8")
        (tmp / "Sources" / "SurveillanceCore" / "Resources" / "SPEC_PIN.txt").write_text(
            "SS-specs commit deadbeef\nruleset ss-rules-015\ncontent civic-seam-content-010\n"
            "arena civic-seam-arena-005\nreplaySchema runtime-kernel-001\n",
            encoding="utf-8",
        )
        (tmp / "Sources" / "SurveillanceCore" / "ContractVersions.swift").write_text(
            'public enum ContractVersions {\n'
            '  public static let specificationCommit = "deadbeef"\n'
            '  public static let ruleset = "ss-rules-015"\n'
            '  public static let content = "civic-seam-content-010"\n'
            '  public static let arena = "civic-seam-arena-005"\n'
            '  public static let replaySchema = "runtime-kernel-001"\n'
            '}\n',
            encoding="utf-8",
        )
        (tmp / "Sources" / "SurveillanceCore" / "Resources" / "contracts" / "versions.json").write_text(
            json.dumps(
                {
                    "schemaVersion": "runtime-kernel-001",
                    "rulesetVersion": "ss-rules-015",
                    "contentVersion": "civic-seam-content-010",
                    "arenaVersion": "civic-seam-arena-005",
                }
            ),
            encoding="utf-8",
        )
        (tmp / "Sources" / "SurveillanceCore" / "Resources" / "contracts" / "asset-catalog-001.json").write_text(
            json.dumps({"specificationCommit": "deadbeef"}),
            encoding="utf-8",
        )
        summary = "`deadbeef` `ss-rules-015` `civic-seam-content-010` `civic-seam-arena-005` `runtime-kernel-001`\n"
        (tmp / "SPEC_BASELINE.md").write_text(summary, encoding="utf-8")
        (tmp / "README.md").write_text(summary, encoding="utf-8")

    def test_synthetic_violations_are_caught(self) -> None:
        with tempfile.TemporaryDirectory() as raw:
            tmp = pathlib.Path(raw)
            self._minimal_valid_tree(tmp)
            self.assertEqual(check_core_purity(tmp), [])
            self.assertEqual(check_layer_dag_and_targets(tmp), [])
            self.assertEqual(check_version_and_pin_parity(tmp), [])
            self.assertEqual(check_release_hygiene_and_safety(tmp), [])
            self.assertEqual(check_module_size_ceilings(tmp), [])

            # 1. Core purity violation
            (tmp / "Sources" / "SurveillanceCore" / "World" / "BadCore.swift").write_text(
                "import SpriteKit\nlet u = UUID()\n",
                encoding="utf-8",
            )
            core_errs = check_core_purity(tmp)
            self.assertEqual(len(core_errs), 2)

            # 2. Upward domain -> presentation reference & GameSession UI import
            (tmp / "Sources" / "SurveillanceCore" / "World" / "BadLayer.swift").write_text(
                "let total = HUDLayout.cameraObjectiveTotal\n",
                encoding="utf-8",
            )
            (tmp / "App" / "GameSession.swift").write_text(
                "import SpriteKit\nfinal class GameSession {}\n",
                encoding="utf-8",
            )
            dag_errs = check_layer_dag_and_targets(tmp)
            self.assertEqual(len(dag_errs), 2)

            # 3. Version drift & stale script token
            (tmp / "README.md").write_text("`ss-rules-014`\n", encoding="utf-8")
            (tmp / "scripts" / "bad_tool.py").write_text('X = "civic-seam-arena-004"\n', encoding="utf-8")
            pin_errs = check_version_and_pin_parity(tmp)
            self.assertGreaterEqual(len(pin_errs), 2)

            # 4. Release hygiene (`BenchmarkReviewArt`, `try!`, leaked observer)
            (tmp / "App" / "BenchmarkReviewArt.swift").write_text("struct Unguarded {}\n", encoding="utf-8")
            (tmp / "App" / "BadApp.swift").write_text(
                "let x = try! foo()\nNotificationCenter.default.addObserver(forName: n, object: nil, queue: nil) { _ in }\n",
                encoding="utf-8",
            )
            rel_errs = check_release_hygiene_and_safety(tmp)
            self.assertEqual(len(rel_errs), 3)

            # 5. File size ceiling violation
            (tmp / "App" / "Giant.swift").write_text("let a = 1\n" * 2005, encoding="utf-8")
            size_errs = check_module_size_ceilings(tmp)
            self.assertEqual(len(size_errs), 1)


if __name__ == "__main__":
    unittest.main()
