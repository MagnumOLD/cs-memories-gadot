extends SceneTree
## Headless checks for original muzzle flash sprites, bullet decals, shell casings and material impacts.

const PLAYER_SCENE := preload("res://scenes/player.tscn")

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
	var pistol_dimensions := effects._shell_dimensions_for_weapon("usp")
	var rifle_dimensions := effects._shell_dimensions_for_weapon("ak47")
	var large_dimensions := effects._shell_dimensions_for_weapon("m249")
	var shotgun_dimensions := effects._shell_dimensions_for_weapon("xm1014")
	if pistol_dimensions.x <= 0.0 or rifle_dimensions.x <= 0.0 or large_dimensions.x <= 0.0 or shotgun_dimensions.x <= 0.0:
		_fail("A weapon class returned invalid casing dimensions.")
		return
	if pistol_dimensions == rifle_dimensions or rifle_dimensions == large_dimensions or large_dimensions == shotgun_dimensions:
		_fail("Weapon-class casing dimensions were not differentiated.")
		return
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
	await process_frame
	var world := player.get_parent()
	var first_casing := world.get_node_or_null("CS16ShellCasing") as RigidBody3D
	if first_casing == null:
		_fail("Fired weapon did not eject a shell casing.")
		return
	if first_casing.get_node_or_null("MeshInstance3D") == null:
		_fail("Ejected casing did not create its visual mesh.")
		return
	if world.get_node_or_null("CS16SurfaceImpact") == null:
		_fail("BSP material impact particles were not created.")
		return
	var bullet_decal := world.get_node_or_null("CS16BulletDecal") as Decal
	if bullet_decal == null or bullet_decal.texture_albedo == null:
		_fail("Original WAD bullet-hole decal was not projected onto the BSP surface.")
		return
	if bullet_decal.global_basis.y.dot(Vector3.UP) < 0.99:
		_fail("Bullet decal projector is not aligned with the hit surface normal.")
		return
	var first_decal := bullet_decal
	effects._spawn_bullet_decal(world, Vector3(1.0, 1.0, -2.0), Vector3.FORWARD)
	await process_frame
	var wall_decal: Decal
	for child in world.get_children():
		if child is Decal and child != first_decal:
			wall_decal = child as Decal
	if wall_decal == null or wall_decal.global_basis.y.dot(Vector3.FORWARD) < 0.99:
		_fail("Bullet decal projector did not orient correctly on a vertical wall.")
		return
	for index in range(CS16WeaponEffects.MAX_LIVE_DECALS + 5):
		var normals := [Vector3.UP, Vector3.DOWN, Vector3.FORWARD, Vector3.BACK, Vector3.RIGHT, Vector3.LEFT]
		effects._spawn_bullet_decal(world, Vector3(index * 0.1, 0.5, -2.0), normals[index % normals.size()])
	if effects._live_decals.size() != CS16WeaponEffects.MAX_LIVE_DECALS or not first_decal.is_queued_for_deletion():
		_fail("Bullet decal lifetime/pool policy must retain recent impacts and evict the oldest after the 64-decal limit.")
		return
	await process_frame
	var live_decal_count := 0
	for child in world.get_children():
		if child is Decal:
			live_decal_count += 1
	if live_decal_count != CS16WeaponEffects.MAX_LIVE_DECALS:
		_fail("Bullet decal cleanup did not enforce the 64-live-decal limit.")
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

	# Verify the rendered flash and casing originate from the active weapon model,
	# not from a fixed point in front of the camera.
	var viewmodel_player := PLAYER_SCENE.instantiate() as CharacterBody3D
	if viewmodel_player == null:
		_fail("Could not instantiate a player for viewmodel effect placement.")
		return
	get_root().add_child(viewmodel_player)
	for _frame in range(3):
		await process_frame
	var viewmodel_camera := viewmodel_player.get_node("Camera3D") as Camera3D
	var viewmodel := viewmodel_camera.get_node("ViewModel") as CS16ViewModel
	if not viewmodel.set_weapon("ak47"):
		_fail("Could not load the original AK-47 viewmodel for attachment placement.")
		return
	var source_attachments: Array = viewmodel.get("_source_attachments")
	if source_attachments.size() < 2:
		_fail("Original GoldSrc muzzle and casing attachment metadata was not loaded for the active viewmodel.")
		return
	var attached_effects := CS16WeaponEffects.new()
	viewmodel_player.add_child(attached_effects)
	var casings_before := get_root().find_children("CS16ShellCasing", "RigidBody3D", true, false).size()
	attached_effects.play_shot(viewmodel_camera, viewmodel_player, "ak47", [], viewmodel)
	var attached_flash := viewmodel_camera.get_node_or_null("CS16MuzzleFlash") as Sprite3D
	var expected_muzzle := viewmodel.get_muzzle_global_position()
	if attached_flash == null or attached_flash.global_position.distance_to(expected_muzzle) > 0.002:
		_fail("Muzzle flash was not placed at the original GoldSrc muzzle attachment.")
		return
	var all_casings := get_root().find_children("CS16ShellCasing", "RigidBody3D", true, false)
	if all_casings.size() <= casings_before:
		_fail("Viewmodel-driven shot did not create a shell casing.")
		return
	var attached_casing := all_casings.back() as RigidBody3D
	if attached_casing.global_position.distance_to(viewmodel.get_ejection_global_position()) > 0.002:
		_fail("Shell casing was not emitted from the active viewmodel receiver.")
		return
	await process_frame
	viewmodel_player.queue_free()
	await process_frame

	print("CS16 weapon effects audit passed: model-derived muzzle flash and casing positions, original additive sprites, WAD bullet decals, material impacts, player hit and bounded shell casings.")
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
