#!/usr/bin/env python3
"""Compare imported player mesh bounds with vertices decoded from original GoldSrc MDL."""

from __future__ import annotations

import argparse
import json
import math
import struct
from pathlib import Path

HEADER_SIZE = 244
BONE_SIZE = 112
BODYPART_SIZE = 76
MODEL_SIZE = 112
MESH_SIZE = 20
MAP_SCALE = 0.025
TOLERANCE_GODOT_UNITS = 0.002
MODEL_NAMES = ("arctic", "gign", "gsg9", "guerilla", "leet", "sas", "terror", "urban", "vip")


def checked_range(data: bytes, offset: int, length: int, label: str) -> None:
    if offset < 0 or length < 0 or offset + length > len(data):
        raise ValueError(f"{label}: range {offset}+{length} lies outside the MDL ({len(data)} bytes)")


def quaternion_from_goldsrc_euler(x: float, y: float, z: float) -> tuple[float, float, float, float]:
    cx, sx = math.cos(x * 0.5), math.sin(x * 0.5)
    cy, sy = math.cos(y * 0.5), math.sin(y * 0.5)
    cz, sz = math.cos(z * 0.5), math.sin(z * 0.5)
    qx = sx * cy * cz - cx * sy * sz
    qy = cx * sy * cz + sx * cy * sz
    qz = cx * cy * sz - sx * sy * cz
    qw = cx * cy * cz + sx * sy * sz
    # GoldSrc (x, y, z, w) -> Godot (x, z, -y, w).
    return qx, qz, -qy, qw


def rotate(q: tuple[float, float, float, float], v: tuple[float, float, float]) -> tuple[float, float, float]:
    x, y, z, w = q
    vx, vy, vz = v
    tx = 2.0 * (y * vz - z * vy)
    ty = 2.0 * (z * vx - x * vz)
    tz = 2.0 * (x * vy - y * vx)
    return (
        vx + w * tx + (y * tz - z * ty),
        vy + w * ty + (z * tx - x * tz),
        vz + w * tz + (x * ty - y * tx),
    )


def multiply_quaternions(
    a: tuple[float, float, float, float],
    b: tuple[float, float, float, float],
) -> tuple[float, float, float, float]:
    ax, ay, az, aw = a
    bx, by, bz, bw = b
    return (
        aw * bx + ax * bw + ay * bz - az * by,
        aw * by - ax * bz + ay * bw + az * bx,
        aw * bz + ax * by - ay * bx + az * bw,
        aw * bw - ax * bx - ay * by - az * bz,
    )


def build_rest_bone_transforms(data: bytes) -> list[tuple[tuple[float, float, float], tuple[float, float, float, float]]]:
    bone_count, bone_offset = struct.unpack_from("<ii", data, 140)
    if not 0 < bone_count <= 128:
        raise ValueError(f"invalid bone count {bone_count}")
    checked_range(data, bone_offset, bone_count * BONE_SIZE, "bone table")

    result = []
    for index in range(bone_count):
        offset = bone_offset + index * BONE_SIZE
        parent = struct.unpack_from("<i", data, offset + 32)[0]
        values = struct.unpack_from("<6f", data, offset + 64)
        position = (values[0] * MAP_SCALE, values[2] * MAP_SCALE, -values[1] * MAP_SCALE)
        rotation = quaternion_from_goldsrc_euler(values[3], values[4], values[5])
        if parent < -1 or parent >= index:
            raise ValueError(f"bone {index}: parent {parent} is not a preceding bone or -1")
        if parent >= 0:
            parent_position, parent_rotation = result[parent]
            rotated_position = rotate(parent_rotation, position)
            position = tuple(parent_position[i] + rotated_position[i] for i in range(3))
            rotation = multiply_quaternions(parent_rotation, rotation)
        result.append((position, rotation))
    return result


def used_vertex_indices(data: bytes, model_offset: int, model: dict) -> set[int]:
    used: set[int] = set()
    mesh_count, mesh_offset = model["mesh_count"], model["mesh_offset"]
    checked_range(data, mesh_offset, mesh_count * MESH_SIZE, "mesh table")
    for mesh_index in range(mesh_count):
        mesh_record = mesh_offset + mesh_index * MESH_SIZE
        triangle_offset = struct.unpack_from("<i", data, mesh_record + 4)[0]
        if triangle_offset < 0 or triangle_offset >= len(data):
            continue
        cursor = triangle_offset
        while cursor + 2 <= len(data):
            command = struct.unpack_from("<h", data, cursor)[0]
            cursor += 2
            if command == 0:
                break
            is_fan = command < 0
            count = abs(command)
            if count <= 0 or count * 8 > len(data) - cursor:
                break
            strip = []
            for _ in range(count):
                vi, ni, _s, _t = struct.unpack_from("<4h", data, cursor)
                cursor += 8
                strip.append((vi, ni))
            for vertex in range(2, count):
                if is_fan:
                    corners = (strip[0], strip[vertex - 1], strip[vertex])
                elif vertex % 2 == 0:
                    corners = (strip[vertex - 2], strip[vertex - 1], strip[vertex])
                else:
                    corners = (strip[vertex - 1], strip[vertex - 2], strip[vertex])
                if all(
                    0 <= vi < model["vertex_count"] and 0 <= ni < model["normal_count"]
                    for vi, ni in corners
                ):
                    used.update(vi for vi, _ni in corners)
    return used


