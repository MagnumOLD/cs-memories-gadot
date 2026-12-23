# CS 1.6 player animation blending

## Current imported data

Each of the nine classic player models has 111 original sequence descriptors. The source MDLs contain two blend layouts:

- 45 sequences with one animation blend per model.
- 66 sequences with nine blends per model, arranged as a 3×3 yaw/pitch grid.

The import pipeline expands each original blend into a separate Godot Animation clip. Every model therefore has 639 clips. The original source sequence index and clip mapping are stored in `models/player/<model>/animation_blends.json`.

This preserves all source poses. The runtime controller described below now performs continuous 3×3 blending, sequence transitions, and the original lower-body gait overlay.

## Original 3×3 layout

The source blend index is row-major:

```text
0 1 2
3 4 5
6 7 8
```

The two inputs are the player model's yaw blend (`blending[0]`) and pitch blend (`blending[1]`), each in the range 0–255.

### Yaw blend input

The CS16 client estimates gait yaw from movement, then calculates the difference between the player's facing yaw and gait yaw. The difference is wrapped to −180°…180°. If it exceeds ±120°, gait yaw is shifted by 180° and gait movement is reversed. The final blend value is:

```text
blend_yaw = 255 - clamp(0, (yaw_delta / 90) * 128 + 127, 255)
```

When the gait sequence is the walk sequence, the renderer applies an additional 26-unit adjustment to the yaw blend before selecting the four corners.

### Pitch blend input

The client multiplies pitch by 3, clamps at ±45, then maps the range inversely to 255…0:

```text
pitch_value = pitch_degrees * 3

if pitch_value <= -45: blend_pitch = 255
elif pitch_value >= 45: blend_pitch = 0
else: blend_pitch = 255 * (45 - pitch_value) / 90
```

## Four-corner interpolation

The renderer chooses the four neighboring clips for the current quadrant:

| Yaw half | Pitch half | Blend clips |
|---|---|---|
| 0–127 | 0–127 | 0, 1, 3, 4 |
| 128–255 | 0–127 | 1, 2, 4, 5 |
| 0–127 | 128–255 | 3, 4, 6, 7 |
| 128–255 | 128–255 | 4, 5, 7, 8 |

Within each half, the corresponding blend value is remapped to 0–255, then normalized to 0–1.

For every bone, the original renderer:
1. Linearly interpolates positions and quaternion-slerps rotations between the two upper clips using the yaw weight.
2. Does the same between the two lower clips.
3. Linearly interpolates the two resulting positions and quaternion-slerps the two resulting rotations using the pitch weight.

This is a two-stage bilinear blend. A triangulated 2D blend space is not an equivalent substitute.

## Additional player animation behavior

The source renderer also:
- crossfades from the previous sequence over 0.2 seconds using the previous frame and previous blend values;
- advances a separate gait sequence/frame using movement distance or FPS × frame delta;
- overlays gait pose data onto the lower-body bones, using the `Bip01 Spine` and `Bip01 Pelvis` hierarchy as the boundary.

These behaviors are implemented in `scripts/cs16_animation_blend.gd` and tested independently from the base 3×3 blend.

## Runtime controller

The controller samples the imported `AnimationPlayer` clips directly and writes local transforms to the `Skeleton3D`. It does not use a triangulated `AnimationTree` blend space, because that would not reproduce GoldSrc's two-stage interpolation.

- Single-blend sequences sample their one imported clip.
- Nine-blend sequences sample the four clips selected by the original quadrant mapping, then perform horizontal position lerp/quaternion slerp followed by vertical position lerp/quaternion slerp.
- Sequence changes crossfade from the previous pose over 0.2 seconds, matching the GoldSrc transition duration.
- Gait frame advancement follows the source rule: movement distance divided by the sequence's positive X linear movement, multiplied by frame count; otherwise FPS × clamped delta time × playback rate. Frames wrap to the sequence frame count.
- Gait overlay copies the gait pose onto lower-body bones up to `Bip01 Spine`, while restoring direct children of `Bip01 Pelvis` to the gait pose. GoldSrc's exclusions are preserved for death sequences 101–159, emotion sequences 198–207, and swim sequences 8 and 9.
- Walk gait applies the original 26-unit yaw blend adjustment. Yaw reversal reports the movement sign so the caller can reverse gait distance.

The controller is now connected to the live player through `scripts/cs16_player_visual.gd` and `scenes/player.tscn`. The de_dust2 CT spawn uses the original Urban model by default; `set_model()` can load any of the nine classic player models without replacing their source assets. The actor selects idle, run gait, walk gait, crouch idle/movement, jump, swim and tread-water states from the existing pmove state. It advances gait frames from actual horizontal travel distance, calculates GoldSrc yaw/pitch blend inputs, and uses the existing 0.2-second sequence crossfade and lower-body gait overlay. The player model is isolated on render layer 2 so the local first-person camera does not render its own body; the inspection camera includes that layer. The headless actor integration audit passes for all eight playable CT/T model choices and the listed movement states. The original VIP source asset remains archived but is excluded from playable selection and runtime actor/animation audits. Visual inspection on the user's PC is still pending.

