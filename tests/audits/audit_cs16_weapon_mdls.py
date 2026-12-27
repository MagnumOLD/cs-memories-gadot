#!/usr/bin/env python3
"""Audit the licensed CS 1.6 Glock-18 and USP GoldSrc MDL source files."""

from __future__ import annotations

import argparse
import hashlib
import json
import struct
from pathlib import Path

HEADER_SIZE = 244
BONE_RECORD_SIZE = 112
SEQUENCE_RECORD_SIZE = 176
BODYPART_RECORD_SIZE = 76

WEAPONS = {
    "glock18": {
        "viewmodel": "v_glock18",
        "playermodel": "p_glock18",
        "worldmodel": "w_glock18",
        "bones": 41,
        "sequences": {
            "idle1", "idle2", "idle3", "shoot", "shoot2", "shoot3",
            "shoot_empty", "reload", "draw", "holster", "add_silencer",
            "draw2", "reload2",
        },
    },
    "usp": {
        "viewmodel": "v_usp",
        "playermodel": "p_usp",
        "worldmodel": "w_usp",
        "bones": 45,
        "sequences": {
            "idle", "shoot1", "shoot2", "shoot3", "shootlast", "reload",
            "draw", "add_silencer", "idle_unsil", "shoot1_unsil",
            "shoot2_unsil", "shoot3_unsil", "shootlast_unsil",
            "reload_unsil", "draw_unsil", "detach_silencer",
        },
    },
}


def read_c_string(data: bytes, offset: int, length: int) -> str:
    return data[offset:offset + length].split(b"\0", 1)[0].decode("latin-1", errors="replace")


def inspect_model(path: Path) -> dict:
    data = path.read_bytes()
    if len(data) < HEADER_SIZE or data[:4] != b"IDST":
        raise ValueError(f"{path}: invalid GoldSrc MDL header")
    version = struct.unpack_from("<i", data, 4)[0]
    declared_length = struct.unpack_from("<i", data, 72)[0]
    if version != 10:
        raise ValueError(f"{path}: expected GoldSrc MDL v10, got {version}")
    if declared_length not in (0, len(data)):
        raise ValueError(f"{path}: declared length {declared_length} != actual {len(data)}")

    bone_count, bone_offset = struct.unpack_from("<ii", data, 140)
    sequence_count, sequence_offset = struct.unpack_from("<ii", data, 164)
    bodypart_count, bodypart_offset = struct.unpack_from("<ii", data, 204)
    if not 0 <= bone_count <= 128 or bone_offset < HEADER_SIZE or bone_offset + bone_count * BONE_RECORD_SIZE > len(data):
        raise ValueError(f"{path}: invalid bone table ({bone_count}, {bone_offset})")
    if not 1 <= sequence_count <= 2048 or sequence_offset < HEADER_SIZE or sequence_offset + sequence_count * SEQUENCE_RECORD_SIZE > len(data):
        raise ValueError(f"{path}: invalid sequence table ({sequence_count}, {sequence_offset})")
    if not 1 <= bodypart_count <= 32 or bodypart_offset < HEADER_SIZE or bodypart_offset + bodypart_count * BODYPART_RECORD_SIZE > len(data):
        raise ValueError(f"{path}: invalid bodypart table ({bodypart_count}, {bodypart_offset})")

    bones = []
    for index in range(bone_count):
        offset = bone_offset + index * BONE_RECORD_SIZE
        bones.append(read_c_string(data, offset, 32))

    sequences = []
    for index in range(sequence_count):
        offset = sequence_offset + index * SEQUENCE_RECORD_SIZE
        name = read_c_string(data, offset, 32)
        fps = struct.unpack_from("<f", data, offset + 32)[0]
        frame_count = struct.unpack_from("<i", data, offset + 56)[0]
        blend_count = struct.unpack_from("<i", data, offset + 120)[0]
        animation_offset = struct.unpack_from("<i", data, offset + 124)[0]
        if not name or fps <= 0 or frame_count <= 0 or not 1 <= blend_count <= 9:
            raise ValueError(f"{path}: invalid sequence {index}: {name!r}")
        if animation_offset <= 0 or animation_offset + blend_count * bone_count * 12 > len(data):
            raise ValueError(f"{path}: sequence {name} has an invalid animation table")
        sequences.append({
            "index": index,
            "name": name,
            "fps": round(fps, 4),
            "frames": frame_count,
            "blends": blend_count,
        })

    bodyparts = []
    for index in range(bodypart_count):
        offset = bodypart_offset + index * BODYPART_RECORD_SIZE
        name = read_c_string(data, offset, 64)
        model_count = struct.unpack_from("<i", data, offset + 64)[0]
        model_offset = struct.unpack_from("<i", data, offset + 72)[0]
        if not name or model_count < 1 or model_offset < HEADER_SIZE or model_offset >= len(data):
            raise ValueError(f"{path}: invalid bodypart {index}")
        bodyparts.append({"name": name, "models": model_count})

    return {
        "file": path.name,
        "bytes": len(data),
        "sha256": hashlib.sha256(data).hexdigest(),
        "version": version,
        "bones": bone_count,
        "bone_names": bones,
        "sequence_count": sequence_count,
        "sequences": sequences,
        "bodyparts": bodyparts,
    }


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("models_dir", type=Path)
    parser.add_argument("--report", type=Path, required=True)
    args = parser.parse_args()

    result = {"source": "licensed CS 1.6 installation archive", "weapons": {}}
    for weapon, spec in WEAPONS.items():
        folder = args.models_dir / weapon
        models = {}
        for role, filename in (
            ("viewmodel", spec["viewmodel"]),
            ("playermodel", spec["playermodel"]),
            ("worldmodel", spec["worldmodel"]),
        ):
            path = folder / f"{filename}.mdl"
            if not path.is_file():
                raise SystemExit(f"Missing original {role}: {path}")
            models[role] = inspect_model(path)

        viewmodel = models["viewmodel"]
        if viewmodel["bones"] != spec["bones"]:
            raise SystemExit(f"{weapon}: expected {spec['bones']} viewmodel bones, got {viewmodel['bones']}")
        actual_sequences = {item["name"] for item in viewmodel["sequences"]}
        missing_sequences = sorted(spec["sequences"] - actual_sequences)
        if missing_sequences:
            raise SystemExit(f"{weapon}: missing viewmodel sequences: {missing_sequences}")
        bone_names = set(viewmodel["bone_names"])
        for hand_bone in ("Bone_Righthand", "Bone_Lefthand"):
            if hand_bone not in bone_names:
                raise SystemExit(f"{weapon}: viewmodel is missing {hand_bone}")
        bodypart_names = {item["name"].lower() for item in viewmodel["bodyparts"]}
        if not {"rhand", "lhand"}.issubset(bodypart_names):
            raise SystemExit(f"{weapon}: viewmodel does not contain both original hand bodyparts")

        result["weapons"][weapon] = {
            "models": models,
            "viewmodel_contains_both_hands": True,
            "expected_viewmodel_sequences": sorted(spec["sequences"]),
        }

    args.report.parent.mkdir(parents=True, exist_ok=True)
    args.report.write_text(json.dumps(result, indent=2) + "\n", encoding="utf-8")
    print("CS16 weapon MDL source audit passed: Glock-18 and USP, including original hands and all expected viewmodel sequences.")
    print(f"Report: {args.report}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
