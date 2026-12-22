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


def audit_collision_hulls(lumps: list[bytes], models: list[dict]) -> dict:
    """Validate BSP node/clipnode trees used by the four GoldSrc collision hulls."""
    planes_raw, nodes_raw, clipnodes_raw = lumps[1], lumps[5], lumps[9]
    if len(planes_raw) % 20 or len(nodes_raw) % 24 or len(clipnodes_raw) % 8:
        raise ValueError("BSP collision lump has an invalid record size")

    plane_count = len(planes_raw) // 20
    node_count = len(nodes_raw) // 24
    clipnode_count = len(clipnodes_raw) // 8
    nodes = [struct.unpack_from("<i2h6h2H", nodes_raw, offset)
             for offset in range(0, len(nodes_raw), 24)]
    clipnodes = [struct.unpack_from("<i2h", clipnodes_raw, offset)
                 for offset in range(0, len(clipnodes_raw), 8)]

    # GoldSrc CONTENTS_* terminal values range from EMPTY (-1) through LADDER (-16).
    def walk_tree(root: int, tree: list, label: str, leaf_limit: int | None = None) -> dict:
        if root < 0:
            if root < -16:
                raise ValueError(f"{label} has invalid terminal contents {root}")
            return {"visited_nodes": 0, "terminal_contents": [root], "max_depth": 0}
        visited: set[int] = set()
        active: set[int] = set()
        terminal_contents: set[int] = set()
        max_depth = 0
        stack = [(root, 0, False)]
        while stack:
            index, depth, exiting = stack.pop()
            if exiting:
                active.discard(index)
                continue
            if index < 0 or index >= len(tree):
                raise ValueError(f"{label} references node {index} outside 0..{len(tree)-1}")
            if index in active:
                raise ValueError(f"{label} contains a cycle at node {index}")
            if index in visited:
                continue
            visited.add(index)
            active.add(index)
            max_depth = max(max_depth, depth)
            record = tree[index]
            plane_index = record[0]
            if plane_index < 0 or plane_index >= plane_count:
                raise ValueError(f"{label} node {index} references invalid plane {plane_index}")
            stack.append((index, depth, True))
            for child in record[1:3]:
                if child >= 0:
                    stack.append((child, depth + 1, False))
                elif label.startswith("render hull"):
                    leaf_index = -1 - child
                    if leaf_limit is not None and leaf_index >= leaf_limit:
                        raise ValueError(f"{label} references invalid leaf {leaf_index}")
                else:
                    if child < -16:
                        raise ValueError(f"{label} has invalid terminal contents {child}")
                    terminal_contents.add(child)
        return {
            "visited_nodes": len(visited),
            "terminal_contents": sorted(terminal_contents),
            "max_depth": max_depth,
        }

    leaves_raw = lumps[10]
    if len(leaves_raw) % 28:
        raise ValueError("BSP leaf lump has an invalid record size")
    leaf_count = len(leaves_raw) // 28

    hull_reports = []
    for model_index, model in enumerate(models):
        # Headnodes are stored after mins/maxs/origin in the 64-byte dmodel record.
        model_offset = model_index * 64
        headnodes = struct.unpack_from("<4i", lumps[14], model_offset + 36)
        for hull_index, root in enumerate(headnodes):
            label = f"model {model_index} hull {hull_index}"
            if hull_index == 0:
                tree_report = walk_tree(root, nodes, "render " + label, leaf_count)
            else:
                tree_report = walk_tree(root, clipnodes, label)
            hull_reports.append({
                "model_index": model_index,
                "hull_index": hull_index,
                "headnode": root,
                **tree_report,
            })

    return {
        "plane_count": plane_count,
        "render_node_count": node_count,
        "clipnode_count": clipnode_count,
        "leaf_count": leaf_count,
        "model_hull_count": len(hull_reports),
        "hulls": hull_reports,
        "interpretation": (
            "Validates BSP plane references, render-node leaf references, clipnode references, "
            "terminal CONTENTS values, and cycles for all four hull roots of every BSP model. "
            "This is structural integrity, not a proof of player walkability or runtime collision."
        ),
    }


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

    # Derive the actual non-sky world-face bounds from BSP vertices. The world
    # model AABB also includes sky enclosure and is not a suitable scale ruler
    # after the imported sky surfaces have intentionally been removed.
    vertices_raw = lumps[3]
    edges_raw = lumps[12]
    surfedges_raw = lumps[13]
    texinfo_raw = lumps[6]
    textures_raw = lumps[2]
    if len(vertices_raw) % 12 or len(edges_raw) % 4 or len(surfedges_raw) % 4 or len(texinfo_raw) % 40:
        raise ValueError("BSP geometry lump has an invalid record size")
    vertices = [struct.unpack_from("<3f", vertices_raw, offset) for offset in range(0, len(vertices_raw), 12)]
    edges = [struct.unpack_from("<HH", edges_raw, offset) for offset in range(0, len(edges_raw), 4)]
    surfedges = [struct.unpack_from("<i", surfedges_raw, offset)[0] for offset in range(0, len(surfedges_raw), 4)]
    texinfos = [struct.unpack_from("<8fii", texinfo_raw, offset) for offset in range(0, len(texinfo_raw), 40)]

    texture_names = []
    if len(textures_raw) >= 4:
        texture_count = struct.unpack_from("<i", textures_raw, 0)[0]
        if texture_count < 0 or 4 + texture_count * 4 > len(textures_raw):
            raise ValueError("Texture lump has an invalid miptex table")
        for texture_index in range(texture_count):
            texture_offset = struct.unpack_from("<i", textures_raw, 4 + texture_index * 4)[0]
            if texture_offset < 0:
                texture_names.append("")
                continue
            if texture_offset + 16 > len(textures_raw):
                raise ValueError(f"Texture {texture_index} has an invalid miptex offset")
            raw_name = textures_raw[texture_offset:texture_offset + 16].split(bytes([0]), 1)[0]
            texture_names.append(raw_name.decode("latin-1", errors="replace").lower())

    world_first_face = models[0]["first_face"]
    world_face_end = world_first_face + models[0]["face_count"]
    if world_face_end > face_count_total:
        raise ValueError("World model face range exceeds the BSP face lump")
    non_sky_min = [float("inf")] * 3
    non_sky_max = [float("-inf")] * 3
    non_sky_face_count = 0
    sky_face_count = 0
    world_texture_counts = Counter()
    for face_index in range(world_first_face, world_face_end):
        face_offset = face_index * 20
        _plane, _side, first_edge, edge_count, texinfo_index, *_rest = struct.unpack_from("<HHiHH4Bi", lumps[7], face_offset)
        if edge_count < 3 or first_edge < 0 or first_edge + edge_count > len(surfedges):
            raise ValueError(f"World face {face_index} has an invalid surfedge range")
        if texinfo_index < 0 or texinfo_index >= len(texinfos):
            raise ValueError(f"World face {face_index} has an invalid texinfo index")
        miptex_index = texinfos[texinfo_index][8]
        texture_name = texture_names[miptex_index] if 0 <= miptex_index < len(texture_names) else ""
        world_texture_counts[texture_name or "<external-or-unknown>"] += 1
        if texture_name.startswith("sky"):
            sky_face_count += 1
            continue
        for surfedge_index in surfedges[first_edge:first_edge + edge_count]:
            edge_index = abs(surfedge_index)
            if edge_index >= len(edges):
                raise ValueError(f"World face {face_index} references invalid edge {edge_index}")
            vertex_index = edges[edge_index][0 if surfedge_index >= 0 else 1]
            if vertex_index >= len(vertices):
                raise ValueError(f"World face {face_index} references invalid vertex {vertex_index}")
            point = vertices[vertex_index]
            for axis in range(3):
                non_sky_min[axis] = min(non_sky_min[axis], point[axis])
                non_sky_max[axis] = max(non_sky_max[axis], point[axis])
        non_sky_face_count += 1

    if non_sky_face_count == 0:
        raise ValueError("No non-sky world faces were found")
    non_sky_size = [round(non_sky_max[i] - non_sky_min[i], 3) for i in range(3)]
    non_sky_bounds = {
        "mins": [round(value, 3) for value in non_sky_min],
        "maxs": [round(value, 3) for value in non_sky_max],
        "size": non_sky_size,
        "face_count": non_sky_face_count,
        "excluded_sky_face_count": sky_face_count,
    }

    collision_hull_audit = audit_collision_hulls(lumps, models)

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
        "world_non_sky_geometry_bounds_goldsrc_units": non_sky_bounds,
        "world_texture_face_counts": dict(sorted(world_texture_counts.items())),
        "bsp_model_count": len(models),
        "face_count": face_count_total,
        "entity_count": len(entities),
        "entity_class_counts": dict(sorted(counts.items())),
        "player_spawn_points": spawn_points,
        "important_brush_entities": brush_entities,
        "collision_hull_audit": collision_hull_audit,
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
        "world_non_sky_geometry_size_goldsrc_units": result["world_non_sky_geometry_bounds_goldsrc_units"]["size"],
        "non_sky_world_faces": result["world_non_sky_geometry_bounds_goldsrc_units"]["face_count"],
        "excluded_sky_world_faces": result["world_non_sky_geometry_bounds_goldsrc_units"]["excluded_sky_face_count"],
        "models": result["bsp_model_count"],
        "faces": result["face_count"],
        "entities": result["entity_count"],
        "spawn_points": len(result["player_spawn_points"]),
        "entity_class_counts": result["entity_class_counts"],
        "collision_hulls": result["collision_hull_audit"]["model_hull_count"],
        "clipnodes": result["collision_hull_audit"]["clipnode_count"],
    }, indent=2))
    print(f"Full geometry report: {output}")
