# Godot project setup — first de_dust2 import

**Engine:** Godot 4.8 Stable  
**Importer:** [goldsrc-godot](https://github.com/alanfischer/goldsrc-godot), pinned to release v0.4.0  
**Status:** BSP/MDL import and headless startup passed; the map preview uses Godot's built-in `PhysicalSkyMaterial` with a fixed directional sun light. Cloud geometry, cloud shaders, cloud movement and cloud-shadow code have been removed.


## What is in this first package

- A Godot 4.8 project configured for the Forward+ renderer.
- A first-person player prototype using the vendored, pure-GDScript pmove-godot movement kernel, plus an optional free-fly inspection camera.
- The original BSP and NAV files are fetched from the already supplied DropMeFiles share and committed to `maps/`. The GoldSrc `.res` download list is kept as `maps/de_dust2.res.txt` so Godot does not mistake it for its own binary `.res` resource format.
- All nine classic player MDL files (Arctic, GIGN, GSG9, Guerilla, Leet, SAS, Terror, Urban and VIP) are extracted from the same user-supplied archive and committed under `models/player/`.
- The GoldSrc importer is downloaded at a pinned release and its SHA-256 is checked before use. It is enabled only during conversion; the generated BSP and MDL scenes are copied into stable project paths as ordinary Godot PackedScenes, then the GDExtension and temporary importer sidecar files are removed from the runtime project.
- Godot 4.8 Stable is downloaded with a verified SHA-256.
- The workflow imports the BSP headlessly, checks for the generated PackedScene, starts the main scene headlessly and uploads a portable project ZIP.

## Running locally

1. Download cs-memories-godot-project.zip from the successful [GitHub Actions run](https://github.com/MagnumOLD/cs-memories-gadot/actions/runs/50912421499) or use the direct project archive shared in this conversation.
2. Extract the archive.
3. Open the extracted project folder in Godot 4.8 Stable.
4. Run the project (F5). The map is already converted to a native Godot scene; no GoldSrc importer is needed to run it.

The map viewer loads the pre-imported native Godot scene, creates the sky with the engine's built-in `PhysicalSkyMaterial`, and places the first-person player at the first CT spawn. F1 switches to a separate free-fly inspection camera. The sky uses atmospheric Rayleigh and Mie scattering, and its sun direction/color are driven by a standard `DirectionalLight3D`. The current preview tuning uses turbidity 4.0, Rayleigh 1.5, Mie 0.003 and sky energy 1.25 for a brighter, softer, less saturated daytime sky. Ambient sky contribution is 0.45. The sun light has shadow casting disabled; there are no clouds or cloud shadows.

The player prototype controls:
- WASD — move;
- mouse — look around;
- Space — jump;
- Ctrl — crouch;
- Shift — walk;
- Esc — release/capture the mouse;
- F1 — toggle the free-fly inspection camera.

The player starts at the first CT spawn. The controller uses CS-specific hull, eye-height and movement reference values, but the 0.025 map scale remains provisional. Weapon-specific speed switching, exact duck eye spline, water movement parity and final collision accuracy are not yet complete; do not treat this as verified CS 1.6 behaviour.

## Scale and missing content

The BSP importer and the first player configuration use 0.025 Godot units per GoldSrc Unit as a **provisional test value**, not a final project-wide scale decision. The map, player model, hitboxes, camera, weapons and movement still require measured comparison against CS 1.6 before this value is locked.

The original installation archive supplies the three WAD files declared by the BSP worldspawn (`halflife.wad`, `decals.wad`, `cs_dust.wad`). The build restores and validates all three before importing the map, so the imported scene contains the original map textures rather than placeholder materials.

## Legacy sky geometry

GoldSrc sky-texture faces are not used as visible enclosure geometry in the Godot preview. After the pinned importer creates the native scene, the build runs `tools/godot/strip_legacy_sky.gd` to remove only MeshInstance3D nodes marked `is_sky_surface` and the importer's dedicated `WorldSkyCollision` body. The source BSP, ordinary map meshes, `WorldCollision`, and all other brush/entity collision are left untouched. The preview sky is generated entirely with Godot's built-in `PhysicalSkyMaterial`; there is no custom sky shader, cloud geometry, cloud movement, or cloud-shadow system.

## Third-party component

The GoldSrc importer is used only in the conversion workflow and is not required by the resulting runtime project. It is distributed under the MIT License. Its source and binary release are maintained by [alanfischer/goldsrc-godot](https://github.com/alanfischer/goldsrc-godot). The project bootstrap pins v0.4.0 and verifies the published archive checksum. See `third_party/licenses/goldsrc-godot-MIT.txt`.

## Build pipeline

The workflow `.github/workflows/build-godot-project.yml`:
1. First restores the already verified GitHub Actions artifact from the successful DropMeFiles download; if that temporary artifact has expired, downloads the supplied DropMeFiles archive through its normal browser interface (it does not bypass CAPTCHA).
2. Extracts only the original de_dust2 BSP/NAV/RES files and verifies the BSP checksum.
3. Commits the original BSP/NAV sources and nine classic player models to `main`; the resource list is preserved as a `.txt` reference file.
4. Downloads the pinned GoldSrc importer and Godot 4.8 binaries, checking both SHA-256 values.
5. Imports the BSP and classic player MDLs, checks that their scenes were generated, strips the legacy sky meshes and dedicated sky collision from the converted de_dust2 scene, and starts the diagnostic scene in headless mode.
6. Uploads the project package as a GitHub Actions artifact.

A green workflow confirms that BSP and MDL conversion completed, the resulting standard Godot scenes were materialized, and the portable main scene starts headlessly. The importer currently segfaults during editor shutdown after successfully saving its scenes; it is removed before the runtime validation and is not required by the portable project. Visual inspection and an in-game route/collision test still require opening the project on a PC.
