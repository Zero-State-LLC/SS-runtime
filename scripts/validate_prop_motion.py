#!/usr/bin/env python3
"""Validate DEBUG prop-motion evidence, never approve a shipping treatment.

Usage: python3 scripts/validate_prop_motion.py [manifest.json] [--metadata-only]
Pillow is optional only for explicitly partial --metadata-only validation. Full
validation fails closed without it. Synthetic unittest images test this validator,
not native GameScene rendering. replayDigest is app-side evidence: this script
checks its binding but cannot execute or certify the Swift simulation replay.
"""

import argparse
import json
import math
from pathlib import Path, PurePosixPath
import re
import sys

try:
    from PIL import Image
except ImportError:
    Image = None

SCHEMA = "prop-occlusion-motion-001"
START_DIGEST = "0da84d57869cf45436ba06cff8656d30c790e94ac67c8daf1e946c7935136bfe"
PHASES = ("retreat", "front-hold", "advance", "rear-hold", "exit", "done")
VERSIONS = {"rulesetVersion": "ss-rules-015", "contentVersion": "civic-seam-content-010",
            "arenaVersion": "civic-seam-arena-005", "replaySchemaVersion": "runtime-kernel-001"}
ROOT = Path(__file__).resolve().parents[1]
DEFAULT_MANIFEST = ROOT / "artifact/ss-whole-scene-plates/prop-motion-debug/manifest.json"
MAX_RECORDS = 20000
MAX_CAPTURES = 120
HALF_SIZE = (352, 163)  # Half of the 704x326 logical viewport, not Retina PNG pixels.
MAX_JSON_BYTES = 32 * 1024 * 1024


class ValidationError(ValueError):
    """An artifact is incomplete, malformed, or contradicts its evidence."""


def require(condition, message):
    if not condition:
        raise ValidationError(message)


def fields(value, required, optional=()):
    require(isinstance(value, dict), "expected object")
    missing = set(required) - value.keys()
    extra = value.keys() - set(required) - set(optional)
    require(not missing and not extra, f"object fields: missing={sorted(missing)}, unknown={sorted(extra)}")


def text(value):
    require(isinstance(value, str) and bool(value.strip()), "expected nonempty string")
    return value


def number(value):
    require(type(value) in (int, float) and math.isfinite(value), "expected finite number, not boolean")
    return value


def integer(value, low=0, high=2**64 - 1):
    require(type(value) is int and low <= value <= high, "integer outside allowed range")
    return value


def digest(value):
    require(isinstance(value, str) and re.fullmatch(r"[0-9a-f]{64}", value), "invalid SHA-256 digest")
    return value


def unique_strings(value):
    require(isinstance(value, list), "expected string list")
    for item in value:
        text(item)
    require(len(set(value)) == len(value), "duplicate string")
    return value


def local_file(base, value):
    text(value)
    path = PurePosixPath(value)
    require(not path.is_absolute() and ".." not in path.parts and "\\" not in value
            and ":" not in value and "\x00" not in value, "unsafe relative path")
    target = (base / value).resolve()
    require(target.is_relative_to(base.resolve()), "path escapes artifact/resource root")
    require(target.is_file(), f"missing file: {value}")
    require(target.stat().st_size <= MAX_JSON_BYTES, "artifact/resource file exceeds byte limit")
    return target


def load_json(path):
    def pairs(items):
        result = {}
        for key, value in items:
            require(key not in result, f"duplicate JSON key: {key}")
            result[key] = value
        return result

    require(path.stat().st_size <= MAX_JSON_BYTES, "JSON exceeds size limit")
    try:
        return json.loads(path.read_text(encoding="utf-8"), object_pairs_hook=pairs,
                          parse_constant=lambda value: (_ for _ in ()).throw(
                              ValidationError(f"nonfinite JSON constant: {value}")))
    except (UnicodeError, json.JSONDecodeError) as error:
        raise ValidationError(f"invalid JSON: {path}: {error}") from error


def rect(value):
    fields(value, ("x", "y", "width", "height"))
    result = tuple(number(value[key]) for key in ("x", "y", "width", "height"))
    require(result[2] > 0 and result[3] > 0, "canvas dimensions must be positive")
    return result


def overlap(a, b):
    return (min(a[0] + a[2], b[0] + b[2]) > max(a[0], b[0])
            and min(a[1] + a[3], b[1] + b[3]) > max(a[1], b[1]))


def frame_paths(resources):
    catalog = load_json(resources / "contracts/asset-catalog-001.json")
    paths = {entry["record"]["runtimePath"] for entry in catalog["entries"]
             if entry["record"]["assetId"].startswith("actor_player_")
             and entry["record"].get("runtimePath")}
    require(paths, "no known player frame paths in asset catalog")
    return paths


