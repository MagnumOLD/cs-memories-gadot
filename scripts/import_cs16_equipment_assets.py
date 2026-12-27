#!/usr/bin/env python3
"""Import byte-identical CS 1.6 world models for dropped grenades and C4 pickups."""

from __future__ import annotations

import argparse
import hashlib
import io
import json
import struct
import zipfile
from pathlib import Path

EQUIPMENT_MODELS = {
    "hegrenade": "w_hegrenade.mdl",
    "flashbang": "w_flashbang.mdl",
    "smokegrenade": "w_smokegrenade.mdl",
    "c4_backpack": "w_backpack.mdl",
    "c4_planted": "w_c4.mdl",
}

VIEWMODEL_MODELS = {
    "hegrenade": "v_hegrenade.mdl",
    "flashbang": "v_flashbang.mdl",
    "smokegrenade": "v_smokegrenade.mdl",
    "c4": "v_c4.mdl",
}


def open_source_archive(path: Path) -> zipfile.ZipFile:
    outer = zipfile.ZipFile(path)
    nested = next((name for name in outer.namelist() if name.lower().endswith("hl.zip")), None)
    if nested is None:
        if any(name.startswith("hl/cstrike/models/") for name in outer.namelist()):
            return outer
        raise ValueError("Archive does not contain hl.zip or an extracted hl/ tree")
    return zipfile.ZipFile(io.BytesIO(outer.read(nested)))


def inspect_mdl(data: bytes, label: str) -> dict:
    if len(data) < 244 or data[:4] != b"IDST":
        raise ValueError(f"{label}: invalid GoldSrc MDL header")
    version = struct.unpack_from("<i", data, 4)[0]
    declared_length = struct.unpack_from("<i", data, 72)[0]
    bones, bone_offset = struct.unpack_from("<ii", data, 140)
    sequences, sequence_offset = struct.unpack_from("<ii", data, 164)
    if version != 10 or declared_length not in (0, len(data)):
        raise ValueError(f"{label}: unsupported MDL version/length")
    if not 0 < bones <= 128 or bone_offset < 244 or bone_offset + bones * 112 > len(data):
        raise ValueError(f"{label}: invalid bone table")
    if not 0 < sequences <= 2048 or sequence_offset < 244 or sequence_offset + sequences * 176 > len(data):
        raise ValueError(f"{label}: invalid sequence table")
    sequence_names = []
    for index in range(sequences):
        offset = sequence_offset + index * 176
        name = data[offset:offset + 32].split(b"\0", 1)[0].decode("latin-1", errors="replace")
        fps = struct.unpack_from("<f", data, offset + 32)[0]
        frames = struct.unpack_from("<i", data, offset + 56)[0]
        if not name or fps <= 0 or frames <= 0:
            raise ValueError(f"{label}: invalid sequence {index}")
        sequence_names.append({"index": index, "name": name, "fps": round(fps, 4), "frames": frames})
    return {
        "bytes": len(data),
        "sha256": hashlib.sha256(data).hexdigest(),
        "bones": bones,
        "sequences": sequence_names,
    }


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("archive", type=Path)
    parser.add_argument("--root", type=Path, default=Path("."))
    args = parser.parse_args()
    source = open_source_archive(args.archive)
    names = set(source.namelist())
    root = args.root.resolve()
    report = {
        "source": "user-provided licensed CS 1.6 installation archive",
        "models": {},
        "viewmodels": {},
    }
    for item_name, filename in EQUIPMENT_MODELS.items():
        source_path = f"hl/cstrike/models/{filename}"
        if source_path not in names:
            raise SystemExit(f"Missing original equipment model: {source_path}")
        data = source.read(source_path)
        info = inspect_mdl(data, source_path)
        destination = root / "models" / "items" / item_name / filename
        destination.parent.mkdir(parents=True, exist_ok=True)
        destination.write_bytes(data)
        info["source_path"] = source_path
        info["imported_path"] = destination.relative_to(root).as_posix()
        report["models"][item_name] = info

    for item_name, filename in VIEWMODEL_MODELS.items():
        source_path = f"hl/cstrike/models/{filename}"
        if source_path not in names:
            raise SystemExit(f"Missing original first-person equipment model: {source_path}")
        data = source.read(source_path)
        info = inspect_mdl(data, source_path)
        destination = root / "models" / "items" / item_name / filename
        destination.parent.mkdir(parents=True, exist_ok=True)
        destination.write_bytes(data)
        info["source_path"] = source_path
        info["imported_path"] = destination.relative_to(root).as_posix()
        report["viewmodels"][item_name] = info

    report_path = root / "data" / "cs16_equipment_source_audit.json"
    report_path.parent.mkdir(parents=True, exist_ok=True)
    report_path.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    print(f"Imported {len(report['models'])} original CS16 equipment world models and {len(report['viewmodels'])} first-person models.")
    print(f"Equipment source audit: {report_path.relative_to(root)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