## Runtime verification

The headless runtime audit checks:
- all four 3×3 corner selections and a single-blend sequence;
- pitch/yaw mapping and 180° gait reversal;
- the 0.2-second sequence transition at its halfway point;
- the lower-body walk overlay against independent AnimationPlayer reference poses;
- linear-movement and FPS gait frame advancement, wrapping, and death/swim/emotion exclusions.

Latest runtime audit results for Arctic:
- maximum position error: 0.0000000301 Godot Units;
- maximum rotation error: 0.05596°;
- transition midpoint maximum rotation error: 0.03957°;
- gait overlay maximum rotation error: 0.05596°.

The accepted 0.09° rotation tolerance matches the established MDL import precision. This is a headless pose comparison, not a visual or networked playtest.




## Animated player hitbox runtime

The 21 original MDL hitboxes are retained as Area3D shapes under their original BoneAttachment3D nodes. Their source hitbox index and hitgroup metadata are preserved. All player hitboxes are enabled by default on a dedicated collision layer; a shooter's own hitboxes are explicitly excluded from its ray query so the local player remains hittable by other players without self-intersection.

The live headless audit checks the original hitbox count, group IDs, collision layers and animation-follow behavior between idle and crouch. The gameplay audit fires at a second player scene and verifies real head, stomach and leg hitgroups. CS16Damageable applies the CS16 hitgroup multipliers and ReGameDLL armor/helmet/shield rules. This is runtime CI coverage, not a visual playtest on the user's PC.


## First-person weapon viewmodels

The licensed archive contains the original CS 1.6 Glock-18 and USP viewmodels. Both MDLs include the right and left hands as separate bodyparts, so no replacement or separately reconstructed hands are used.

The following original resources are imported as standard Godot scenes:

- Glock-18: 41 bones, 13 source sequences, with matching `viewmodel.scn`, `playermodel.scn`, and `worldmodel.scn`.
- USP: 45 bones, 16 source sequences, with matching `viewmodel.scn`, `playermodel.scn`, and `worldmodel.scn`.

`scripts/cs16_viewmodel.gd` attaches the viewmodel under the first-person Camera3D. It preserves the imported scene transform and applies a 90° camera-space yaw correction so the original GoldSrc viewmodel forward axis aligns with Godot camera -Z. The current starting camera offset is (0.20, -0.15, -0.50) Godot Units. USP is the default CT weapon; Glock-18 and USP can be switched through the same presenter.

The presenter exposes animation actions for:
- idle loops;
- the original Glock-18 and USP firing variants, including empty-magazine sequences;
- reload and draw;
- Glock-18 holster;
- USP silencer attach/detach and silenced/unsilenced idle, fire, reload and draw variants.

The runtime audit checks model switching, camera culling layers, idle looping and the action-to-sequence mapping. CI renders the live first-person camera and stores diagnostic screenshots. The yaw correction was adjusted after inspecting animated captures; the final render shows the weapon horizontally aligned rather than pointing vertically. This is still a CI-side visual check: final scale, screen position and presentation must be checked on the user's PC.

The presenter is only the animation/presentation layer. It does not yet implement ammunition, firing logic, recoil, spread, damage, hit registration, weapon pickup/drop, third-person hand attachment or weapon audio.

## Remaining implementation work

1. Verify the player model and first-person weapon presentation on the user's PC, including model orientation, floor alignment, camera offset and animation transitions.
2. Connect the viewmodel actions to the future weapon state machine: firing cadence, ammo count, reload timing, weapon switching and silencer state.
3. Attach the third-person `p_*.mdl` models to the appropriate player hand bones and use `w_*.mdl` for dropped/pickup weapons.
4. Implement material- and thickness-aware wall penetration for primary weapons. USP and Glock-18 use iPenetration=1 in ReGameDLL and correctly stop at the first BSP wall.
5. Add first-person weapon sounds, muzzle flash and impact effects.

## Source references

The reference implementation used for this project is the open-source CS16 client renderer:

- [FWGS/cs16-client — GameStudioModelRenderer.cpp](https://github.com/FWGS/cs16-client/blob/95d69f01dfb117605fe0d5e002f592247bf0875f/cl_dll/GameStudioModelRenderer.cpp): `StudioPlayerBlend`, `CalculateYawBlend`, `CalculatePitchBlend`, `StudioProcessGait`, and the 3×3 branch in `StudioSetupBones`.
- [FWGS/cs16-client — StudioModelRenderer.cpp](https://github.com/FWGS/cs16-client/blob/95d69f01dfb117605fe0d5e002f592247bf0875f/cl_dll/StudioModelRenderer.cpp): base bone interpolation helpers, including quaternion slerp and position interpolation.

The reusable base runtime controller and its headless tests are implemented. The references remain the behavioral authority for the remaining actor integration and visual validation.
