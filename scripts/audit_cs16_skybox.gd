extends SceneTree
## Verifies the procedural Dust2 sky, moving cloud field and GoldSrc sun direction.

const SKYBOX_SCRIPT := preload("res://scripts/cs16_skybox.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var sky := SKYBOX_SCRIPT.create_sky(1.0)
	if sky == null:
		_fail("The procedural Dust2 sky could not be created.")
		return
	var material := sky.sky_material as ShaderMaterial
	if material == null or material.shader == null:
		_fail("The Dust2 sky must use its generated Godot sky shader.")
		return
	var shader_code := material.shader.code
	for required_token in ["cloud_noise", "cloud_coverage", "sun_direction", "horizon_glow"]:
		if not shader_code.contains(required_token):
			_fail("The generated sky is missing its %s component." % required_token)
			return
	if sky.process_mode != Sky.PROCESS_MODE_REALTIME:
		_fail("The moving cloud field must update in realtime.")
		return
	if material.get_shader_parameter("sun_direction") != Vector3(0.365677, 0.866025, -0.340999):
		_fail("The procedural sun direction no longer matches the original Dust2 sunlight.")
		return
	if absf(float(material.get_shader_parameter("cloud_coverage")) - 0.50) > 0.001 or absf(float(material.get_shader_parameter("cloud_scale")) - 5.0) > 0.001:
		_fail("The procedural cloud coverage and scale overrides do not match the tuned desert sky.")
		return
	print("CS16 procedural sky audit passed: generated desert atmosphere, animated cloud noise and GoldSrc sun direction.")
	quit(0)

func _fail(message: String) -> void:
	push_error(message)
	quit(1)
