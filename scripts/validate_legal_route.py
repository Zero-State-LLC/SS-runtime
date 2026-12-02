#!/usr/bin/env python3
"""Validate legal-route packet metadata, file identities and PNG headers.

Does not rerun Swift simulation, decode PNG pixels or certify visual acceptance.
Usage: python3 scripts/validate_legal_route.py <packet-root>
"""
import argparse
import hashlib
import json
from pathlib import Path
import re
import struct
import sys

MILESTONES = {
    "tutorial", "combat", "dense-encounter", "camera-field", "camera-destruction",
    "network-blackout", "enemy-attack", "vendor-mine", "elite-pursuit",
    "authority-court", "boss-combat", "extraction", "success", "failure",
}
PROFILES = {"competent", "loud", "firstRun"}
DAILY_SEED = 9972847794717746389
VARIANTS = {"native-704x326", "half-352x163", "grayscale-704x326", "deuteranopia-704x326"}
SPECIFICATION = "ec9b35e3b8c9f8a7e61ae42a9c8351850a345589"


class ValidationError(ValueError):
    """Evidence is missing, malformed or inconsistent."""


def require(condition, message):
    if not condition:
        raise ValidationError(message)


def text(value):
    require(isinstance(value, str) and bool(value.strip()), "expected nonempty string")
    return value


def integer(value, low=0, high=2**64 - 1):
    require(type(value) is int and low <= value <= high, "integer outside allowed range")
    return value


def digest(value):
    require(isinstance(value, str) and re.fullmatch(r"[0-9a-f]{64}", value), "invalid digest")
    return value


def strings(value, unique=False):
    require(isinstance(value, list), "expected string list")
    for item in value:
        text(item)
    require(not unique or len(set(value)) == len(value), "duplicate string")
    return value


def local_file(base, name):
    text(name)
    require(name not in {".", ".."} and not any(c in name for c in "/\\:\x00"),
            "unsafe relative leaf filename")
    path = base / name
    require(not path.is_symlink(), "symlink rejected")
    require(path.is_file() and path.stat().st_size > 0, f"missing or empty file: {name}")
    return path


def load_json(path):
    def pairs(items):
        result = {}
        for key, value in items:
            require(key not in result, f"duplicate JSON key: {key}")
            result[key] = value
        return result

    def reject_constant(value):
        raise ValidationError(f"nonfinite JSON constant: {value}")

    try:
        return json.loads(path.read_text(encoding="utf-8"), object_pairs_hook=pairs,
                          parse_constant=reject_constant)
    except (UnicodeError, json.JSONDecodeError) as error:
        raise ValidationError(f"invalid JSON: {error}") from error


def sha256(path):
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(65536), b""):
            digest.update(chunk)
    return digest.hexdigest()


def validate_png_header(path, dimensions):
    with path.open("rb") as stream:
        header = stream.read(33)
    require(len(header) == 33 and header[:8] == b"\x89PNG\r\n\x1a\n", "invalid PNG header")
    require(header[8:16] == b"\x00\x00\x00\x0dIHDR", "invalid PNG IHDR")
    require(struct.unpack(">II", header[16:24]) == dimensions, "PNG dimensions disagree with backingPixels")


def validate_replay(path, run):
    replay = load_json(path)
    require(isinstance(replay, dict), "replay must be object")
    require(set(replay) == {"schemaVersion", "rulesetVersion", "contentVersion", "arenaVersion",
                            "seed", "commands", "expectedFinalDigest"}, "replay keys mismatch")
    for key, expected in {"schemaVersion": "runtime-kernel-001", "rulesetVersion": "ss-rules-015",
                          "contentVersion": "civic-seam-content-010", "arenaVersion": "civic-seam-arena-005"}.items():
        require(replay[key] == expected, f"unknown replay {key}")
    require(integer(replay["seed"]) == run["seed"], "replay seed differs from manifest seed")
    require(digest(replay["expectedFinalDigest"]) == run["digest"], "expectedFinalDigest differs from run digest")
    commands = replay["commands"]
    require(isinstance(commands, list) and len(commands) == run["tick"], "incomplete replay tick log")
    for tick, command in enumerate(commands, 1):
        require(isinstance(command, dict), "command must be object")
        require(integer(command["tick"], 1, run["tick"]) == tick, "command ticks not sequential")
        integer(command["moveX"], -32767, 32767)
        integer(command["moveY"], -32767, 32767)
        require(type(command["dodgePressed"]) is bool, "dodgePressed must be boolean")
        if "upgradeChoiceIndex" in command:
            integer(command["upgradeChoiceIndex"], 0, 2)


