extends SceneTree
## Headless checks for muzzle flash, shell casing and material-specific impact effects.

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var player := CharacterBody3D.new()
	player.name = "EffectsAuditPlayer"
	get_root().add_child(player)
	var camera := Camera3D.new()
	camera.name = "Camera3D"
	player.add_child(camera)
	var effects := CS16WeaponEffects.new()
	player.add_child(effects)
	await process_frame
	effects.play_shot(camera, player, "ak47", [{
		"is_bsp": true,
		"position": Vector3(0.0, 1.0, -2.0),
		"normal": Vector3.UP,
		"material": "M",
	}, {
		"is_bsp": false,
		"hitgroup": 1,
		"position": Vector3(0.0, 1.0, -1.5),
		"normal": Vector3.FORWARD,
	}])
	await process_frame
	if camera.get_node_or_null("CS16MuzzleFlash") == null or camera.get_node_or_null("CS16MuzzleLight") == null:
		_fail("Muzzle flash or flash light was not created.")
		return
	var world := player.get_parent()
	if world.get_node_or_null("CS16ShellCasing") == null:
		_fail("Fired weapon did not eject a shell casing.")
		return
	if world.get_node_or_null("CS16SurfaceImpact") == null:
		_fail("BSP material impact particles were not created.")
		return
	var impact := world.get_node("CS16SurfaceImpact") as CPUParticles3D
	if impact == null or impact.amount != 10 or not impact.one_shot:
		_fail("Metal impact did not use the expected restrained spark burst.")
		return
	if world.get_node_or_null("CS16BloodImpact") == null:
		_fail("Player hit did not create a compact blood impact effect.")
		return
	print("CS16 weapon effects audit passed: muzzle flash/light, physical shell casing and material-specific impact particles.")
	player.queue_free()
	await process_frame
	quit(0)


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
