extends RefCounted
## Uses Godot's built-in procedural sky material with a clear CS 1.6 Dust2 palette.

static func create_sky(exposure: float = 1.0) -> Sky:
	var material := ProceduralSkyMaterial.new()
	material.sky_top_color = Color(0.24, 0.49, 0.76, 1.0)
	material.sky_horizon_color = Color(0.69, 0.79, 0.86, 1.0)
	material.sky_curve = 0.18
	material.sky_energy_multiplier = exposure
	material.ground_bottom_color = Color(0.30, 0.28, 0.25, 1.0)
	material.ground_horizon_color = Color(0.67, 0.62, 0.53, 1.0)
	material.ground_curve = 0.12
	material.ground_energy_multiplier = 0.8
	material.sun_angle_max = 18.0
	material.sun_curve = 0.12
	material.use_debanding = true

	var sky := Sky.new()
	sky.sky_material = material
	return sky