def validate_manifest(packet_root):
    root = Path(packet_root).resolve()
    manifest_path = local_file(root, "legal-route-manifest.json")
    manifest = load_json(manifest_path)
    require(isinstance(manifest, dict), "manifest must be object")
    require(set(manifest) == {"schemaVersion", "status", "specificationCommit", "scope",
                              "missingMilestones", "runs"}, "manifest keys mismatch")
    require(manifest["schemaVersion"] == "legal-route-plates-001", "unknown manifest schema")
    require(manifest["status"] == "CAPTURED_AWAITING_VISIBILITY_AND_OWNER_REVIEW", "invalid status")
    require(manifest["specificationCommit"] == SPECIFICATION, "unrecognized specification pin")
    text(manifest["scope"])
    runs = manifest["runs"]
    require(isinstance(runs, list) and len(runs) == 3, "exactly three runs required")
    profiles, all_captured = set(), set()
    image_hashes, replay_hashes = {}, {}
    for run in runs:
        require(isinstance(run, dict), "run must be object")
        profile = text(run["profile"])
        require(profile in PROFILES and profile not in profiles, "unknown or duplicate profile")
        profiles.add(profile)
        allowed_seeds = {1, DAILY_SEED} if profile == "firstRun" else {1}
        require(integer(run["seed"]) in allowed_seeds, "unrecognized profile seed")
        require(run["scenarioSeeded"] is False, "scenarioSeeded must be false")
        require(run["upgrade"] == "ricochetPulse", "unrecognized upgrade")
        tick = integer(run["tick"], 1, 40000)
        require(run["outcome"] in {"success", "failure"}, "run must be terminal")
        require(digest(run["digest"]) == digest(run["replayDigest"]), "digest != replayDigest")
        replay_name = run["replayFile"]
        replay_path = local_file(root, replay_name)
        require(replay_name not in replay_hashes, "replay file reused across runs")
        validate_replay(replay_path, run)
        replay_hashes[replay_name] = sha256(replay_path)
        plates = run["plates"]
        require(isinstance(plates, list), "plates must be list")
        captured = set()
        for plate in plates:
            require(isinstance(plate, dict), "plate must be object")
            milestone = text(plate["milestone"])
            require(milestone in MILESTONES and milestone not in captured, "unknown or duplicate milestone")
            captured.add(milestone)
            plate_tick = integer(plate["tick"], 1, tick)
            require(plate["setupKind"] == "ordinary-commands", "invalid plate setupKind")
            require(plate["predicateSatisfied"] is True, "predicateSatisfied must be true")
            text(plate["objectiveNode"])
            text(plate["visibilityQualification"])
            digest(plate["digest"])
            require(plate["outcome"] in {"playing", "success", "failure"}, "invalid plate outcome")
            if milestone in {"success", "failure"}:
                require(plate["outcome"] == milestone == run["outcome"], "terminal outcome mismatch")
                require(plate_tick == tick, "terminal plate tick mismatch")
                require(plate["digest"] == run["digest"], "terminal plate digest mismatch")
            events = strings(plate["eventTypes"])
            owners = strings(plate["telegraphOwnerIDs"])
            if milestone == "boss-combat":
                require(text(plate["bossID"]) in owners, "bossID is not a telegraph owner")
            if milestone == "camera-destruction":
                require("cameraDestroyed" in events, "cameraDestroyed event missing")
            require(plate["logicalViewport"] == "704x326", "unexpected logical viewport")
            backing = text(plate["backingPixels"])
            require(re.fullmatch(r"[1-9][0-9]*x[1-9][0-9]*", backing), "invalid backingPixels")
            dimensions = tuple(map(int, backing.split("x")))
            require(max(dimensions) <= 8192, "backingPixels exceeds bound")
            prefix = text(plate["prefix"])
            files = strings(plate["files"], unique=True)
            require(set(files) == {f"{prefix}-{variant}.png" for variant in VARIANTS},
                    "plate must have exactly four distinct PNG variants")
            for name in files:
                path = local_file(root, name)
                require(name not in image_hashes, "image file reused across plates")
                expected = (352, 163) if name.endswith("-half-352x163.png") else dimensions
                validate_png_header(path, expected)
                image_hashes[name] = sha256(path)
        require(set(strings(run["missingMilestones"], unique=True)) == MILESTONES - captured,
                "run missingMilestones mismatch")
        all_captured.update(captured)
    require(profiles == PROFILES, "missing profile")
    missing = MILESTONES - all_captured
    require(set(strings(manifest["missingMilestones"], unique=True)) == missing,
            "global missingMilestones mismatch")
    return {"result": "METADATA_AND_PNG_HEADERS_VALID", "manifestSHA256": sha256(manifest_path),
            "replaySHA256": replay_hashes, "imageSHA256": image_hashes,
            "filesValidated": len(image_hashes), "profilesFound": sorted(profiles),
            "milestonesFound": sorted(all_captured), "missingMilestones": sorted(missing),
            "limits": "No simulation replay, PNG pixel decode, motion, viewport visibility or owner acceptance certification"}


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("packet_root")
    args = parser.parse_args(argv)
    try:
        report = validate_manifest(args.packet_root)
    except (ValidationError, OSError, KeyError, TypeError, OverflowError, RecursionError) as error:
        print(f"INVALID: {error}", file=sys.stderr)
        return 1
    print(json.dumps(report, indent=2))
    return 0


if __name__ == "__main__":
    sys.exit(main())
