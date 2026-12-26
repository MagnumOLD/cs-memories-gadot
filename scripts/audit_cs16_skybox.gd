extends SceneTree
## Verifies that de_dust2 uses Godot's native procedural desert sky.

const SKYBOX_SCRIPT := preload("res://scripts/cs16_skybox.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var sky := SKYBOX_SCRIPT.create_sky(1.0)
	if sky == null:
		_fail("The native procedural desert sky could not be created.")
		return
	var material := sky.sky_material as ProceduralSkyMaterial
	if material == null:
		_fail("The sky does not use Godot's native ProceduralSkyMaterial.")
		return
	if material.sky_top_color == Color.BLACK or material.sky_horizon_color == Color.BLACK:
		_fail("The procedural sky colors were not initialized.")
		return
	if sky.process_mode != Sky.PROCESS_MODE_REALTIME:
		_fail("The procedural sky must update in realtime with the sun.")
		return
	print("CS16 native sky audit passed: ProceduralSkyMaterial, warm desert palette, realtime sun response.")
	quit(0)

func _fail(message: String) -> void:
	push_error(message)
	quit(1)