def reversed_vectors(vectors):
    vectors = [v for v in vectors if v != (0, 0)]
    return any(a[0] * b[0] + a[1] * b[1] < 0 for a, b in zip(vectors, vectors[1:]))


def validate_replay(path, run):
    replay = load_json(path)
    fields(replay, (*VERSIONS, "seed", "ticks", "digest", "commands"))
    for key, value in VERSIONS.items():
        require(replay[key] == value, f"unknown replay identity: {key}")
    integer(replay["seed"])
    require(integer(replay["ticks"]) == run["endTick"], "replay end tick mismatch")
    require(digest(replay["digest"]) == run["endDigest"] == run["replayDigest"],
            "replay digest mismatch (app-side evidence only)")
    commands = replay["commands"]
    require(isinstance(commands, list) and commands, "empty replay commands")
    previous = 0
    vectors = []
    for command in commands:
        fields(command, ("t", "x", "y", "d"), ("u",))
        tick = integer(command["t"], 1, replay["ticks"])
        require(tick > previous, "replay commands must strictly increase")
        previous = tick
        x, y = (integer(command[key], -32767, 32767) for key in ("x", "y"))
        require(type(command["d"]) is bool, "replay dodge must be boolean")
        if "u" in command and command["u"] is not None:
            integer(command["u"], 0, 255)
        if tick > run["startTick"]:
            require(not command["d"] and command.get("u") is None and abs(y) <= 1,
                    "continuation is not straight-axis movement/hold input")
            if x != 0:
                expected_axis = round(run["speed"] * 32767)
                require(abs(abs(x) - expected_axis) <= 1, "actual command magnitude differs from declared speed")
            vectors.append((x, y))
    require(reversed_vectors(vectors), "replay lacks diagnostic movement reversal")
    for phase in ("retreat", "advance", "exit"):
        observed = [record for record in run["records"] if record["phase"] == phase]
        first_tick, last_tick = observed[0]["tick"], observed[-1]["tick"]
        require(any(first_tick <= command["t"] <= last_tick + 1
                    and (command["x"] != 0 or command["y"] != 0) for command in commands),
                f"replay lacks movement commands covering {phase}")
    # Neutral commands may be omitted by GhostRecord. A last command at endTick
    # is not required because the final stationary hold advances neutral ticks.
    return replay


def image_data(path):
    require(path.stat().st_size <= 32 * 1024 * 1024, "image exceeds byte limit")
    try:
        with Image.open(path) as image:
            require(image.format == "PNG", "capture must be PNG")
            require(0 < image.width <= 8192 and 0 < image.height <= 8192,
                    "image dimensions exceed limits")
            image.load()
            return image.size, image.convert("RGBA").tobytes()
    except (OSError, ValueError, Image.DecompressionBombError) as error:
        raise ValidationError(f"invalid capture image: {path}: {error}") from error


def validate_capture(record, directory, metadata_only):
    fields(record["capture"], ("control", "candidate", "restored"))
    require(digest(record.get("captureDigestBefore")) == digest(record.get("captureDigestAfter")),
            "capture altered authoritative digest")
    paths = {}
    for treatment in ("control", "candidate", "restored"):
        fields(record["capture"][treatment], ("native", "half", "grayscale"))
        paths[treatment] = {kind: local_file(directory, filename)
                            for kind, filename in record["capture"][treatment].items()}
    for kind in ("native", "half", "grayscale"):
        require(paths["control"][kind].read_bytes() == paths["restored"][kind].read_bytes(),
                f"{kind} restored bytes differ from control")
    if not record["selected"]:
        for kind in paths["control"]:
            require(paths["control"][kind].read_bytes() == paths["candidate"][kind].read_bytes(),
                    "clear capture candidate bytes differ from control")
    if metadata_only:
        return False
    images = {t: {k: image_data(p) for k, p in variants.items()} for t, variants in paths.items()}
    for kind in ("native", "half", "grayscale"):
        size = images["control"][kind][0]
        require(all(images[t][kind][0] == size for t in images), "capture dimensions mismatch")
    for variants in images.values():
        width, height = variants["native"][0]
        require(variants["half"][0] == HALF_SIZE, "half capture must be 352x163 logical-viewport size")
        require(variants["grayscale"][0] == (width, height), "grayscale dimensions mismatch")
        rgba = variants["grayscale"][1]
        require(rgba[0::4] == rgba[1::4] == rgba[2::4], "grayscale capture contains color")
    return bool(record["selected"]) and images["control"]["native"][1] != images["candidate"]["native"][1]


