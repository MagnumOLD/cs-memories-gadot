extends RefCounted
## Builds a warm desert daytime sky using Godot's native procedural atmosphere.

static func create_sky(exposure: float = 1.0) -> Sky:
	var material := ProceduralSkyMaterial.new()
	material.sky_top_color = Color(0.24, 0.48, 0.69)
	material.sky_horizon_color = Color(0.82, 0.68, 0.53)
	material.sky_curve = 0.18
	material.sky_energy_multiplier = exposure
	material.ground_bottom_color = Color(0.22, 0.20, 0.17)
	material.ground_horizon_color = Color(0.53, 0.45, 0.36)
	material.ground_curve = 0.12
	material.sun_angle_max = 18.0
	material.sun_curve = 0.12
	material.use_debanding = true

	var sky := Sky.new()
	sky.sky_material = material
	sky.process_mode = Sky.PROCESS_MODE_REALTIME
	return sky
