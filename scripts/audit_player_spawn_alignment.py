#!/usr/bin/env python3
"""Verify the runtime CT spawn constants match the original de_dust2 BSP."""

from __future__ import annotations

import json
import re
import sys
from pathlib import Path


def constant_vector(source: str, name: str) -> list[float]:
    match = re.search(rf"{re.escape(name)}\s*:=\s*Vector3\(([^)]+)\)", source)
    if not match:
        raise ValueError(f"{name} Vector3 constant was not found")
    return [float(value.strip()) for value in match.group(1).split(",")]


def constant_float(source: str, name: str) -> float:
    match = re.search(rf"{re.escape(name)}\s*:=\s*(-?[0-9]+(?:\.[0-9]+)?)", source)
    if not match:
        raise ValueError(f"{name} numeric constant was not found")
    return float(match.group(1))


def main() -> int:
    if len(sys.argv) != 4:
        raise SystemExit("usage: audit_player_spawn_alignment.py GEOMETRY.json MAP_PREVIEW.gd MOVEMENT_CONFIG.gd")

    report = json.loads(Path(sys.argv[1]).read_text(encoding="utf-8"))
    preview = Path(sys.argv[2]).read_text(encoding="utf-8")
    movement = Path(sys.argv[3]).read_text(encoding="utf-8")

    spawns = [item for item in report["player_spawn_points"] if item["classname"] == "info_player_start"]
    if len(spawns) != 20:
        raise ValueError(f"Expected 20 CT spawn points, got {len(spawns)}")
    first = spawns[0]
    source_origin = first["origin_goldsrc_units"]
    source_angles = [float(value) for value in first["angles_goldsrc_degrees"].split()]
    if len(source_angles) != 3:
        raise ValueError(f"Expected pitch/yaw/roll angles, got {first['angles_goldsrc_degrees']!r}")
    source_yaw = source_angles[1]
    configured_origin = constant_vector(preview, "PLAYER_START_ORIGIN_GOLDSRC")
    configured_hull_min = constant_float(preview, "PLAYER_HULL_MIN_Z_GOLDSRC")
    configured_yaw = constant_float(preview, "PLAYER_START_YAW_GOLDSRC")
    yaw_offset = constant_float(preview, "BSP_IMPORTER_YAW_OFFSET_DEGREES")
    unit_scale = constant_float(movement, "UNIT_SCALE")

    if configured_origin != source_origin:
        raise ValueError(f"Runtime spawn origin {configured_origin} differs from BSP {source_origin}")
    if configured_yaw != source_yaw:
        raise ValueError(f"Runtime spawn yaw {configured_yaw} differs from BSP yaw {source_yaw}")
    if configured_hull_min != -36.0:
        raise ValueError(f"Expected standing hull min Z -36, got {configured_hull_min}")
    if yaw_offset != 90.0:
        raise ValueError(f"Expected importer yaw offset 90, got {yaw_offset}")
    if unit_scale != 0.025:
        raise ValueError(f"Expected measured de_dust2 map scale 0.025, got {unit_scale}")

    print("de_dust2 CT spawn alignment audit passed: 20 spawns, first origin/angles match BSP.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
