# de_dust2 authored map checkpoint — 2026-12-23

## Authoritative working scene

- Scene: `maps/imported/de_dust_2_roof_work.tscn`
- Git blob SHA at checkpoint: `74c3becaf7c16310aeefd90cc604c4f28471646a`
- Scene size: 12,794,582 bytes of UTF-8 scene text.
- The scene contains the full imported de_dust2 map hierarchy and the user's `Roofs` node.
- The scene contains all 17 user roof nodes (`CSGPolygon3D` entries), including the three unfinished nodes `CSGPolygon3D15`, `CSGPolygon3D16`, and `CSGPolygon3D17`.
- Fourteen roof nodes have authored polygons. The three unfinished nodes have no serialized polygon and must remain untouched until the user completes them.
- Roof texture dependency: `materials/roofs/roof_texture.png`.
- Roof surface script dependency: `maps/imported/csg_polygon_3d_7.gd` (UID `uid://cxvh5iix00b14`).

## Preservation rules

- Treat `de_dust_2_roof_work.tscn` as the authoritative user-authored map checkpoint.
- Do not regenerate, overwrite, reimport, or reconstruct this scene from `de_dust2.bsp`.
- Do not change any roof transforms, dimensions, polygon points, depth, UVs, materials, or texture assignments without explicit user approval.
- Keep the three unfinished roof nodes intact; never synthesize their missing polygon geometry.
- Make future map edits on a separate working copy or through deliberate edits to the main authored scene, while retaining this checkpoint unchanged.

## Runtime and CI routing

- The playable preview loads the canonical binary scene `res://maps/imported/de_dust2.scn`.
- The original imported binary scene is preserved as `maps/imported/de_dust2_original_import.scn` for reference-only bounds/material audits.
- The canonical playable binary scene is `maps/imported/de_dust2.scn`, generated from the authoritative working scene by `tools/godot/export_de_dust2_binary.gd`.
- The editable source and rollback copy remains `maps/imported/de_dust_2_roof_work.tscn`; it is never overwritten by the export.
- The portable build workflow validates the authored scene, runs the roof audit, and packages the project. It does not download, import, inspect, or rebuild from the original BSP.

## Original CS 1.6 map: reference-only policy

The original CS 1.6 map and its source assets remain useful reference material. They may be consulted to measure or verify gameplay characteristics against the user's authored map, including:

- player movement speed, directions, jump height, jump distance, and traversal distances;
- numeric scale, clearances, passage widths, heights, and distances between gameplay landmarks;
- route connectivity, accessible areas, and intended player traversal;
- gameplay point placement and the behavior or interaction of map objects;
- collision and movement behavior where the original game provides a useful baseline.

This is a reference-only use. The user's authored map remains authoritative for all current geometry and visual design. Do not copy, restore, replace, or regenerate its geometry from the original BSP or imported original-map scenes. In particular, never replace user-authored roofs, walls, surfaces, modified structures, or other edited elements with their original counterparts. Numerical measurements and behavioral observations may inform deliberate future edits, but any actual map change must preserve the user's authored work and follow the project's approval rules.

CI may inspect original reference resources for comparison or validation when needed, but must not use them to rebuild or overwrite the playable map. The runtime map path is res://maps/imported/de_dust2.scn. The original imported scene is reference-only at res://maps/imported/de_dust2_original_import.scn.
