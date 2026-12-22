# CS 1.6 player animation blending

## Current imported data

Each of the nine classic player models has 111 original sequence descriptors. The source MDLs contain two blend layouts:

- 45 sequences with one animation blend per model.
- 66 sequences with nine blends per model, arranged as a 3×3 yaw/pitch grid.

The import pipeline expands each original blend into a separate Godot Animation clip. Every model therefore has 639 clips. The original source sequence index and clip mapping are stored in `models/player/<model>/animation_blends.json`.

This preserves all source poses, but it does not yet perform continuous runtime blending between the nine clips.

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

These behaviors must be reproduced separately from the base 3×3 blend.

## Implementation order

1. Read source sequence/blend mapping from each model's `animation_blends.json`.
2. Sample the four imported clips at the same animation time.
3. Apply the exact horizontal-then-vertical position lerp and quaternion slerp.
4. Implement yaw/pitch blend input calculation and the walk-sequence adjustment.
5. Add gait overlay and the 0.2-second sequence transition.
6. Add headless tests for all four quadrants, their boundaries, the center point, looping frames, and sequence transitions.

## Source references

The reference implementation used for this project is the open-source CS16 client renderer:

- [FWGS/cs16-client — GameStudioModelRenderer.cpp](https://github.com/FWGS/cs16-client/blob/95d69f01dfb117605fe0d5e002f592247bf0875f/cl_dll/GameStudioModelRenderer.cpp): `StudioPlayerBlend`, `CalculateYawBlend`, `CalculatePitchBlend`, `StudioProcessGait`, and the 3×3 branch in `StudioSetupBones`.
- [FWGS/cs16-client — StudioModelRenderer.cpp](https://github.com/FWGS/cs16-client/blob/95d69f01dfb117605fe0d5e002f592247bf0875f/cl_dll/StudioModelRenderer.cpp): base bone interpolation helpers, including quaternion slerp and position interpolation.

The runtime implementation is not yet complete; these references define the target behavior rather than claiming that it has already been reproduced.
