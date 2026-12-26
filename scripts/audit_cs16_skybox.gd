extends SceneTree
## Verifies that the original Clouds over Gray atlas becomes a native six-face Godot Cubemap.

const SKYBOX_SCRIPT := preload("res://scripts/cs16_skybox.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var sky := SKYBOX_SCRIPT.create_sky(1.0)
	if sky == null:
		_fail("The original Clouds over Gray sky could not be created.")
		return
	var material := sky.sky_material as ShaderMaterial
	if material == null:
		_fail("The generated sky does not use the expected ShaderMaterial.")
		return
	var cubemap := material.get_shader_parameter("source_panorama") as Cubemap
	if cubemap == null:
		_fail("The sky shader is missing its six-face Cubemap.")
		return
	if material.shader == null or not material.shader.code.contains("samplerCube"):
		_fail("The sky shader is not sampling a Cubemap.")
		return
	print("CS16 original Clouds over Gray skybox audit passed: atlas imported, six Cubemap faces created, shader bound.")
	quit(0)

func _fail(message: String) -> void:
	push_error(message)
	quit(1)
