#!/usr/bin/env python3
"""Audit the Source NAV v5 graph used by de_dust2 and test player-spawn routes."""

from __future__ import annotations

import json
import math
import struct
import sys
from collections import deque
from pathlib import Path

from audit_bsp_geometry import parse_entities


class BinaryReader:
    def __init__(self, data: bytes, label: str) -> None:
        self.data = data
        self.label = label
        self.offset = 0

    def unpack(self, fmt: str):
        size = struct.calcsize(fmt)
        if self.offset + size > len(self.data):
            raise ValueError(
                f"{self.label} is truncated at byte {self.offset} "
                f"(need {size}, have {len(self.data) - self.offset})"
            )
        values = struct.unpack_from(fmt, self.data, self.offset)
        self.offset += size
        return values[0] if len(values) == 1 else values

    def bytes(self, count: int) -> bytes:
        if count < 0 or self.offset + count > len(self.data):
            raise ValueError(f"{self.label} has an invalid byte range at {self.offset}: {count}")
        value = self.data[self.offset:self.offset + count]
        self.offset += count
        return value


def parse_nav(path: Path, bsp_size: int) -> dict:
    reader = BinaryReader(path.read_bytes(), "NAV")
    magic = reader.unpack("<I")
    if magic != 0xFEEDFACE:
        raise ValueError(f"Invalid NAV magic: 0x{magic:08x}")
    version = reader.unpack("<I")
    if version != 5:
        raise ValueError(f"Expected CS 1.6/Source NAV version 5, got {version}")
    stored_bsp_size = reader.unpack("<I")
    if stored_bsp_size != bsp_size:
        raise ValueError(
            f"NAV was built for a {stored_bsp_size}-byte BSP, current BSP is {bsp_size} bytes"
        )

    place_count = reader.unpack("<H")
    if place_count > 1024:
        raise ValueError(f"Implausible NAV place count: {place_count}")
    places = ["<unassigned>"]
    for index in range(place_count):
        name_length = reader.unpack("<H")
        if not 1 <= name_length <= 255:
            raise ValueError(f"Place {index + 1} has invalid name length {name_length}")
        raw_name = reader.bytes(name_length)
        if raw_name[-1] != 0:
            raise ValueError(f"Place {index + 1} name is not null-terminated")
        name = raw_name[:-1].decode("latin-1")
        if not name or name in places:
            raise ValueError(f"Place directory contains an empty or duplicate name: {name!r}")
        places.append(name)

    area_count = reader.unpack("<I")
    if not 1 <= area_count <= 100000:
        raise ValueError(f"Implausible NAV area count: {area_count}")

    areas = []
    area_ids = set()
    hiding_spot_ids = set()
    for area_index in range(area_count):
        area_id = reader.unpack("<I")
        if area_id == 0 or area_id in area_ids:
            raise ValueError(f"NAV area {area_index} has a zero or duplicate ID: {area_id}")
        area_ids.add(area_id)

        attributes = reader.unpack("<B")
        corners = reader.unpack("<8f")
        if not all(math.isfinite(value) for value in corners):
            raise ValueError(f"NAV area {area_id} has non-finite corner coordinates")
        lo_x, lo_y, lo_z, hi_x, hi_y, hi_z, ne_z, sw_z = corners
        if lo_x >= hi_x or lo_y >= hi_y:
            raise ValueError(f"NAV area {area_id} has a zero or inverted XY extent")

        connections = []
        for direction in range(4):
            connection_count = reader.unpack("<I")
            if connection_count > area_count:
                raise ValueError(
                    f"NAV area {area_id} direction {direction} has {connection_count} connections"
                )
            connections.append([reader.unpack("<I") for _ in range(connection_count)])

        hiding_count = reader.unpack("<B")
        hiding_spots = []
        for _ in range(hiding_count):
            spot_id = reader.unpack("<I")
            position = reader.unpack("<3f")
            flags = reader.unpack("<B")
            if spot_id in hiding_spot_ids:
                raise ValueError(f"NAV has a duplicate hiding-spot ID: {spot_id}")
            if not all(math.isfinite(value) for value in position):
                raise ValueError(f"Hiding spot {spot_id} has non-finite coordinates")
            hiding_spot_ids.add(spot_id)
            hiding_spots.append(spot_id)

        approach_count = reader.unpack("<B")
        approaches = []
        for _ in range(approach_count):
            here = reader.unpack("<I")
            previous = reader.unpack("<I")
            previous_traverse = reader.unpack("<B")
            following = reader.unpack("<I")
            following_traverse = reader.unpack("<B")
            approaches.extend((here, previous, following))

        encounter_count = reader.unpack("<I")
        if encounter_count > 100000:
            raise ValueError(f"NAV area {area_id} has implausible encounter count {encounter_count}")
        encounters = []
        for _ in range(encounter_count):
            from_area = reader.unpack("<I")
            from_direction = reader.unpack("<B")
            to_area = reader.unpack("<I")
            to_direction = reader.unpack("<B")
            spot_count = reader.unpack("<B")
            spot_ids = []
            for _ in range(spot_count):
                spot_ids.append(reader.unpack("<I"))
                reader.unpack("<B")  # Normalized position along the encounter path.
            if from_direction > 3 or to_direction > 3:
                raise ValueError(f"NAV area {area_id} has an invalid encounter direction")
            encounters.append((from_area, to_area, spot_ids))

        place_index = reader.unpack("<H")
        if place_index >= len(places):
            raise ValueError(f"NAV area {area_id} references missing place index {place_index}")

        areas.append({
            "id": area_id,
            "attributes": attributes,
            "corners": corners,
            "connections": connections,
            "approaches": approaches,
            "encounters": encounters,
            "place": places[place_index],
            "center": (
                (lo_x + hi_x) * 0.5,
                (lo_y + hi_y) * 0.5,
                (lo_z + hi_z + ne_z + sw_z) * 0.25,
            ),
        })

    if reader.offset != len(reader.data):
        raise ValueError(
            f"NAV has {len(reader.data) - reader.offset} unexplained trailing bytes "
            f"after {area_count} areas"
        )

    for area in areas:
        area_id = area["id"]
        for direction, direction_connections in enumerate(area["connections"]):
            seen_connections = set()
            for target_id in direction_connections:
                if target_id not in area_ids:
                    raise ValueError(f"NAV area {area_id} connects to missing area {target_id}")
                if target_id == area_id:
                    raise ValueError(f"NAV area {area_id} has a self-connection")
                if target_id in seen_connections:
                    raise ValueError(
                        f"NAV area {area_id} direction {direction} contains duplicate connection to {target_id}"
                    )
                seen_connections.add(target_id)
        for reference in area["approaches"]:
            if reference and reference not in area_ids:
                raise ValueError(f"NAV area {area_id} approach references missing area {reference}")
        for from_area, to_area, spot_ids in area["encounters"]:
            if from_area not in area_ids or to_area not in area_ids:
                raise ValueError(f"NAV area {area_id} encounter references a missing area")
            for spot_id in spot_ids:
                if spot_id not in hiding_spot_ids:
                    raise ValueError(f"NAV area {area_id} encounter references missing hiding spot {spot_id}")

    return {
        "version": version,
        "stored_bsp_size_bytes": stored_bsp_size,
        "place_names": places[1:],
        "areas": areas,
        "area_count": area_count,
        "hiding_spot_count": len(hiding_spot_ids),
        "connection_count": sum(
            len(direction_connections)
            for area in areas
            for direction_connections in area["connections"]
        ),
        "approach_count": sum(len(area["approaches"]) // 3 for area in areas),
        "encounter_count": sum(len(area["encounters"]) for area in areas),
    }


def parse_spawns(bsp_path: Path) -> list[dict]:
    data = bsp_path.read_bytes()
    if len(data) < 124:
        raise ValueError("BSP is shorter than its 124-byte header")
    version = struct.unpack_from("<i", data, 0)[0]
    if version != 30:
        raise ValueError(f"Expected GoldSrc BSP v30, got {version}")
    entity_offset, entity_length = struct.unpack_from("<ii", data, 4)
    if entity_offset < 0 or entity_length < 0 or entity_offset + entity_length > len(data):
        raise ValueError("BSP entity lump has an invalid range")
    entities = parse_entities(data[entity_offset:entity_offset + entity_length])
    spawns = []
    for entity in entities:
        classname = entity.get("classname", "")
        if classname not in {"info_player_start", "info_player_deathmatch"}:
            continue
        try:
            origin = [float(value) for value in entity.get("origin", "").split()]
        except ValueError as error:
            raise ValueError(f"Invalid {classname} origin: {entity.get('origin')!r}") from error
        if len(origin) != 3 or not all(math.isfinite(value) for value in origin):
            raise ValueError(f"Invalid {classname} origin: {entity.get('origin')!r}")
        spawns.append({
            "team": "CT" if classname == "info_player_start" else "T",
            "origin": origin,
        })
    return spawns


def nearest_area(point: list[float], areas: list[dict]) -> tuple[dict, float, list[float]]:
    best_area = None
    best_distance = math.inf
    best_surface_point = None
    for area in areas:
        lo_x, lo_y, lo_z, hi_x, hi_y, hi_z, ne_z, sw_z = area["corners"]
        x = min(max(point[0], lo_x), hi_x)
        y = min(max(point[1], lo_y), hi_y)
        u = (x - lo_x) / (hi_x - lo_x)
        v = (y - lo_y) / (hi_y - lo_y)
        surface_z = (
            (1.0 - u) * (1.0 - v) * lo_z
            + u * (1.0 - v) * ne_z
            + u * v * hi_z
            + (1.0 - u) * v * sw_z
        )
        surface_point = [x, y, surface_z]
        distance = math.dist(point, surface_point)
        if distance < best_distance:
            best_area = area
            best_distance = distance
            best_surface_point = surface_point
    if best_area is None or best_surface_point is None:
        raise ValueError("NAV contains no areas")
    return best_area, best_distance, best_surface_point


def nav_surface_height(area: dict, x: float, y: float) -> float:
    lo_x, lo_y, lo_z, hi_x, hi_y, hi_z, ne_z, sw_z = area["corners"]
    u = min(max((x - lo_x) / (hi_x - lo_x), 0.0), 1.0)
    v = min(max((y - lo_y) / (hi_y - lo_y), 0.0), 1.0)
    return (
        (1.0 - u) * (1.0 - v) * lo_z
        + u * (1.0 - v) * ne_z
        + u * v * hi_z
        + (1.0 - u) * v * sw_z
    )


def nav_portal(source: dict, target: dict) -> list[float]:
    """Return a point on the shared edge, at the source area's floor height."""
    a = source["corners"]
    b = target["corners"]
    # Some original NAV links bridge small gaps between adjacent area bounds.
    # Keep the tolerance explicit and limited to 16 GoldSrc Units.
    epsilon = 16.0
    if abs(a[3] - b[0]) <= epsilon or abs(b[3] - a[0]) <= epsilon:
        x = (a[3] + b[0]) * 0.5 if abs(a[3] - b[0]) <= epsilon else (b[3] + a[0]) * 0.5
        lo_y = max(a[1], b[1])
        hi_y = min(a[4], b[4])
        if lo_y <= hi_y:
            y = (lo_y + hi_y) * 0.5
            return [x, y, nav_surface_height(source, x, y)]
    if abs(a[4] - b[1]) <= epsilon or abs(b[4] - a[1]) <= epsilon:
        y = (a[4] + b[1]) * 0.5 if abs(a[4] - b[1]) <= epsilon else (b[4] + a[1]) * 0.5
        lo_x = max(a[0], b[0])
        hi_x = min(a[3], b[3])
        if lo_x <= hi_x:
            x = (lo_x + hi_x) * 0.5
            return [x, y, nav_surface_height(source, x, y)]
    raise ValueError(
        f"NAV-connected areas {source['id']} and {target['id']} do not share an edge"
    )


def shortest_route(start_id: int, target_ids: set[int], adjacency: dict[int, list[int]], by_id: dict[int, dict]):
    queue = deque([start_id])
    previous = {start_id: None}
    target_id = None
    while queue:
        area_id = queue.popleft()
        if area_id in target_ids:
            target_id = area_id
            break
        for neighbor in adjacency[area_id]:
            if neighbor not in previous:
                previous[neighbor] = area_id
                queue.append(neighbor)
    if target_id is None:
        return None

    path = []
    cursor = target_id
    while cursor is not None:
        path.append(cursor)
        cursor = previous[cursor]
    path.reverse()
    length = sum(
        math.dist(by_id[path[index - 1]]["center"], by_id[path[index]]["center"])
        for index in range(1, len(path))
    )
    portal_path = [
        nav_portal(by_id[path[index - 1]], by_id[path[index]])
        for index in range(1, len(path))
    ]
    portal_path.append(list(by_id[path[-1]]["center"]))
    return {
        "hops": len(path) - 1,
        "approximate_length_goldsrc_units": round(length, 2),
        "start_area": path[0],
        "target_area": path[-1],
        "area_path": path,
        "center_path_goldsrc_units": [
            [round(value, 3) for value in by_id[area_id]["center"]]
            for area_id in path
        ],
        "portal_path_goldsrc_units": [
            [round(value, 3) for value in point]
            for point in portal_path
        ],
    }


def graph_components(areas: list[dict], adjacency: dict[int, list[int]]) -> list[int]:
    undirected = {area["id"]: set(adjacency[area["id"]]) for area in areas}
    for source, targets in adjacency.items():
        for target in targets:
            undirected[target].add(source)
    visited = set()
    sizes = []
    for area in areas:
        area_id = area["id"]
        if area_id in visited:
            continue
        queue = [area_id]
        visited.add(area_id)
        for current in queue:
            for neighbor in undirected[current]:
                if neighbor not in visited:
                    visited.add(neighbor)
                    queue.append(neighbor)
        sizes.append(len(queue))
    return sorted(sizes, reverse=True)


def audit(nav_path: Path, bsp_path: Path) -> dict:
    bsp_data = bsp_path.read_bytes()
    nav = parse_nav(nav_path, len(bsp_data))
    spawns = parse_spawns(bsp_path)
    by_id = {area["id"]: area for area in nav["areas"]}
    adjacency = {
        area["id"]: sorted({target for direction in area["connections"] for target in direction})
        for area in nav["areas"]
    }

    ct_spawns = [spawn for spawn in spawns if spawn["team"] == "CT"]
    t_spawns = [spawn for spawn in spawns if spawn["team"] == "T"]
    if len(ct_spawns) != 20 or len(t_spawns) != 20:
        raise ValueError(f"Expected 20 CT and 20 T spawns, got {len(ct_spawns)} CT and {len(t_spawns)} T")

    bombsite_areas = {
        place: {area["id"] for area in nav["areas"] if area["place"] == place}
        for place in ("BombsiteA", "BombsiteB")
    }
    for place, area_ids in bombsite_areas.items():
        if not area_ids:
            raise ValueError(f"NAV has no areas assigned to {place}")

    spawn_results = []
    route_summary = {}
    for team, team_spawns in (("CT", ct_spawns), ("T", t_spawns)):
        per_site = {"BombsiteA": [], "BombsiteB": []}
        nearest_distances = []
        for index, spawn in enumerate(team_spawns):
            # GoldSrc player origin is the center of the 32x32x72 hull; NAV surfaces
            # describe the floor, so compare against the feet position (origin.z - 36).
            feet_origin = [spawn["origin"][0], spawn["origin"][1], spawn["origin"][2] - 36.0]
            area, distance, surface_point = nearest_area(feet_origin, nav["areas"])
            nearest_distances.append(distance)
            if distance > 32.0:
                raise ValueError(
                    f"{team} spawn {index + 1} feet are {distance:.2f} GoldSrc units "
                    "from the nearest NAV area (maximum 32)"
                )
            routes = {}
            for site, targets in bombsite_areas.items():
                route = shortest_route(area["id"], targets, adjacency, by_id)
                if route is None:
                    raise ValueError(
                        f"{team} spawn {index + 1} (area {area['id']}) cannot reach {site}"
                    )
                routes[site] = route
                per_site[site].append(route)
            spawn_results.append({
                "team": team,
                "spawn_index": index + 1,
                "origin_goldsrc_units": spawn["origin"],
                "feet_origin_goldsrc_units": feet_origin,
                "nearest_nav_surface_point_goldsrc_units": [round(value, 3) for value in surface_point],
                "nearest_area_id": area["id"],
                "nearest_area_place": area["place"],
                "nearest_nav_surface_distance_goldsrc_units": round(distance, 2),
                "routes": routes,
            })
        route_summary[team] = {
            "spawn_count": len(team_spawns),
            "all_spawns_reach_both_bombsites": True,
            "nearest_nav_surface_distance_goldsrc_units": {
                "minimum": round(min(nearest_distances), 2),
                "maximum": round(max(nearest_distances), 2),
            },
            "routes": {
                site: {
                    "successful_spawn_routes": len(routes),
                    "minimum_hops": min(route["hops"] for route in routes),
                    "maximum_hops": max(route["hops"] for route in routes),
                    "minimum_approximate_length_goldsrc_units": min(
                        route["approximate_length_goldsrc_units"] for route in routes
                    ),
                    "maximum_approximate_length_goldsrc_units": max(
                        route["approximate_length_goldsrc_units"] for route in routes
                    ),
                }
                for site, routes in per_site.items()
            },
        }

    directed_edges = nav["connection_count"]
    reciprocal_edges = sum(
        1
        for source, targets in adjacency.items()
        for target in targets
        if source in adjacency[target]
    )
    return {
        "status": "passed",
        "source_nav": str(nav_path),
        "source_bsp": str(bsp_path),
        "nav_version": nav["version"],
        "nav_bsp_size_matches_source": nav["stored_bsp_size_bytes"] == len(bsp_data),
        "bsp_size_bytes": len(bsp_data),
        "place_names": nav["place_names"],
        "area_count": nav["area_count"],
        "directed_connection_count": directed_edges,
        "reciprocal_directed_connection_count": reciprocal_edges,
        "non_reciprocal_directed_connection_count": directed_edges - reciprocal_edges,
        "hiding_spot_count": nav["hiding_spot_count"],
        "approach_count": nav["approach_count"],
        "encounter_count": nav["encounter_count"],
        "weakly_connected_component_sizes": graph_components(nav["areas"], adjacency),
        "spawn_to_bombsite_route_checks": route_summary,
        "spawn_routes": spawn_results,
        "limitations": [
            "This validates the original NAV graph and connectivity from every BSP player spawn to both bombsite regions.",
            "NAV connectivity is not proof that the Godot collision geometry is physically walkable or that CS 1.6 movement can traverse every route.",
            "The nearest-area check converts the GoldSrc player origin to feet using the original -36 Unit hull minimum, then compares it to the NAV area's bilinearly interpolated surface with a 32 Unit tolerance (the player hull width).",
        ],
    }


if __name__ == "__main__":
    if len(sys.argv) != 4:
        raise SystemExit(
            "usage: audit_cs16_nav_routes.py INPUT.nav INPUT.bsp OUTPUT.json"
        )
    result = audit(Path(sys.argv[1]), Path(sys.argv[2]))
    output = Path(sys.argv[3])
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(result, indent=2) + "\n", encoding="utf-8")
    print(json.dumps({
        "status": result["status"],
        "nav_areas": result["area_count"],
        "directed_connections": result["directed_connection_count"],
        "weak_components": result["weakly_connected_component_sizes"],
        "ct_spawns_reach_both_sites": result["spawn_to_bombsite_route_checks"]["CT"]["all_spawns_reach_both_bombsites"],
        "t_spawns_reach_both_sites": result["spawn_to_bombsite_route_checks"]["T"]["all_spawns_reach_both_bombsites"],
    }, indent=2))
    print(f"CS16 NAV route audit saved: {output}")
