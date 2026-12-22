#!/usr/bin/env python3
"""Generate hole-preserving candidate roof rectangles from the approved de_dust2 reference."""
import argparse
import hashlib
import json
import math
from collections import Counter, defaultdict
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

INCLUDED_OPEN_COMPONENTS = {1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 12, 13, 15, 20, 23}
DISTANCE_LIMIT_PX = 55.0


def transform(point, matrix):
    x, y = point
    return (matrix[0][0] * x + matrix[0][1] * y + matrix[0][2],
            matrix[1][0] * x + matrix[1][1] * y + matrix[1][2])


def make_segment(a, b, z, component_id):
    dx, dy = b[0] - a[0], b[1] - a[1]
    length_sq = dx * dx + dy * dy
    return (a[0], a[1], b[0], b[1], z, component_id,
            min(a[0], b[0]), max(a[0], b[0]), min(a[1], b[1]), max(a[1], b[1]),
            dx, dy, length_sq)


def segment_distance(px, py, segment):
    ax, ay, bx, by, _z, _cid, min_x, max_x, min_y, max_y, dx, dy, length_sq = segment
    qx = max(min_x - px, 0.0, px - max_x)
    qy = max(min_y - py, 0.0, py - max_y)
    if qx * qx + qy * qy > DISTANCE_LIMIT_PX * DISTANCE_LIMIT_PX:
        return DISTANCE_LIMIT_PX + 1.0
    if length_sq <= 1e-12:
        return math.hypot(px - ax, py - ay)
    t = max(0.0, min(1.0, ((px - ax) * dx + (py - ay) * dy) / length_sq))
    return math.hypot(px - ax - t * dx, py - ay - t * dy)


def row_runs(row, width):
    runs = []
    x = 0
    while x < width:
        z = row[x]
        if z is None:
            x += 1
            continue
        x0 = x
        x += 1
        while x < width and row[x] == z:
            x += 1
        runs.append((x0, x, z))
    return runs