def validate_run(run, directory, resources, known_paths, metadata_only):
    fields(run, ("id", "speed", "reducedMotion", "startTick", "startDigest", "endTick", "endDigest",
                 "replayDigest", "completed", "records", "replayFile"))
    text(run["id"])
    require(number(run["speed"]) in (1.0, 0.5) and type(run["reducedMotion"]) is bool,
            "unknown speed/reducedMotion mode")
    require(integer(run["startTick"]) == 1500 and run["startDigest"] == START_DIGEST, "wrong start state")
    integer(run["endTick"], 1501)
    digest(run["endDigest"])
    digest(run["replayDigest"])
    require(run["completed"] is True, "run is incomplete")
    records = run["records"]
    require(isinstance(records, list) and 1 <= len(records) <= MAX_RECORDS, "record count outside limits")
    previous_time = -1
    previous_tick = run["startTick"]
    previous_phase = -1
    positions = []
    moving_paths = set()
    phases = {phase: [] for phase in PHASES}
    captures = set()
    capture_count = 0
    changed = False
    parklets = {}
    captured_parklets = {}
    display_sizes = set()
    half_sizes = set()
    prop_names = None
    for index, record in enumerate(records):
        fields(record, ("index", "displayTime", "tick", "phase", "playerWorld", "playerSceneCanvas",
                        "playerEffectiveDepth", "framePath", "selected", "props", "displayFile", "clip"),
               ("capture", "captureDigestBefore", "captureDigestAfter", "camera"))
        require(integer(record["index"]) == index, "record index discontinuity")
        time = number(record["displayTime"])
        tick = integer(record["tick"], run["startTick"], run["endTick"])
        require(time >= 0 and time > previous_time and tick >= previous_tick, "nonmonotonic display time/tick")
        previous_time, previous_tick = time, tick
        require(record["phase"] in PHASES, "unknown phase")
        phase = PHASES.index(record["phase"])
        require(phase >= previous_phase, "phase order regressed")
        previous_phase = phase
        world = record["playerWorld"]
        require(isinstance(world, list) and len(world) == 2, "playerWorld must have two coordinates")
        position = tuple(number(v) for v in world)
        if positions and tick == records[index - 1]["tick"]:
            require(position == positions[-1], "authoritative playerWorld changed without a tick")
        positions.append(position)
        phases[record["phase"]].append(record)
        frame = text(record["framePath"])
        require(frame in known_paths, "unknown player framePath")
        local_file(resources / "RuntimeAssets", frame)
        if "clip" in record:
            text(record["clip"])
        if "camera" in record:
            camera = record["camera"]
            require(isinstance(camera, list) and len(camera) == 2, "camera must have two coordinates")
            for coordinate in camera:
                number(coordinate)
        display = local_file(directory, record["displayFile"])
        if not metadata_only:
            display_sizes.add(image_data(display)[0])
        if len(positions) > 1 and positions[-1] != positions[-2] and record["clip"].startswith("player_move"):
            moving_paths.add(frame)
        player = rect(record["playerSceneCanvas"])
        depth = number(record["playerEffectiveDepth"])
        selected = unique_strings(record["selected"])
        props = record["props"]
        require(isinstance(props, list) and props, "empty prop inventory")
        expected = set()
        names = set()
        for prop in props:
            fields(prop, ("name", "sceneCanvas", "effectiveDepth", "originalAlpha", "candidateAlpha", "restoredAlpha"))
            name = text(prop["name"])
            require(name not in names, "duplicate prop name")
            names.add(name)
            is_selected = number(prop["effectiveDepth"]) > depth and overlap(rect(prop["sceneCanvas"]), player)
            if is_selected:
                expected.add(name)
            original, candidate, restored = (number(prop[key]) for key in ("originalAlpha", "candidateAlpha", "restoredAlpha"))
            require(all(0 <= v <= 1 for v in (original, candidate, restored)), "alpha outside unit interval")
            require(math.isclose(candidate, 0.35 if is_selected else original, rel_tol=0, abs_tol=1e-7),
                    "candidate alpha contradicts independent selection")
            require(restored == original, "prop alpha not restored")
            if "parklet" in name.lower():
                parklets.setdefault(name, []).append(is_selected)
                if "capture" in record:
                    captured_parklets.setdefault(name, []).append(is_selected)
        require(prop_names is None or names == prop_names, "prop inventory changed during run")
        prop_names = names
        require(set(selected) == expected, "selected names contradict independent depth/canvas selection")
        if "capture" in record:
            capture_count += 1
            require(capture_count <= MAX_CAPTURES, "capture count exceeds limit")
            captures.add(record["phase"])
            changed = validate_capture(record, directory, metadata_only) or changed
            if not metadata_only:
                half_sizes.add(image_data(local_file(directory, record["capture"]["candidate"]["half"]))[0])
        else:
            require("captureDigestBefore" not in record and "captureDigestAfter" not in record,
                    "capture digest without capture")
    require(records[-1]["tick"] == run["endTick"], "record endpoint mismatch")
    if display_sizes:
        require(display_sizes == {HALF_SIZE} and display_sizes == half_sizes,
                "display images must match half-scale capture dimensions")
    require(all(phases.values()), "missing phase")
    require(captures == set(PHASES), "each phase needs capture evidence")
    for phase in ("front-hold", "rear-hold"):
        hold = phases[phase]
        require(len(hold) >= 2 and hold[-1]["tick"] > hold[0]["tick"]
                and hold[-1]["displayTime"] > hold[0]["displayTime"], "hold has no elapsed ticks/time")
        require(all(record["playerWorld"] == hold[0]["playerWorld"] for record in hold), "hold is not stationary")
    vectors = [(b[0] - a[0], b[1] - a[1]) for a, b in zip(positions, positions[1:])]
    require(reversed_vectors(vectors), "displayed trajectory lacks actual movement/reversal")
    legs = []
    for phase in ("retreat", "advance", "exit"):
        first, last = phases[phase][0]["playerWorld"], phases[phase][-1]["playerWorld"]
        leg = (last[0] - first[0], last[1] - first[1])
        require(leg != (0, 0), f"phase {phase} lacks actual movement")
        legs.append(leg)
    require(all(a[0] * b[0] + a[1] * b[1] < 0 for a, b in zip(legs, legs[1:])),
            "retreat/advance/exit must reverse direction")

    def has_transitions(states):
        compressed = [state for i, state in enumerate(states) if i == 0 or state != states[i - 1]]
        return any(compressed[i:i + 4] == [True, False, True, False]
                   for i in range(len(compressed) - 3))

    require(any(has_transitions(states) and has_transitions(captured_parklets.get(name, []))
                for name, states in parklets.items()),
            "parklet needs captured overlap-clear-overlap-clear transitions")
    if not run["reducedMotion"]:
        require(len(moving_paths) > 1, "normal-motion run lacks distinct moving frame paths")
    require(metadata_only or changed, "no changed selected native image in run")
    validate_replay(local_file(directory, run["replayFile"]), run)
    return (run["speed"], run["reducedMotion"])


