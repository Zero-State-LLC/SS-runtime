#!/usr/bin/env python3
"""Parallel launcher for rendering the complete 204-frame Player family (4 facings in parallel).

Usage:
  python3 art/player/render_family.py
"""
from __future__ import annotations

import os
import subprocess
import sys
import time
from pathlib import Path

ART_DIR = Path(__file__).resolve().parent
RENDER_SCRIPT = ART_DIR / "render_player.py"
OUT_DIR = ART_DIR / "candidates" / "family"
DEFAULT_BLENDER = Path(os.environ.get("BLENDER_BIN", str(Path.home() / "tools/blender-4.2/blender")))


def main() -> None:
    t0 = time.time()
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    clips_arg = sys.argv[1] if len(sys.argv) > 1 else ""
    procs: list[tuple[str, subprocess.Popen]] = []
    for facing in ("n", "e", "s", "w"):
        cmd = [
            str(DEFAULT_BLENDER),
            "--background",
            "--factory-startup",
            "--python-exit-code",
            "1",
            "--python",
            str(RENDER_SCRIPT),
            "--",
            "--mode",
            "family",
            "--facing",
            facing,
            "--out-dir",
            str(OUT_DIR),
        ]
        if clips_arg:
            cmd.extend(["--clips", clips_arg])
        procs.append((facing, subprocess.Popen(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, text=True)))

    failed: list[str] = []
    for facing, proc in procs:
        _, stderr = proc.communicate()
        if proc.returncode != 0:
            failed.append(f"facing={facing} rc={proc.returncode}:\n{stderr}")

    elapsed = time.time() - t0
    if failed:
        raise SystemExit("\n".join(failed))
    count = len(list(OUT_DIR.glob("actor_player_*@4x.png")))
    print(f"Rendered {count} Player family frames into {OUT_DIR} in {elapsed:.1f}s")


if __name__ == "__main__":
    main()
