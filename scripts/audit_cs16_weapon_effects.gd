extends SceneTree
## Headless checks for original muzzle flash sprites, bullet decals, shell casings and material impacts.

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
	var muzzle_flash := camera.get_node_or_null("CS16MuzzleFlash") as Sprite3D
	if muzzle_flash == null or muzzle_flash.texture == null or camera.get_node_or_null("CS16MuzzleLight") == null:
		_fail("Original muzzle flash sprite or flash light was not created.")
		return
	var flash_material := muzzle_flash.material_override as StandardMaterial3D
	if flash_material == null or flash_material.blend_mode != BaseMaterial3D.BLEND_MODE_ADD:
		_fail("GoldSrc additive muzzle flash material was not preserved.")
		return
	if not flash_material.emission_enabled or flash_material.emission_texture != muzzle_flash.texture:
		_fail("Muzzle flash emission must use the original sprite texture as its alpha/shape mask.")
		return
	var world := player.get_parent()
	if world.get_node_or_null("CS16ShellCasing") == null:
		_fail("Fired weapon did not eject a shell casing.")
		return
	if world.get_node_or_null("CS16SurfaceImpact") == null:
		_fail("BSP material impact particles were not created.")
		return
	var bullet_decal := world.get_node_or_null("CS16BulletDecal") as Decal
	if bullet_decal == null or bullet_decal.texture_albedo == null:
		_fail("Original WAD bullet-hole decal was not projected onto the BSP surface.")
		return
	var impact := world.get_node("CS16SurfaceImpact") as CPUParticles3D
	if impact == null or impact.amount != 10 or not impact.one_shot:
		_fail("Metal impact did not use the expected restrained spark burst.")
		return
	if world.get_node_or_null("CS16BloodImpact") == null:
		_fail("Player hit did not create a compact blood impact effect.")
		return

	effects.play_shot(camera, player, "ak47", [{
		"is_bsp": true,
		"position": Vector3(0.0, 1.0, -2.0),
		"normal": Vector3.UP,
		"material": "W",
	}])
	await process_frame
	var wood_impact := _find_surface_impact(world, "W")
	if wood_impact == null or wood_impact.amount != 7 or not is_equal_approx(wood_impact.lifetime, 0.38):
		_fail("Wood impact did not use the restrained non-metal surface effect profile.")
		return

	for _shot in range(14):
		effects.play_shot(camera, player, "ak47", [])
	await process_frame
	if effects._live_casings.size() != CS16WeaponEffects.MAX_LIVE_CASINGS:
		_fail("Live shell casings are not bounded by the configured pool limit.")
		return
	var casing_count := 0
	for child in world.get_children():
		if child is RigidBody3D and child.name.begins_with("CS16ShellCasing"):
			casing_count += 1
	if casing_count > CS16WeaponEffects.MAX_LIVE_CASINGS:
		_fail("Shell casing cleanup exceeded the live casing limit.")
		return

	print("CS16 weapon effects audit passed: original additive muzzle flash, WAD bullet decals, metal and wood impacts, player hit and bounded physical shell casings.")
	for child in world.get_children():
		if child is Node3D and (child.name.begins_with("CS16ShellCasing") or child.name.begins_with("CS16SurfaceImpact") or child.name.begins_with("CS16BloodImpact")):
			child.queue_free()
	player.queue_free()
	await process_frame
	quit(0)


func _fail(message: String) -> void:
	push_error(message)
	quit(1)


func _find_surface_impact(node: Node, material_type: String) -> CPUParticles3D:
	if node is CPUParticles3D and String(node.get_meta("cs16_effect_type", "")) == "surface_impact" and String(node.get_meta("cs16_material_type", "")) == material_type:
		return node as CPUParticles3D
	for child in node.get_children():
		var found := _find_surface_impact(child, material_type)
		if found != null:
			return found
	return null
