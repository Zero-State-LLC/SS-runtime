#!/usr/bin/env python3
"""Verify delivered PNG bytes in a built app, never the checkout fallback.

The renderer also needs untrimmed source PNGs for outline generation. A compiled
atlas alone is not a replacement for these files. Run against a normal Release
build, where ENABLE_TESTABILITY is not enabled, to catch shipping-only loss.
"""
import argparse
import hashlib
import json
from pathlib import Path
import struct
import sys


class ShippingAssetError(ValueError):
    pass


def validate(app: Path) -> dict:
    catalogs = list(app.glob("*.bundle/contracts/asset-catalog-001.json"))
    if len(catalogs) != 1:
        raise ShippingAssetError(f"expected one bundled asset catalog, found {len(catalogs)}")
    catalog = catalogs[0]
    assets = catalog.parent.parent / "RuntimeAssets"
    entries = json.loads(catalog.read_text())["entries"]
    checked = 0
    errors = []
    for entry in entries:
        record = entry["record"]
        path = record.get("runtimePath")
        if not path or not path.lower().endswith(".png"):
            continue
        if entry["admissionDecision"] not in {"plannedOriginal", "adaptedAdmitted", "originalAccepted"}:
            raise ShippingAssetError(f"non-admitted PNG has runtime path: {record['assetId']}")
        # RuntimeAssetBundle resolves delivered filenames under RuntimeAssets.
        target = assets / Path(path).name
        if not target.is_file():
            errors.append(f"missing {target.name}")
            continue
        data = target.read_bytes()
        if hashlib.sha256(data).hexdigest() != record["sha256"]:
            errors.append(f"hash mismatch {target.name}")
            continue
        if len(data) < 24 or data[:8] != b"\x89PNG\r\n\x1a\n" or data[12:16] != b"IHDR":
            errors.append(f"invalid PNG {target.name}")
            continue
        dimensions = record["dimensions"]
        if struct.unpack(">II", data[16:24]) != (dimensions["width"], dimensions["height"]):
            errors.append(f"dimension mismatch {target.name}")
            continue
        checked += 1
    if errors:
        raise ShippingAssetError(f"{len(errors)} delivered PNG failure(s): " + "; ".join(errors[:8]))
    if not checked:
        raise ShippingAssetError("catalog contains no delivered PNGs")
    return {"pngsValidated": checked, "hashesMatch": True, "dimensionsMatch": True}


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("app", type=Path)
    args = parser.parse_args()
    try:
        result = validate(args.app)
    except (ShippingAssetError, KeyError, OSError, ValueError) as error:
        print(f"INVALID: {error}", file=sys.stderr)
        return 1
    print(json.dumps(result, sort_keys=True))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
