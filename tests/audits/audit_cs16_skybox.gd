extends SceneTree
## Verifies the built-in Godot procedural sky and the Dust2 color palette.

const SKYBOX_SCRIPT := preload("res://scripts/cs16_skybox.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var sky := SKYBOX_SCRIPT.create_sky(1.0)
	if sky == null:
		_fail("The native Godot Dust2 sky could not be created.")
		return
	var material := sky.sky_material as ProceduralSkyMaterial
	if material == null:
		_fail("The Dust2 sky must use Godot's built-in ProceduralSkyMaterial, not a custom shader or Cubemap.")
		return
	if material.sky_top_color.b < material.sky_top_color.r or material.sky_top_color.b < material.sky_top_color.g * 0.9:
		_fail("The upper sky must retain the clear blue CS 1.6 palette.")
		return
	if material.sky_horizon_color.r < 0.5 or material.sky_horizon_color.b < 0.6:
		_fail("The sky horizon must remain bright and naturally blue.")
		return
	if absf(material.sky_energy_multiplier - 1.0) > 0.001:
		_fail("The procedural sky exposure multiplier must preserve the requested default.")
		return
	print("CS16 sky audit passed: native Godot ProceduralSkyMaterial, clear blue Dust2 palette and no custom sky shader.")
	quit(0)

func _fail(message: String) -> void:
	push_error(message)
	quit(1)
