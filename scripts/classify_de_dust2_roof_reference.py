#!/usr/bin/env python3
"""Review-only classifier for the de_dust2 roof reference. Does not edit geometry."""
import argparse
import json
import math
from collections import defaultdict
from pathlib import Path

from PIL import Image, ImageDraw


def xy(point, matrix):
    x, y = float(point[0]), float(point[1])
    return (matrix[0][0] * x + matrix[0][1] * y + matrix[0][2],
            matrix[1][0] * x + matrix[1][1] * y + matrix[1][2])


def segments(vertices, matrix, closed=False):
    pairs = list(zip(vertices, vertices[1:]))
    if closed and len(vertices) > 2:
        pairs.append((vertices[-1], vertices[0]))
    return [(xy(a, matrix), xy(b, matrix)) for a, b in pairs]


def point_segment_distance(p, a, b):
    dx, dy = b[0] - a[0], b[1] - a[1]
    length = dx * dx + dy * dy
    if length <= 1e-12:
        return math.hypot(p[0] - a[0], p[1] - a[1])
    t = max(0.0, min(1.0, ((p[0] - a[0]) * dx + (p[1] - a[1]) * dy) / length))
    return math.hypot(p[0] - a[0] - t * dx, p[1] - a[1] - t * dy)


def polygon_mask(vertices, matrix, width, height):
    image = Image.new("L", (width, height), 0)
    ImageDraw.Draw(image).polygon([tuple(round(v) for v in xy(p, matrix)) for p in vertices], fill=1)
    return bytearray(image.getdata())


def connected_components(mask, width, height, min_area):
    seen = bytearray(width * height)
    result = []
    for start, value in enumerate(mask):
        if not value or seen[start]:
            continue
        seen[start] = 1
        stack, pixels = [start], []
        min_x, min_y, max_x, max_y = width, height, 0, 0
        sum_x = sum_y = 0
        while stack:
            index = stack.pop()
            x, y = index % width, index // width
            pixels.append(index)
            sum_x += x
            sum_y += y
            min_x, max_x = min(min_x, x), max(max_x, x)
            min_y, max_y = min(min_y, y), max(max_y, y)
            for ny in range(max(0, y - 1), min(height, y + 2)):
                for nx in range(max(0, x - 1), min(width, x + 2)):
                    ni = ny * width + nx
                    if mask[ni] and not seen[ni]:
                        seen[ni] = 1
                        stack.append(ni)
        if len(pixels) >= min_area:
            result.append({
                "area": len(pixels), "pixels": pixels,
                "bbox": [min_x, min_y, max_x - min_x + 1, max_y - min_y + 1],
                "center": [sum_x / len(pixels), sum_y / len(pixels)],
            })
    return sorted(result, key=lambda item: -item["area"])


