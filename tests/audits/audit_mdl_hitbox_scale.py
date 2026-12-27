#!/usr/bin/env python3
"""Compare imported player hitbox bone, group, center and size with original GoldSrc MDL."""

from __future__ import annotations

import argparse
import json
import struct
from pathlib import Path

HEADER_SIZE = 244
HITBOX_COUNT_OFFSET = 156
HITBOX_RECORD_SIZE = 32
BONE_COUNT_OFFSET = 140
MAP_SCALE = 0.025
TOLERANCE_GODOT_UNITS = 0.00075
MODEL_NAMES = ("arctic", "gign", "gsg9", "guerilla", "leet", "sas", "terror", "urban", "vip")


def read_source_hitboxes(path: Path) -> tuple[list[dict], list[str]]:
    data = path.read_bytes()
    if len(data) < HEADER_SIZE or data[:4] != b"IDST" or struct.unpack_from("<i", data, 4)[0] != 10:
        raise ValueError(f"{path}: invalid GoldSrc MDL v10")
    bone_count, bone_offset = struct.unpack_from("<ii", data, BONE_COUNT_OFFSET)
    hitbox_count, hitbox_offset = struct.unpack_from("<ii", data, HITBOX_COUNT_OFFSET)
    if not 0 < bone_count <= 128:
        raise ValueError(f"{path}: invalid bone count {bone_count}")
    if not 0 < hitbox_count <= 256:
        raise ValueError(f"{path}: invalid hitbox count {hitbox_count}")
    if bone_offset < HEADER_SIZE or bone_offset + bone_count * 112 > len(data):
        raise ValueError(f"{path}: bone table outside file")
    if hitbox_offset < HEADER_SIZE or hitbox_offset + hitbox_count * HITBOX_RECORD_SIZE > len(data):
        raise ValueError(f"{path}: hitbox table outside file")
    bone_names = [
        data[bone_offset + index * 112:bone_offset + index * 112 + 32]
        .split(b"\0", 1)[0].decode("latin-1", errors="replace")
        for index in range(bone_count)
    ]

    hitboxes = []
    for index in range(hitbox_count):
        offset = hitbox_offset + index * HITBOX_RECORD_SIZE
        bone, group, *bounds = struct.unpack_from("<ii6f", data, offset)
        mins, maxs = bounds[:3], bounds[3:]
        if not 0 <= bone < bone_count:
            raise ValueError(f"{path}: hitbox {index} references invalid bone {bone}")
        size = [maxs[0] - mins[0], maxs[2] - mins[2], maxs[1] - mins[1]]
        center = [
            (mins[0] + maxs[0]) * 0.5,
            (mins[2] + maxs[2]) * 0.5,
            -(mins[1] + maxs[1]) * 0.5,
        ]
        if any(value <= 0 for value in size):
            raise ValueError(f"{path}: hitbox {index} has non-positive size {size}")
        hitboxes.append({
            "index": index,
            "bone_index": bone,
            "bone_name": bone_names[bone],
            "group": group,
            "local_center_godot": [value * MAP_SCALE for value in center],
            "local_size_godot": [value * MAP_SCALE for value in size],
        })
    return hitboxes, bone_names


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("models_dir", type=Path)
    parser.add_argument("godot_report", type=Path)
    parser.add_argument("--report", type=Path, required=True)
    args = parser.parse_args()

    godot = json.loads(args.godot_report.read_text(encoding="utf-8"))
    imported_models = {item["name"]: item for item in godot["models"]}
    if set(imported_models) != set(MODEL_NAMES):
        raise ValueError(f"Expected nine imported classic player models, got {sorted(imported_models)}")

    results = []
    for name in MODEL_NAMES:
        source, source_bone_names = read_source_hitboxes(args.models_dir / name / f"{name}.mdl")
        imported = imported_models[name]
        hitbox_report = imported.get("hitbox_bounds", {})
        imported_details = hitbox_report.get("hitbox_details", [])
        if len(imported_details) != len(source):
            raise ValueError(f"{name}: expected {len(source)} imported hitbox details, got {len(imported_details)}")
        imported_by_index = {int(item["index"]): item for item in imported_details}
        center_errors = []
        size_errors = []
        bone_mismatches = []
        group_mismatches = []
        name_mismatches = []
        for original in source:
            converted = imported_by_index.get(original["index"])
            if converted is None:
                raise ValueError(f"{name}: imported hitbox index {original['index']} is missing")
            if int(converted["bone_index"]) != original["bone_index"]:
                bone_mismatches.append(original["index"])
            if int(converted["group"]) != original["group"]:
                group_mismatches.append(original["index"])
            if str(converted["bone_name"]) != original["bone_name"]:
                name_mismatches.append(original["index"])
            for axis in range(3):
                center_errors.append(abs(
                    float(converted["local_center_godot"][axis]) - original["local_center_godot"][axis]
                ))
                size_errors.append(abs(
                    float(converted["local_size_godot"][axis]) - original["local_size_godot"][axis]
                ))
        maximum_error = max(center_errors + size_errors, default=0.0)
        passed = (
            not bone_mismatches
            and not group_mismatches
            and not name_mismatches
            and maximum_error <= TOLERANCE_GODOT_UNITS
        )
        results.append({
            "model": name,
            "source_hitbox_count": len(source),
            "imported_hitbox_count": len(imported_details),
            "bone_assignment_mismatches": bone_mismatches,
            "bone_name_mismatches": name_mismatches,
            "group_mismatches": group_mismatches,
            "maximum_center_error_godot_units": round(max(center_errors, default=0.0), 7),
            "maximum_size_error_godot_units": round(max(size_errors, default=0.0), 7),
            "maximum_dimension_error_goldsrc_units": round(maximum_error / MAP_SCALE, 6),
            "passed": passed,
        })
    report = {
        "map_scale_reference": MAP_SCALE,
        "comparison": "Every imported hitbox is compared by source index against the original MDL: bone index/name, hitgroup, bone-local center and axis-specific size after GoldSrc-to-Godot axis conversion.",
        "tolerance_godot_units": TOLERANCE_GODOT_UNITS,
        "models": results,
        "total_hitbox_shapes_compared": sum(item["source_hitbox_count"] for item in results),
        "maximum_dimension_error_goldsrc_units": max(
            (item["maximum_dimension_error_goldsrc_units"] for item in results), default=0.0
        ),
        "passed": all(item["passed"] for item in results),
        "limitations": [
            "This validates hitbox local transforms and bone assignments in the bind/rest pose.",
            "Animated hitbox placement and runtime hit registration still require dedicated validation.",
        ],
    }
    args.report.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(report, indent=2))
    failed = [item for item in results if not item["passed"]]
    if failed:
        details = [
            f"{item['model']}: bone={item['bone_assignment_mismatches']}, "
            f"group={item['group_mismatches']}, bone_name={item['bone_name_mismatches']}, "
            f"max_error={item['maximum_dimension_error_goldsrc_units']} GoldSrc Units"
            for item in failed
        ]
        raise ValueError("Classic player hitbox audit failed: " + "; ".join(details))
    print("Classic player hitbox bone and local-transform audit passed.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