def validate_manifest(path, *, resources=None, metadata_only=False):
    """Validate files and return a bounded report. resources is a test/checkout seam."""
    path = Path(path).resolve()
    if path.is_dir():
        path = path / "manifest.json"
    resources = Path(resources) if resources is not None else ROOT / "Sources/SurveillanceCore/Resources"
    require(metadata_only or Image is not None, "Pillow is required for full image validation, use --metadata-only for a partial check")
    manifest = load_json(path)
    fields(manifest, ("schemaVersion", "status", "configuration", "specificationCommit", "runs"),
           ("scope", "untested"))
    if "scope" in manifest:
        text(manifest["scope"])
    if "untested" in manifest:
        unique_strings(manifest["untested"])
    require(manifest["schemaVersion"] == SCHEMA, "unknown manifest schema")
    require(manifest["status"] == "COMPARISON_ONLY_NOT_ADOPTED", "diagnostic cannot claim adoption")
    require(manifest["configuration"] == "Debug", "diagnostic must be Debug only")
    text(manifest["specificationCommit"])
    runs = manifest["runs"]
    require(isinstance(runs, list) and len(runs) == 4, "exactly four runs required")
    known = frame_paths(resources)
    ids = set()
    modes = set()
    for run in runs:
        mode = validate_run(run, path.parent, resources, known, metadata_only)
        require(run["id"] not in ids and mode not in modes, "duplicate run id or mode")
        ids.add(run["id"])
        modes.add(mode)
    require(modes == {(speed, reduced) for speed in (1.0, 0.5) for reduced in (False, True)}, "missing mode")
    return {"result": "PARTIAL_METADATA_ONLY" if metadata_only else "COMPARISON_EVIDENCE_VALID",
            "runs": 4, "imagesValidated": not metadata_only,
            "replay": "replayDigest is app-side evidence, Python does not certify simulation replay",
            "limits": "No shipping adoption, multi-occluder, device FPS, or visual acceptance claim"}


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("manifest", nargs="?", type=Path, default=DEFAULT_MANIFEST)
    parser.add_argument("--metadata-only", action="store_true", help="partial check, never an image-validation pass")
    args = parser.parse_args(argv)
    try:
        report = validate_manifest(args.manifest, metadata_only=args.metadata_only)
    except (ValidationError, OSError, KeyError, TypeError, OverflowError, RecursionError) as error:
        print(f"INVALID: {error}", file=sys.stderr)
        return 1
    print(json.dumps(report, indent=2))
    return 0


if __name__ == "__main__":
    sys.exit(main())