def source_visual_bounds(path: Path) -> dict:
    data = path.read_bytes()
    if len(data) < HEADER_SIZE or data[:4] != b"IDST" or struct.unpack_from("<i", data, 4)[0] != 10:
        raise ValueError(f"{path}: invalid GoldSrc MDL v10")
    bones = build_rest_bone_transforms(data)
    bodypart_count, bodypart_offset = struct.unpack_from("<ii", data, 204)
    if not 0 < bodypart_count <= 32:
        raise ValueError(f"{path}: invalid bodypart count {bodypart_count}")
    checked_range(data, bodypart_offset, bodypart_count * BODYPART_SIZE, "bodypart table")

    mins = [math.inf, math.inf, math.inf]
    maxs = [-math.inf, -math.inf, -math.inf]
    model_count = 0
    used_vertex_count = 0
    for bodypart_index in range(bodypart_count):
        bodypart = bodypart_offset + bodypart_index * BODYPART_SIZE
        model_count_in_part = struct.unpack_from("<i", data, bodypart + 64)[0]
        model_offset = struct.unpack_from("<i", data, bodypart + 72)[0]
        if model_count_in_part <= 0:
            continue
        checked_range(data, model_offset, model_count_in_part * MODEL_SIZE, "submodel table")
        for submodel_index in range(model_count_in_part):
            record = model_offset + submodel_index * MODEL_SIZE
            vertex_count = struct.unpack_from("<i", data, record + 80)[0]
            vertex_bone_offset, vertex_offset = struct.unpack_from("<ii", data, record + 84)
            normal_count = struct.unpack_from("<i", data, record + 92)[0]
            mesh_count, mesh_offset = struct.unpack_from("<ii", data, record + 72)
            model = {
                "vertex_count": vertex_count,
                "normal_count": normal_count,
                "mesh_count": mesh_count,
                "mesh_offset": mesh_offset,
            }
            if vertex_count <= 0 or mesh_count <= 0:
                continue
            checked_range(data, vertex_offset, vertex_count * 12, "vertex pool")
            checked_range(data, vertex_bone_offset, vertex_count, "vertex bone table")
            used = used_vertex_indices(data, record, model)
            if not used:
                continue
            vertices = struct.unpack_from(f"<{vertex_count * 3}f", data, vertex_offset)
            bone_indices = data[vertex_bone_offset:vertex_bone_offset + vertex_count]
            for vertex_index in used:
                source = vertices[vertex_index * 3:vertex_index * 3 + 3]
                bone_index = bone_indices[vertex_index]
                # Importer maps GoldSrc (x,y,z) to Godot (x,z,-y) before bone transform.
                local = (source[0] * MAP_SCALE, source[2] * MAP_SCALE, -source[1] * MAP_SCALE)
                if bone_index < len(bones):
                    position, rotation = bones[bone_index]
                    point = rotate(rotation, local)
                    point = tuple(position[axis] + point[axis] for axis in range(3))
                else:
                    point = local
                # GoldSrcMDL root is rotated +90 degrees around Godot Y.
                point = (point[2], point[1], -point[0])
                for axis in range(3):
                    mins[axis] = min(mins[axis], point[axis])
                    maxs[axis] = max(maxs[axis], point[axis])
                used_vertex_count += 1
            model_count += 1

    if used_vertex_count == 0:
        raise ValueError(f"{path}: no rendered triangle vertices found")
    return {
        "source_min_godot": mins,
        "source_max_godot": maxs,
        "source_size_godot": [maxs[i] - mins[i] for i in range(3)],
        "submodel_count": model_count,
        "rendered_vertex_references": used_vertex_count,
    }


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("models_dir", type=Path)
    parser.add_argument("godot_report", type=Path)
    parser.add_argument("--report", type=Path, required=True)
    parser.add_argument("--strict", action="store_true")
    args = parser.parse_args()

    godot = json.loads(args.godot_report.read_text(encoding="utf-8"))
    imported = {item["name"]: item for item in godot["models"]}
    results = []
    for name in MODEL_NAMES:
        source = source_visual_bounds(args.models_dir / name / f"{name}.mdl")
        model = imported.get(name)
        if model is None:
            raise ValueError(f"Godot mesh bounds report is missing {name}")
        errors = [
            abs(source["source_min_godot"][axis] - float(model["min_godot"][axis]))
            for axis in range(3)
        ] + [
            abs(source["source_max_godot"][axis] - float(model["max_godot"][axis]))
            for axis in range(3)
        ]
        maximum_error = max(errors)
        results.append({
            "model": name,
            **source,
            "godot_min_godot": model["min_godot"],
            "godot_max_godot": model["max_godot"],
            "maximum_bounds_error_godot_units": round(maximum_error, 6),
            "maximum_bounds_error_goldsrc_units": round(maximum_error / MAP_SCALE, 6),
            "visual_height_goldsrc_units": round(source["source_size_godot"][1] / MAP_SCALE, 3),
            "passed": maximum_error <= TOLERANCE_GODOT_UNITS,
        })

    report = {
        "scale": MAP_SCALE,
        "tolerance_godot_units": TOLERANCE_GODOT_UNITS,
        "comparison": "Rendered source MDL triangle vertices transformed through original bone default/rest transforms and GoldSrc-to-Godot coordinate conversion versus imported MeshInstance3D AABBs.",
        "models": results,
        "all_visual_mesh_bounds_match": all(item["passed"] for item in results),
        "maximum_bounds_error_godot_units": max(item["maximum_bounds_error_godot_units"] for item in results),
        "limitations": [
            "This compares bind/rest-pose rendered mesh bounds, not animated pose envelopes.",
            "It does not prove visual appearance, texture correctness, or animation frame-by-frame equivalence.",
        ],
    }
    args.report.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(report, indent=2))
    if args.strict and not report["all_visual_mesh_bounds_match"]:
        failed = [item["model"] for item in results if not item["passed"]]
        raise ValueError(f"Imported visual mesh bounds differ from source MDL: {failed}")
    print("Classic player visual mesh bounds audit passed." if report["all_visual_mesh_bounds_match"] else "Classic player visual mesh bounds differences reported.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
