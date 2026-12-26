# de_dust2 roof checkpoint

Created from the user-supplied project archive on 2026-12-22, before any lighting edits.

## Immutable backup

- Backup archive: `de_dust2_roofs_backup.zip`
- SHA-256: `667a53cd6789dc9512949214b018a5a3331601533151e333f2197e1a2634397e`
- The archive is preserved separately and was provided as a downloadable backup in the conversation.

## Verified roof content

- `maps/imported/de_dust_2_roof_work.tscn`: contains one `Roofs` root and exactly 11 `CSGPolygon3D` children.
- `materials/roofs/roof_texture.png`: referenced by the roof work scene.
- `maps/imported/de_dust2.scn`: included in the backup as the current main imported map scene (binary Godot resource; not modified).

## Important limitation

This commit records and fingerprints the verified backup; it does not contain the binary scene or texture payloads themselves. The actual files remain in the separately preserved ZIP. Do not treat this manifest as a substitute for restoring those files into the repository. No lighting, map geometry, or texture edits are made by this checkpoint.
