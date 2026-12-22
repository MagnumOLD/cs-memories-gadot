#!/usr/bin/env python3
"""Compare imported classic-player hitbox dimensions with source GoldSrc MDL data."""

from __future__ import annotations

import argparse
import json
import struct
from pathlib import Path

MDL_HEADER_MIN_SIZE = 244
MDL_HITBOX_COUNT_OFFSET = 156
MDL_HITBOX_RECORD_SIZE = 32
MAP_SCALE = 0.025
TOLERANCE_GOLDSRC_UNITS = 0.05
EXPECTED_HITBOXES_PER_MODEL = 21


def read_source_hitboxes(path: Path) -> list[tuple[float, float, float]]:
    data = path.read_bytes()
    if len(data) < MDL_HEADER_MIN_SIZE or data[:4] != b"IDST":
        raise ValueError(f"{path}: invalid GoldSrc MDL header")
    version = struct.unpack_from("<i", data, 4)[0]
    if version != 10:
        raise ValueError(f"{path}: expected MDL version 10, got {version}")

    count, offset = struct.unpack_from("<ii", data, MDL_HITBOX_COUNT_OFFSET)
    if count != EXPECTED_HITBOXES_PER_MODEL:
        raise ValueError(f"{path}: expected {EXPECTED_HITBOXES_PER_MODEL} hitboxes, got {count}")
    if offset < MDL_HEADER_MIN_SIZE or offset + count * MDL_HITBOX_RECORD_SIZE > len(data):
        raise ValueError(f"{path}: hitbox table lies outside the MDL file")

    dimensions = []
    for index in range(count):
        record = struct.unpack_from("<ii6f", data, offset + index * MDL_HITBOX_RECORD_SIZE)
        mins = record[2:5]
        maxs = record[5:8]
        size = tuple(sorted(maxs[axis] - mins[axis] for axis in range(3)))
        if any(value <= 0 for value in size):
            raise ValueError(f"{path}: hitbox {index} has a non-positive dimension {size}")
        dimensions.append(size)
    return sorted(dimensions)


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("models_dir", type=Path)
    parser.add_argument("godot_report", type=Path)
    parser.add_argument("--report", type=Path, required=True)
    args = parser.parse_args()

    godot_data = json.loads(args.godot_report.read_text(encoding="utf-8"))
    imported_models = {item["name"]: item for item in godot_data["models"]}
    model_names = ("arctic", "gign", "gsg9", "guerilla", "leet", "sas", "terror", "urban", "vip")
    if set(imported_models) != set(model_names):
        raise ValueError(f"Expected exactly nine classic player models, got {sorted(imported_models)}")
    results = []

    for name in model_names:
        source_path = args.models_dir / name / f"{name}.mdl"
        source_dimensions = read_source_hitboxes(source_path)
        imported = imported_models.get(name)
        if imported is None:
            raise ValueError(f"Godot audit report is missing model {name}")
        hitbox_report = imported.get("hitbox_bounds", {})
        godot_dimensions = hitbox_report.get("hitbox_shape_dimensions_godot", [])
        if len(godot_dimensions) != EXPECTED_HITBOXES_PER_MODEL:
            raise ValueError(f"{name}: expected 21 imported hitbox shapes, got {len(godot_dimensions)}")

        imported_dimensions = sorted(
            tuple(sorted(float(value) / MAP_SCALE for value in dimensions))
            for dimensions in godot_dimensions
        )
        errors = [
            abs(source_dimensions[index][axis] - imported_dimensions[index][axis])
            for index in range(EXPECTED_HITBOXES_PER_MODEL)
            for axis in range(3)
        ]
        maximum_error = max(errors, default=0.0)
        passed = maximum_error <= TOLERANCE_GOLDSRC_UNITS
        results.append({
            "model": name,
            "source_hitbox_count": len(source_dimensions),
            "imported_hitbox_count": len(imported_dimensions),
            "max_dimension_error_goldsrc_units": round(maximum_error, 6),
            "scale_godot_units_per_goldsrc_unit": MAP_SCALE,
            "passed": passed,
        })
        if not passed:
            raise ValueError(
                f"{name}: imported hitbox dimensions differ from source MDL by up to "
                f"{maximum_error:.6f} GoldSrc Units"
            )

    report = {
        "map_scale_reference": MAP_SCALE,
        "comparison": "Sorted local-axis dimensions of all imported hitbox shapes versus the original MDL hitbox table; axis order is ignored to allow coordinate-axis permutation.",
        "tolerance_goldsrc_units": TOLERANCE_GOLDSRC_UNITS,
        "models": results,
        "total_hitbox_shapes_compared": sum(item["source_hitbox_count"] for item in results),
        "maximum_dimension_error_goldsrc_units": max(
            (item["max_dimension_error_goldsrc_units"] for item in results), default=0.0
        ),
        "passed": all(item["passed"] for item in results),
        "limitations": [
            "This validates hitbox shape dimensions, not animated hitbox placement or visual mesh proportions.",
            "It does not replace checking player collision hull dimensions or runtime hit registration.",
        ],
    }
    args.report.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(report, indent=2))
    print("Classic player MDL hitbox scale audit passed.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
