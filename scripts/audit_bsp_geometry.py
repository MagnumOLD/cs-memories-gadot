#!/usr/bin/env python3
"""Read-only structural geometry and entity audit for GoldSrc BSP30 maps."""

from __future__ import annotations

import json
import re
import struct
import sys
from collections import Counter
from pathlib import Path


def parse_entities(raw: bytes) -> list[dict[str, str]]:
    text = raw.decode("latin-1", errors="replace")
    result = []
    for block in re.findall(r"\{([^{}]*)\}", text):
        result.append(dict(re.findall(r'"([^"]+)"\s+"([^"]*)"', block)))
    return result


def inspect(path: Path) -> dict:
    data = path.read_bytes()
    if len(data) < 124:
        raise ValueError("BSP is shorter than its 124-byte header")
    version = struct.unpack_from("<i", data, 0)[0]
    if version != 30:
        raise ValueError(f"Expected GoldSrc BSP v30, got {version}")

    lumps = []
    for index in range(15):
        offset, length = struct.unpack_from("<ii", data, 4 + index * 8)
        if offset < 0 or length < 0 or offset + length > len(data):
            raise ValueError(f"Invalid lump {index}: offset={offset}, length={length}")
        lumps.append(data[offset:offset + length])

    models_raw = lumps[14]
    if len(models_raw) % 64:
        raise ValueError("Model lump has an invalid size")
    models = []
    for offset in range(0, len(models_raw), 64):
        values = struct.unpack_from("<9f4i3i", models_raw, offset)
        mins, maxs = values[0:3], values[3:6]
        first_face, face_count = values[14], values[15]
        if first_face < 0 or face_count < 0:
            raise ValueError("Model has a negative face range")
        models.append({
            "mins": [round(v, 3) for v in mins],
            "maxs": [round(v, 3) for v in maxs],
            "size": [round(maxs[i] - mins[i], 3) for i in range(3)],
            "first_face": first_face,
            "face_count": face_count,
        })

    face_count_total = len(lumps[7]) // 20
    if len(lumps[7]) % 20:
        raise ValueError("Face lump has an invalid size")
    entities = parse_entities(lumps[0])
    counts = Counter(ent.get("classname", "<missing-classname>") for ent in entities)

    spawn_points = []
    for ent in entities:
        classname = ent.get("classname", "")
        if classname not in {"info_player_start", "info_player_deathmatch"}:
            continue
        origin = ent.get("origin", "")
        try:
            values = [float(v) for v in origin.split()]
        except ValueError:
            values = []
        spawn_points.append({
            "classname": classname,
            "origin_goldsrc_units": values if len(values) == 3 else origin,
            "angles_goldsrc_degrees": ent.get("angles", ""),
        })

    brush_entities = []
    for ent in entities:
        key = ent.get("model", "")
        if not key.startswith("*"):
            continue
        try:
            index = int(key[1:])
        except ValueError:
            continue
        if not 0 <= index < len(models):
            raise ValueError(f"Entity references invalid BSP model {key}")
        classname = ent.get("classname", "")
        if classname not in {
            "func_bomb_target", "func_buyzone", "func_breakable",
            "func_door", "func_door_rotating", "func_illusionary",
        }:
            continue
        brush_entities.append({
            "classname": classname,
            "targetname": ent.get("targetname", ""),
            "model": key,
            "origin_goldsrc_units": ent.get("origin", ""),
            "bounds_raw_goldsrc_units": models[index],
        })

    return {
        "source": str(path),
        "bsp_version": version,
        "file_size_bytes": len(data),
        "world_bounds_goldsrc_units": {
            "mins": models[0]["mins"],
            "maxs": models[0]["maxs"],
            "size": models[0]["size"],
        },
        "bsp_model_count": len(models),
        "face_count": face_count_total,
        "entity_count": len(entities),
        "entity_class_counts": dict(sorted(counts.items())),
        "player_spawn_points": spawn_points,
        "important_brush_entities": brush_entities,
        "model_bounds": models,
        "interpretation_notes": [
            "All coordinates and dimensions are raw GoldSrc Units; no Godot scale factor is assumed.",
            "Brush model bounds and entity origins are reported separately because origin handling depends on the GoldSrc entity semantics.",
            "This is a structural audit only. It does not prove runtime collision, walkability, visibility, or visual correctness.",
        ],
    }


if __name__ == "__main__":
    if len(sys.argv) != 3:
        raise SystemExit("usage: audit_bsp_geometry.py INPUT.bsp OUTPUT.json")
    result = inspect(Path(sys.argv[1]))
    output = Path(sys.argv[2])
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(result, indent=2) + "\n", encoding="utf-8")
    print(json.dumps({
        "world_size_goldsrc_units": result["world_bounds_goldsrc_units"]["size"],
        "models": result["bsp_model_count"],
        "faces": result["face_count"],
        "entities": result["entity_count"],
        "spawn_points": len(result["player_spawn_points"]),
        "entity_class_counts": result["entity_class_counts"],
    }, indent=2))
    print(f"Full geometry report: {output}")
