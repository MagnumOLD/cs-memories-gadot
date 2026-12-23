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

- The playable preview loads `res://maps/imported/de_dust_2_roof_work.tscn`.
- The old imported `maps/imported/de_dust2.scn` is no longer the playable map source.
- The portable build workflow validates the authored scene, runs the roof audit, and packages the project. It does not download, import, inspect, or rebuild from the original BSP.