def side_coverage(lines, mask, width, height):
    sides = [[], []]
    for a, b in lines:
        dx, dy = b[0] - a[0], b[1] - a[1]
        length = math.hypot(dx, dy)
        if length < 1e-6:
            continue
        nx, ny = -dy / length, dx / length
        steps = max(2, int(length / 3) + 1)
        for step in range(1, steps):
            t = step / steps
            mx, my = a[0] + dx * t, a[1] + dy * t
            for side, sign in enumerate((1.0, -1.0)):
                values = []
                for offset in (3, 4, 5):
                    x, y = round(mx + sign * nx * offset), round(my + sign * ny * offset)
                    if 0 <= x < width and 0 <= y < height:
                        values.append(mask[y * width + x])
                if values:
                    sides[side].append(sum(values) / len(values))
    fractions = [sum(v) / len(v) if v else 0.0 for v in sides]
    return min(fractions), max(fractions)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("image", type=Path)
    parser.add_argument("registration", type=Path)
    parser.add_argument("architecture_report", type=Path)
    parser.add_argument("--report", type=Path, required=True)
    parser.add_argument("--minimum-region-area", type=int, default=300)
    args = parser.parse_args()

    reg = json.loads(args.registration.read_text(encoding="utf-8"))
    arch = json.loads(args.architecture_report.read_text(encoding="utf-8"))
    full = reg["registration"]["matrix"]
    crop_x, crop_y, width, height = reg["reference"]["map_crop_xywh_px"]
    matrix = [[full[0][0], full[0][1], full[0][2] - crop_x],
              [full[1][0], full[1][1], full[1][2] - crop_y]]
    image = Image.open(args.image).convert("RGB")
    pixels = list(image.crop((crop_x, crop_y, crop_x + width, crop_y + height)).getdata())
    mask = bytearray(1 if r > 235 and g > 220 and b > 140 else 0 for r, g, b in pixels)

    open_components = arch["open_or_incomplete_upper_boundary_components"]
    open_lines, boundary_lines, candidates = [], [], []
    for index, comp in enumerate(open_components, 1):
        vertices = comp.get("ordered_boundary_vertices_goldsrc_units", [])
        lines = segments(vertices, matrix) if len(vertices) > 1 else [
            (xy(edge[0], matrix), xy(edge[1], matrix))
            for edge in comp.get("edge_segments_goldsrc_units", [])
        ]
        low, high = side_coverage(lines, mask, width, height)
        kind = ("strong_one_sided_roof_signal" if high >= .65 and low <= .20
                else "partial_or_ambiguous_roof_signal" if high >= .40
                else "weak_roof_signal")
        boundary_lines.append({
            "component": f"O{index}", "elevation_goldsrc_units": comp["elevation_goldsrc_units"],
            "edge_count": comp["edge_count"], "bounds_goldsrc_units": comp["bounds_goldsrc_units"],
            "pale_fraction_side_a": round(low, 3), "pale_fraction_side_b": round(high, 3),
            "classification": kind,
        })
        candidates.append({"id": f"O{index}", "z": comp["elevation_goldsrc_units"], "lines": lines})

    horizontal_masks = defaultdict(lambda: bytearray(width * height))
    for face in arch.get("ordinary_horizontal_faces", []):
        z = round(float(face["z"]), 3)
        face_mask = polygon_mask(face["vertices_goldsrc_units"], matrix, width, height)
        combined = horizontal_masks[z]
        for i, value in enumerate(face_mask):
            if value:
                combined[i] = 1

    closed_results = []
    for index, comp in enumerate(arch["closed_upper_perimeters"], 1):
        vertices = comp["ordered_perimeter_vertices_goldsrc_units"]
        poly = polygon_mask(vertices, matrix, width, height)
        inside = [i for i, value in enumerate(poly) if value]
        pale = sum(mask[i] for i in inside) / len(inside) if inside else 0.0
        z = round(float(comp["elevation_goldsrc_units"]), 3)
        existing = horizontal_masks.get(z, bytearray(width * height))
        covered = sum(existing[i] for i in inside) / len(inside) if inside else 0.0
        kind = "strong_missing_cap_candidate" if pale >= .50 and covered <= .05 else "manual_review"
        closed_results.append({
            "candidate": f"C{index}", "elevation_goldsrc_units": z,
            "bounds_goldsrc_units": comp["bounds_goldsrc_units"],
            "footprint_area_square_units": comp["footprint_area_square_units"],
            "target_pale_surface_fraction": round(pale, 3),
            "existing_same_height_face_fraction": round(covered, 3),
            "classification": kind,
        })
        lines = segments(vertices, matrix, closed=True)
        candidates.append({"id": f"C{index}", "z": z, "lines": lines})

    regions = connected_components(mask, width, height, args.minimum_region_area)
    roof_regions = []
    a, b, tx = matrix[0]
    c, d, ty = matrix[1]
    determinant = a * d - b * c
    for index, region in enumerate(regions, 1):
        cx, cy = region["center"]
        nearest = []
        for candidate in candidates:
            distance = min((point_segment_distance((cx, cy), p, q)
                            for p, q in candidate["lines"]), default=1e9)
            nearest.append((distance, candidate["id"], candidate["z"]))
        nearest.sort()
        best_distance, best_id, best_z = nearest[0] if nearest else (1e9, "", None)
        best_z = round(float(best_z), 3) if best_z is not None else None
        existing = horizontal_masks.get(best_z, bytearray(width * height))
        covered = sum(existing[i] for i in region["pixels"]) / len(region["pixels"])
        dx, dy = cx - tx, cy - ty
        world_x = (d * dx - b * dy) / determinant
        world_y = (-c * dx + a * dy) / determinant
        confidence = "high" if best_distance <= 15 else "medium" if best_distance <= 30 else "low"
        roof_regions.append({
            "region": index, "area_pixels": region["area"],
            "bbox_crop_px": region["bbox"], "centroid_goldsrc_xy": [round(world_x, 1), round(world_y, 1)],
            "nearest_boundary": [{"component": bid, "elevation_goldsrc_units": z, "distance_px": round(dist, 2)}
                                 for dist, bid, z in nearest[:3]],
            "height_hint_confidence": confidence,
            "existing_same_height_face_fraction": round(covered, 3),
        })

    result = {
        "status": "preliminary_visual_classification_only",
        "reference_sha256": reg["reference"]["sha256"],
        "roof_mask_rgb_threshold": [235, 220, 140],
        "minimum_region_area_pixels": args.minimum_region_area,
        "boundary_components": boundary_lines,
        "closed_perimeters": closed_results,
        "pale_surface_regions": roof_regions,
        "limitations": [
            "The pale-pixel mask is heuristic and can mistake shadows, bright ground, or wall tops for roof pixels.",
            "A boundary signal is a review candidate, not an instruction to create a roof automatically.",
            "Nearest-boundary elevation is only a hint; large regions may contain multiple heights.",
            "Final vertices must use exact BSP coordinates and be checked against existing faces and open courtyards.",
            "This script does not modify map geometry or collision.",
        ],
    }
    args.report.parent.mkdir(parents=True, exist_ok=True)
    args.report.write_text(json.dumps(result, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(json.dumps({
        "strong_one_sided_roof_boundaries": sum(x["classification"] == "strong_one_sided_roof_signal" for x in boundary_lines),
        "closed_missing_cap_candidates": sum(x["classification"] == "strong_missing_cap_candidate" for x in closed_results),
        "pale_surface_regions": len(roof_regions),
        "report": str(args.report),
    }, indent=2))


if __name__ == "__main__":
    main()
