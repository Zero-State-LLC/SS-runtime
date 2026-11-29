#!/usr/bin/env python3
"""Build all 5 Standard Enemy Blender masters and render all 520 frames in parallel (4 facing workers each)."""
from __future__ import annotations

import hashlib
import json
import os
import subprocess
import sys
import time
from pathlib import Path

ENEMIES_DIR = Path(__file__).resolve().parent
BUILD_SCRIPT = ENEMIES_DIR / "build_enemy_master.py"
RENDER_SCRIPT = ENEMIES_DIR / "render_enemy.py"
DEFAULT_BLENDER = Path(os.environ.get("BLENDER_BIN", str(Path.home() / "tools/blender-4.2/blender")))

MESHY_TASKS: dict[str, str] = {
    "autonomousInformant": "01a225b5-77b2-7661-b7b1-f7df545efed6",
    "cableCarCorrelator": "01a225b5-8ceb-715c-8f88-6e21976833a5",
    "fogAnalyticsCloud": "01a225b5-a46f-7582-829c-48d72e0fa88a",
    "sutroSignalWitch": "01a225b5-f727-740b-9eb6-6c4759260ee4",
    "victorianVendor": "01a225b6-0ec7-7423-aa4b-184af6946b90",
}


def sha256_file(p: Path) -> str:
    return hashlib.sha256(p.read_bytes()).hexdigest()


def build_and_render_actor(actor: str) -> None:
    t0 = time.time()
    subprocess.run(
        [str(DEFAULT_BLENDER), "--background", "--factory-startup", "--python-exit-code", "1",
         "--python", str(BUILD_SCRIPT), "--", "--actor", actor],
        check=True, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE,
    )
    blend1 = ENEMIES_DIR / actor / f"{actor}_master.blend1"
    if blend1.exists():
        blend1.unlink()

    out_dir = ENEMIES_DIR / actor / "candidates" / "family"
    out_dir.mkdir(parents=True, exist_ok=True)
    procs = []
    for facing in ("n", "e", "s", "w"):
        cmd = [
            str(DEFAULT_BLENDER), "--background", "--factory-startup", "--python-exit-code", "1",
            "--python", str(RENDER_SCRIPT), "--", "--actor", actor, "--facing", facing, "--out-dir", str(out_dir),
        ]
        procs.append((facing, subprocess.Popen(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, text=True)))
    for facing, proc in procs:
        _, err = proc.communicate()
        if proc.returncode != 0:
            raise SystemExit(f"{actor} facing={facing} failed:\n{err}")

    blend = ENEMIES_DIR / actor / f"{actor}_master.blend"
    glb = ENEMIES_DIR / actor / "sources" / f"meshy_{actor}.glb"
    turn = ENEMIES_DIR / actor / "sources" / f"{actor}_turnaround.jpg"
    count = len(list(out_dir.glob(f"actor_{actor}_*@4x.png")))
    prov = {
        "schemaVersion": "asset-provenance-001",
        "decisionId": "D-131",
        "actor": actor,
        "creator": "Zero State LLC (owner-directed Blender 4.2.5 LTS + Meshy 7 candidate pipeline)",
        "creationDate": "2026-11-29",
        "tool": "Blender",
        "toolVersion": "4.2.5 LTS (27be13ad2d5a)",
        "meshyTaskId": MESHY_TASKS[actor],
        "meshyModel": "meshy-7 (multi_image_to_3d, quad, textured, 30 credits)",
        "license": "Owned original work product, Zero State LLC (Meshy commercial license + Blender GPL-free output)",
        "commercialUseBasis": "Commercial-use licensed paid Meshy generation rigged, shaded, and rendered in Blender 4.2.5 LTS",
        "prohibitedReferenceConfirmed": True,
        "turnaroundReferenceFile": f"art/enemies/{actor}/sources/{actor}_turnaround.jpg",
        "turnaroundReferenceSha256": sha256_file(turn),
        "meshyCandidateGlbFile": f"art/enemies/{actor}/sources/meshy_{actor}.glb",
        "meshyCandidateGlbSha256": sha256_file(glb),
        "sourceMasterFile": f"art/enemies/{actor}/{actor}_master.blend",
        "sourceMasterSha256": sha256_file(blend),
        "familyFrameCount": count,
        "familyStatus": "CANDIDATE_AWAITING_OWNER_FAMILY_SIGNOFF",
    }
    (ENEMIES_DIR / actor / "provenance.json").write_text(json.dumps(prov, indent=2) + "\n", encoding="utf-8")
    print(f"[{actor}] built master + rendered {count} frames in {time.time() - t0:.1f}s")


def main() -> None:
    targets = sys.argv[1:] if len(sys.argv) > 1 else list(MESHY_TASKS.keys())
    for actor in targets:
        build_and_render_actor(actor)


if __name__ == "__main__":
    main()
