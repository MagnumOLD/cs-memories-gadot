#!/usr/bin/env python3
"""Audit closed upper wall boundaries using ordinary GoldSrc BSP geometry only.

The script never uses sky faces, sky-brush bounds, or sky collision to place
candidate caps. Results are candidates for architectural review, not automatic
proof that a roof is missing. It does not modify map geometry or collision.
"""
from __future__ import annotations

import argparse
import json
import struct
from collections import defaultdict
from pathlib import Path


def parse_bsp(path: Path, tolerance: float) -> dict:
    data = path.read_bytes()
    if len(data) < 124 or struct.unpack_from("<i", data, 0)[0] != 30:
        raise ValueError("Expected GoldSrc BSP version 30")
    lumps = []
    for index in range(15):
        offset, size = struct.unpack_from("<ii", data, 4 + index * 8)
        if offset < 0 or size < 0 or offset + size > len(data):
            raise ValueError(f"Invalid BSP lump {index}")
        lumps.append(data[offset:offset + size])

    vertices = [struct.unpack_from("<3f", lumps[3], o)
                for o in range(0, len(lumps[3]), 12)]
    planes = [struct.unpack_from("<4f", lumps[1], o)
              for o in range(0, len(lumps[1]), 20)]
    edges = [struct.unpack_from("<HH", lumps[12], o)
             for o in range(0, len(lumps[12]), 4)]
    surfedges = [struct.unpack_from("<i", lumps[13], o)[0]
                 for o in range(0, len(lumps[13]), 4)]
    texinfos = [struct.unpack_from("<8fii", lumps[6], o)
                for o in range(0, len(lumps[6]), 40)]
    texture_lump = lumps[2]
    texture_count = struct.unpack_from("<i", texture_lump, 0)[0]
    if texture_count < 0 or 4 + texture_count * 4 > len(texture_lump):
        raise ValueError("Invalid BSP texture table")
    texture_names = []
    for index in range(texture_count):
        offset = struct.unpack_from("<i", texture_lump, 4 + index * 4)[0]
        texture_names.append(
            texture_lump[offset:offset + 16].split(b"\0", 1)[0].decode("latin-1").lower()
            if offset >= 0 else ""
        )

    world = struct.unpack_from("<9f4i3i", lumps[14], 0)
    first_face, face_count = world[14], world[15]
    total_faces = len(lumps[7]) // 20
    if first_face < 0 or face_count < 0 or first_face + face_count > total_faces:
        raise ValueError("Invalid world-model face range")

    edge_faces = defaultdict(list)
    ordinary_faces = 0
    horizontal_faces = []
    for face_id in range(first_face, first_face + face_count):
        plane_id, side, first_edge, edge_count, texinfo_id = struct.unpack_from(
            "<HHiHH", lumps[7], face_id * 20
        )
        if edge_count < 3 or first_edge < 0 or first_edge + edge_count > len(surfedges):
            raise ValueError(f"Invalid surfedge range on face {face_id}")
        if plane_id >= len(planes) or texinfo_id >= len(texinfos):
            raise ValueError(f"Invalid plane/texinfo on face {face_id}")
        texture_id = texinfos[texinfo_id][8]
        texture = texture_names[texture_id] if 0 <= texture_id < len(texture_names) else ""
        if texture.startswith("sky"):
            continue

        normal = planes[plane_id][:3]
        if side:
            normal = tuple(-value for value in normal)
        vertex_ids = []
        for signed_edge in surfedges[first_edge:first_edge + edge_count]:
            edge_id = abs(signed_edge)
            if edge_id >= len(edges):
                raise ValueError(f"Invalid edge on face {face_id}")
            a, b = edges[edge_id]
            vertex_ids.append(a if signed_edge >= 0 else b)
        points = [vertices[index] for index in vertex_ids]
        z_min = min(point[2] for point in points)
        z_max = max(point[2] for point in points)
        if abs(normal[2]) > 0.9 and z_max - z_min <= tolerance:
            horizontal_faces.append({
                "z": sum(point[2] for point in points) / len(points),
                "mins": [min(p[axis] for p in points) for axis in range(3)],
                "maxs": [max(p[axis] for p in points) for axis in range(3)],
                "face": face_id,
                "texture_name": texture,
                "texinfo_index": texinfo_id,
                "texture_mapping": {
                    "s_axis": [round(value, 6) for value in texinfos[texinfo_id][0:3]],
                    "s_offset": round(texinfos[texinfo_id][3], 6),
                    "t_axis": [round(value, 6) for value in texinfos[texinfo_id][4:7]],
                    "t_offset": round(texinfos[texinfo_id][7], 6),
                },
                "vertices_goldsrc_units": [
                    [round(value, 3) for value in point] for point in points
                ],
            })
        face = {
            "id": face_id,
            "normal": normal,
            "z_max": z_max,
            "texture_name": texture,
            "texinfo_index": texinfo_id,
        }
        for a, b in zip(vertex_ids, vertex_ids[1:] + vertex_ids[:1]):
            edge_faces[tuple(sorted((a, b)))].append(face)
        ordinary_faces += 1

    all_vertical_top_edges = []
    for (a, b), adjacent in edge_faces.items():
        pa, pb = vertices[a], vertices[b]
        if abs(pa[2] - pb[2]) > tolerance:
            continue
        z = (pa[2] + pb[2]) * 0.5
        matching = [
            face for face in adjacent
            if abs(face["normal"][2]) <= 0.25
            and abs(z - face["z_max"]) <= tolerance
        ]
        if not matching:
            continue
        all_vertical_top_edges.append({
            "a": a,
            "b": b,
            "z": round(z, 3),
            "vertices_goldsrc_units": [
                [round(value, 3) for value in pa],
                [round(value, 3) for value in pb],
            ],
            "adjacent_face_indices": sorted({face["id"] for face in matching}),
            "texture_names": sorted({face["texture_name"] for face in matching}),
            "texinfo_indices": sorted({face["texinfo_index"] for face in matching}),
        })

    top_edges = []
    for (a, b), adjacent in edge_faces.items():
        if len(adjacent) != 1 or abs(adjacent[0]["normal"][2]) > 0.25:
            continue
        pa, pb = vertices[a], vertices[b]
        if abs(pa[2] - pb[2]) > tolerance:
            continue
        z = (pa[2] + pb[2]) * 0.5
        if abs(z - adjacent[0]["z_max"]) <= tolerance:
            top_edges.append({"a": a, "b": b, "z": z, "face": adjacent[0]["id"]})

    by_height = defaultdict(list)
    for edge in top_edges:
        by_height[round(edge["z"] / tolerance)].append(edge)

    closed, incomplete = [], []
    for group in by_height.values():
        adjacency = defaultdict(list)
        for edge_index, edge in enumerate(group):
            adjacency[edge["a"]].append(edge_index)
            adjacency[edge["b"]].append(edge_index)
        seen = set()
        for start in range(len(group)):
            if start in seen:
                continue
            stack, component = [start], []
            seen.add(start)
            while stack:
                edge_index = stack.pop()
                component.append(group[edge_index])
                edge = group[edge_index]
                for vertex_id in (edge["a"], edge["b"]):
                    for neighbor in adjacency[vertex_id]:
                        if neighbor not in seen:
                            seen.add(neighbor)
                            stack.append(neighbor)

            vertex_ids = {v for edge in component for v in (edge["a"], edge["b"])}
            points = [vertices[v] for v in vertex_ids]
            mins = [round(min(p[i] for p in points), 3) for i in range(3)]
            maxs = [round(max(p[i] for p in points), 3) for i in range(3)]
            report = {
                "elevation_goldsrc_units": round(sum(e["z"] for e in component) / len(component), 3),
                "edge_count": len(component),
                "vertex_count": len(vertex_ids),
                "bounds_goldsrc_units": {"mins": mins, "maxs": maxs},
                "source_face_indices": sorted({e["face"] for e in component}),
                # Keep the actual source geometry in the report so each chain can be
                # registered and reviewed without reconstructing it from a screenshot.
                "edge_segments_goldsrc_units": [
                    [
                        [round(value, 3) for value in vertices[edge["a"]]],
                        [round(value, 3) for value in vertices[edge["b"]]],
                    ]
                    for edge in component
                ],
            }
            component_adjacency = defaultdict(list)
            for edge_index, edge in enumerate(component):
                component_adjacency[edge["a"]].append(edge_index)
                component_adjacency[edge["b"]].append(edge_index)
            endpoints = [v for v in vertex_ids if len(component_adjacency[v]) == 1]
            is_simple_open_chain = (
                len(endpoints) == 2
                and all(len(component_adjacency[v]) <= 2 for v in vertex_ids)
            )
            if is_simple_open_chain:
                current_vertex = endpoints[0]
                ordered_chain = [current_vertex]
                used_chain_edges = set()
                while True:
                    options = [
                        edge_index for edge_index in component_adjacency[current_vertex]
                        if edge_index not in used_chain_edges
                    ]
                    if not options:
                        break
                    edge_index = options[0]
                    used_chain_edges.add(edge_index)
                    edge = component[edge_index]
                    current_vertex = (
                        edge["b"] if edge["a"] == current_vertex else edge["a"]
                    )
                    ordered_chain.append(current_vertex)
                if len(used_chain_edges) == len(component):
                    report["ordered_boundary_vertices_goldsrc_units"] = [
                        [round(value, 3) for value in vertices[vertex_id]]
                        for vertex_id in ordered_chain
                    ]
            is_cycle = len(component) >= 3 and all(len(adjacency[v]) == 2 for v in vertex_ids)
            if is_cycle:
                first_vertex = component[0]["a"]
                current = first_vertex
                ordered, used = [first_vertex], set()
                while True:
                    options = [i for i in adjacency[current] if i not in used]
                    if not options:
                        break
                    edge_index = options[0]
                    used.add(edge_index)
                    edge = group[edge_index]
                    current = edge["b"] if edge["a"] == current else edge["a"]
                    if current == first_vertex:
                        break
                    ordered.append(current)
                is_cycle = current == first_vertex and len(used) == len(component)
            if is_cycle:
                polygon = [vertices[v] for v in ordered]
                area = abs(sum(
                    polygon[i][0] * polygon[(i + 1) % len(polygon)][1]
                    - polygon[(i + 1) % len(polygon)][0] * polygon[i][1]
                    for i in range(len(polygon))
                )) * 0.5
                report["footprint_area_square_units"] = round(area, 3)
                report["ordered_perimeter_vertices_goldsrc_units"] = [
                    [round(value, 3) for value in point] for point in polygon
                ]
                report["same_level_ordinary_horizontal_face_bbox_overlaps"] = [
                    face["face"] for face in horizontal_faces
                    if abs(face["z"] - report["elevation_goldsrc_units"]) <= tolerance
                    and all(face["maxs"][axis] >= mins[axis] and face["mins"][axis] <= maxs[axis]
                            for axis in (0, 1))
                ]
                closed.append(report)
            else:
                report["closed"] = False
                report["non_two_degree_vertex_count"] = sum(
                    len(adjacency[v]) != 2 for v in vertex_ids
                )
                incomplete.append(report)

    closed.sort(key=lambda item: (-item["elevation_goldsrc_units"], -item["footprint_area_square_units"]))
    return {
        "source": path.name,
        "bsp_version": 30,
        "method": "ordinary world faces only; shared-edge topology; upper edges of near-vertical faces",
        "ordinary_world_face_count": ordinary_faces,
        "ordinary_horizontal_face_count": len(horizontal_faces),
        "upper_boundary_edge_count": len(top_edges),
        "all_vertical_top_edge_count": len(all_vertical_top_edges),
        "all_vertical_top_edges": all_vertical_top_edges,
        "closed_upper_perimeter_count": len(closed),
        "closed_upper_perimeters": closed,
        "open_or_incomplete_upper_boundary_components": incomplete,
        "ordinary_horizontal_faces": horizontal_faces,
        "limitations": [
            "A closed upper wall perimeter is a candidate opening, not proof that a roof is required.",
            "Intentional courtyards, wells, towers, and open structures need architectural review.",
            "Sky geometry, sky-brush bounds, and sky collision are not used to locate or size candidates.",
            "This audit does not modify map geometry or collision.",
        ],
    }


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("bsp", type=Path)
    parser.add_argument("--report", type=Path, required=True)
    parser.add_argument("--height-tolerance", type=float, default=0.05)
    args = parser.parse_args()
    result = parse_bsp(args.bsp, args.height_tolerance)
    args.report.write_text(json.dumps(result, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(json.dumps({
        "closed_upper_perimeter_count": result["closed_upper_perimeter_count"],
        "upper_boundary_edge_count": result["upper_boundary_edge_count"],
        "report": str(args.report),
    }, indent=2))


if __name__ == "__main__":
    main()