def greedy_rectangles(height_map, width, height):
    active = {}
    rectangles = []
    for y in range(height):
        runs = row_runs(height_map[y * width:(y + 1) * width], width)
        current = {(x0, x1, z): active.get((x0, x1, z), y) for x0, x1, z in runs}
        for (x0, x1, z), y0 in active.items():
            if (x0, x1, z) not in current:
                rectangles.append((z, x0, y0, x1, y))
        active = current
    for (x0, x1, z), y0 in active.items():
        rectangles.append((z, x0, y0, width if False else height))
    return rectangles


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("image", type=Path)
    parser.add_argument("registration", type=Path)
    parser.add_argument("architecture_report", type=Path)
    parser.add_argument("texture_audit", type=Path)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()

    registration = json.loads(args.registration.read_text(encoding="utf-8"))
    architecture = json.loads(args.architecture_report.read_text(encoding="utf-8"))
    texture_audit = json.loads(args.texture_audit.read_text(encoding="utf-8"))
    image_sha = hashlib.sha256(args.image.read_bytes()).hexdigest()
    if image_sha != registration["reference"]["sha256"]:
        raise SystemExit("Target image SHA-256 does not match the approved roof reference.")

    full = registration["registration"]["matrix"]
    crop_x, crop_y, width, height = registration["reference"]["map_crop_xywh_px"]
    matrix = [[full[0][0], full[0][1], full[0][2] - crop_x],
              [full[1][0], full[1][1], full[1][2] - crop_y]]

    crop = Image.open(args.image).convert("RGB").crop((crop_x, crop_y, crop_x + width, crop_y + height))
    source = list(crop.getdata())
    mask_image = Image.new("L", (width, height), 0)
    mask_image.putdata([255 if r > 235 and g > 220 and b > 140 else 0 for r, g, b in source])
    mask_image = mask_image.filter(ImageFilter.MedianFilter(3))
    mask = list(mask_image.getdata())

    segments = []
    included = []
    for index, component in enumerate(architecture["open_or_incomplete_upper_boundary_components"], 1):
        if index not in INCLUDED_OPEN_COMPONENTS:
            continue
        vertices = component.get("ordered_boundary_vertices_goldsrc_units", [])
        for a, b in zip(vertices, vertices[1:]):
            segments.append(make_segment(transform(a[:2], matrix), transform(b[:2], matrix),
                                         round(component["elevation_goldsrc_units"]), f"O{index}"))
        included.append(f"O{index}")
    for index, component in enumerate(architecture["closed_upper_perimeters"], 1):
        vertices = component["ordered_perimeter_vertices_goldsrc_units"]
        for a, b in zip(vertices, vertices[1:] + vertices[:1]):
            segments.append(make_segment(transform(a[:2], matrix), transform(b[:2], matrix),
                                         round(component["elevation_goldsrc_units"]), f"C{index}"))
        included.append(f"C{index}")

    raw_by_z = defaultdict(lambda: bytearray(width * height))
    assigned = too_far = 0
    for index, value in enumerate(mask):
        if not value:
            continue
        px, py = index % width + 0.5, index // width + 0.5
        best_distance, best_z = DISTANCE_LIMIT_PX + 1.0, None
        for segment in segments:
            distance = segment_distance(px, py, segment)
            if distance < best_distance:
                best_distance, best_z = distance, segment[4]
                if distance < 0.5:
                    break
        if best_z is None or best_distance > DISTANCE_LIMIT_PX:
            too_far += 1
            continue
        raw_by_z[best_z][index] = 1
        assigned += 1

    masks_by_z = {}
    for z, values in raw_by_z.items():
        layer = Image.new("L", (width, height), 0)
        layer.putdata([255 if value else 0 for value in values])
        filtered = layer.filter(ImageFilter.MedianFilter(3))
        masks_by_z[z] = bytearray(1 if value else 0 for value in filtered.getdata())

    # Subtract exact ordinary horizontal BSP faces already present at the same height.
    face_masks = {z: Image.new("L", (width, height), 0) for z in masks_by_z}
    for face in architecture.get("ordinary_horizontal_faces", []):
        z = round(float(face["z"]))
        if z not in face_masks:
            continue
        polygon = [transform(vertex[:2], matrix) for vertex in face["vertices_goldsrc_units"]]
        ImageDraw.Draw(face_masks[z]).polygon([(round(x), round(y)) for x, y in polygon], fill=255)

    removed = 0
    for z, layer_mask in masks_by_z.items():
        for index, value in enumerate(face_masks[z].getdata()):
            if value and layer_mask[index]:
                layer_mask[index] = 0
                removed += 1

    height_map = [None] * (width * height)
    for z, layer_mask in masks_by_z.items():
        for index, value in enumerate(layer_mask):
            if value:
                if height_map[index] is not None:
                    raise SystemExit("Roof height masks overlap; refusing ambiguous geometry.")
                height_map[index] = z

    rectangles = greedy_rectangles(height_map, width, height)
    levels = sorted({int(rectangle[0]) for rectangle in rectangles})
    final_pixels = sum(1 for value in height_map if value is not None)

    sand_texture = next((item for item in texture_audit.get("embedded_textures", [])
                         if item["name"].lower() == "sandccrete"), None)
    if sand_texture is None:
        raise SystemExit("SandCCrete was not found in the embedded BSP texture table.")
    sand_faces = [face for face in architecture.get("ordinary_horizontal_faces", [])
                  if face["texture_name"].lower() == "sandccrete" and round(float(face["z"])) == 352]
    if not sand_faces:
        sand_faces = [face for face in architecture.get("ordinary_horizontal_faces", [])
                      if face["texture_name"].lower() == "sandccrete"]
    if not sand_faces:
        raise SystemExit("No horizontal SandCCrete face is available for UV mapping.")
    axes = Counter((tuple(face["texture_mapping"]["s_axis"]),
                    tuple(face["texture_mapping"]["t_axis"])) for face in sand_faces)
    common_axes = axes.most_common(1)[0][0]
    mapping = dict(next(face["texture_mapping"] for face in sand_faces
                        if (tuple(face["texture_mapping"]["s_axis"]),
                            tuple(face["texture_mapping"]["t_axis"])) == common_axes))
    mapping["s_offset"] = 0.0
    mapping["t_offset"] = 0.0

    result = {
        "status": "candidate_roof_surface_data_review_required",
        "reference_sha256": image_sha,
        "coordinate_system": "GoldSrc world XY and elevation units",
        "registration_matrix_crop_px": matrix,
        "mask": {
            "rgb_threshold_gt": [235, 220, 140],
            "median_filter_px": 3,
            "distance_limit_px": DISTANCE_LIMIT_PX,
            "open_holes_preserved": True,
            "included_boundary_components": included,
        },
        "summary": {
            "source_pale_pixels": sum(1 for value in mask if value),
            "assigned_before_face_subtraction": assigned,
            "pale_pixels_too_far_from_selected_boundaries": too_far,
            "existing_same_height_face_pixels_removed": removed,
            "final_roof_pixels": final_pixels,
            "surface_levels_goldsrc_units": levels,
            "rectangle_count": len(rectangles),
            "triangle_count_if_quads": len(rectangles) * 2,
            "all_vertical_top_edge_count": len(architecture.get("all_vertical_top_edges", [])),
        },
        "texture": {
            "material_name": "SandCCrete",
            "size_px": [sand_texture["width"], sand_texture["height"]],
            "mapping": mapping,
            "source": "Original embedded BSP albedo texture; do not reuse the baked lightmap on new surfaces.",
        },
        "rectangles": [
            {"id": index, "height_goldsrc_units": int(z), "rect_crop_px": [x0, y0, x1, y1]}
            for index, (z, x0, y0, x1, y1) in enumerate(rectangles, 1)
        ],
        "limitations": [
            "Candidate geometry is derived from the low-resolution approved reference image.",
            "Large dark openings are deliberately preserved; some may be shadows and require architectural review.",
            "No map geometry or collision is modified by this generator.",
        ],
    }
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(result, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(json.dumps(result["summary"], indent=2))


if __name__ == "__main__":
    main()
