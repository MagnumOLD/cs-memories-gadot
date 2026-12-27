extends SceneTree
## Headless integration audit for the first-person camera and original CS16 weapon viewmodels.

const PLAYER_SCENE := preload("res://scenes/player.tscn")
const MAP_RUNTIME_SETUP := preload("res://scripts/cs16_map_runtime_setup.gd")
const MAP_VISUAL_LAYER := 2
const VIEWMODEL_LAYER := 4


func _initialize() -> void:
	call_deferred("_run_audit")


func _run_audit() -> void:
	var sun_ray := MAP_RUNTIME_SETUP.goldsrc_sun_ray_direction(43.0, -60.0)
	var expected_sun_ray := Vector3(-0.365677, -0.866025, 0.340999)
	if sun_ray.distance_to(expected_sun_ray) > 0.002:
		_fail("de_dust2 sun direction no longer matches the original GoldSrc light_environment yaw/pitch vector.")
		return
	await process_frame
	var player := PLAYER_SCENE.instantiate() as CharacterBody3D
	if player == null:
		_fail("Could not instantiate the live player scene.")
		return
	get_root().add_child(player)
	for _frame in range(3):
		await process_frame

	var camera := player.get_node_or_null("Camera3D") as CS16PlayerCamera
	if camera == null:
		_fail("Live player camera is missing its GoldSrc camera controller.")
		return
	if camera.cull_mask != (1 | MAP_VISUAL_LAYER | VIEWMODEL_LAYER):
		_fail("First-person camera cull mask must include world, map and viewmodel, but exclude the local body.")
		return
	if camera.keep_aspect != Camera3D.KEEP_WIDTH or absf(camera.fov - 90.0) > 0.001:
		_fail("First-person camera must preserve the original GoldSrc 90-degree horizontal FOV.")
		return
	var movement := player as PmoveCharacter3D
	var expected_camera_y := movement.eye_height + camera.get_bob_units() * 0.025
	if absf(camera.position.y - expected_camera_y) > 0.001:
		_fail("First-person camera must follow movement eye height and GoldSrc bob.")
		return
	var original_velocity := movement.velocity
	movement.velocity = movement.global_basis.x * (150.0 * 0.025)
	camera._process(0.0)
	if absf(camera.rotation.z + deg_to_rad(0.325)) > 0.001:
		_fail("Camera strafe roll must match GoldSrc V_CalcViewRoll and cl_rollangle/cl_rollspeed.")
		return
	movement.velocity = original_velocity
	camera._process(0.0)

	var viewmodel: Node3D = camera.get_node_or_null("ViewModel") as Node3D
	if viewmodel == null or not bool(viewmodel.get("animation_ready")):
		_fail("Original CS16 viewmodel did not initialize under the first-person camera.")
		return
	if not viewmodel.rotation.is_equal_approx(Vector3.ZERO):
		_fail("Viewmodel node must not add an unverified camera-space yaw or roll correction.")
		return
	var expected_viewmodel_position := Vector3(0.0, 0.025, -camera.get_bob_units() * 0.4 * 0.025)
	if not viewmodel.position.is_equal_approx(expected_viewmodel_position):
		_fail("Viewmodel must use the GoldSrc eye-origin and forward-bob placement.")
		return
	var imported_model := viewmodel.get("model_instance") as Node3D
	if imported_model == null or absf(rad_to_deg(imported_model.rotation.y) - 90.0) > 0.001:
		_fail("First-person viewmodel must retain the GoldSrc MDL +90-degree model-facing transform.")
		return
	var muzzle_position: Vector3 = viewmodel.call("get_muzzle_global_position")
	var muzzle_depth := (muzzle_position - camera.global_position).dot(-camera.global_basis.z)
	if muzzle_depth <= 0.0 or muzzle_depth > 2.5:
		_fail("The weapon muzzle point must be derived from the active viewmodel and remain in front of the camera.")
		return
	var ejection_position: Vector3 = viewmodel.call("get_ejection_global_position")
	var ejection_offset := ejection_position - imported_model.global_position
	if ejection_offset.dot(camera.global_basis.x) < 0.08 or ejection_offset.dot(camera.global_basis.y) > 0.0:
		_fail("The shell ejection point must sit to the right of and below the viewmodel receiver.")
		return
	if not viewmodel.scale.is_equal_approx(Vector3.ONE):
		_fail("Viewmodel camera-space root must remain unscaled; handedness is applied after the pose.")
		return
	var mirror_root := viewmodel.get_node_or_null("PoseRoot/MirrorRoot") as Node3D
	if mirror_root == null or not mirror_root.scale.is_equal_approx(Vector3(-1.0, 1.0, 1.0)):
		_fail("Default CS16 cl_righthand 1 must mirror firearm models after GoldSrc viewmodel pose.")
		return
	if not viewmodel.set_weapon("knife") or not mirror_root.scale.is_equal_approx(Vector3.ONE):
		_fail("The original knife viewmodel must retain its right-hand camera-space orientation.")
		return
	if not viewmodel.set_weapon("usp") or not mirror_root.scale.is_equal_approx(Vector3(-1.0, 1.0, 1.0)):
		_fail("Switching back to a firearm must restore the default right-hand mirror.")
		return
	var pose_root := viewmodel.get_node_or_null("PoseRoot") as Node3D
	if pose_root == null:
		_fail("GoldSrc viewmodel pose root is missing.")
		return
	var original_camera_pitch := camera.rotation.x
	var original_bob_units := camera.get_bob_units()
	camera.rotation.x = deg_to_rad(20.0)
	camera.set("_bob_units", 2.0)
	viewmodel._process(0.0)
	var expected_pose := Vector3(
		deg_to_rad(0.6),
		deg_to_rad(-1.0),
		deg_to_rad(2.0)
	)
	if not pose_root.rotation.is_equal_approx(expected_pose):
		_fail("Viewmodel pitch inversion and bob angles must match GoldSrc V_CalcGunAngle/V_CalcNormalRefdef.")
		return
	if not viewmodel.position.is_equal_approx(Vector3(0.0, 0.025, -0.02)):
		_fail("Viewmodel forward bob offset must match GoldSrc V_CalcNormalRefdef.")
		return
	camera.rotation.x = deg_to_rad(-20.0)
	viewmodel._process(0.0)
	if not pose_root.rotation.is_equal_approx(expected_pose):
		_fail("Viewmodel camera-relative bob pose must not double-invert camera pitch.")
		return
	camera.rotation.x = original_camera_pitch
	camera.set("_bob_units", original_bob_units)
	viewmodel._process(0.0)

	if str(viewmodel.get("weapon_name")) != "usp":
		_fail("CT first-person default weapon must be the original USP.")
		return
	if str(viewmodel.call("get_current_animation_name")) != "idle_unsil":
		_fail("USP idle animation did not start.")
		return

	var animation_player := viewmodel.get("animation_player") as AnimationPlayer
	if animation_player == null:
		_fail("Viewmodel AnimationPlayer is missing.")
		return
	var idle := animation_player.get_animation("idle")
	if idle == null or idle.loop_mode != Animation.LOOP_LINEAR:
		_fail("USP idle animation must loop.")
		return
	if not _visual_layers_match(viewmodel):
		_fail("Viewmodel geometry is not isolated on visual layer 3.")
		return

	if not bool(viewmodel.call("play_fire", false)) or str(viewmodel.call("get_current_animation_name")) != "shoot1_unsil":
		_fail("USP fire animation mapping failed.")
		return
	animation_player.seek(0.12, true)
	if not bool(viewmodel.call("play_fire", false)) or str(viewmodel.call("get_current_animation_name")) != "shoot2_unsil":
		_fail("Rapid USP fire did not select the next authored recoil sequence.")
		return
	if animation_player.current_animation_position > 0.001:
		_fail("Rapid USP fire did not restart its recoil animation from frame zero.")
		return
	if not bool(viewmodel.call("play_reload")) or str(viewmodel.call("get_current_animation_name")) != "reload_unsil":
		_fail("USP reload animation mapping failed.")
		return
	if not bool(viewmodel.call("play_draw")) or str(viewmodel.call("get_current_animation_name")) != "draw_unsil":
		_fail("USP draw animation mapping failed.")
		return
	if not bool(viewmodel.call("set_silenced", true)) or str(viewmodel.call("get_current_animation_name")) != "add_silencer":
		_fail("USP silencer attachment animation mapping failed.")
		return
	await animation_player.animation_finished
	if not bool(viewmodel.get("silenced")):
		_fail("USP silencer state did not update after its original attachment animation.")
		return

	if not bool(viewmodel.call("set_weapon", "glock18")):
		_fail("Could not switch to the original Glock-18 viewmodel.")
		return
	if str(viewmodel.call("get_current_animation_name")) != "idle1":
		_fail("Glock-18 idle animation did not start.")
		return
	if not bool(viewmodel.call("play_fire", false, false)) or str(viewmodel.call("get_current_animation_name")) != "shoot3":
		_fail("Glock-18 semi-auto animation must use its single-shot shoot3 sequence.")
		return
	if not bool(viewmodel.call("play_fire", false, true)) or str(viewmodel.call("get_current_animation_name")) not in ["shoot", "shoot2"]:
		_fail("Glock-18 burst animation must use one of its original three-shot sequences.")
		return
	if not bool(viewmodel.call("play_fire", true)) or str(viewmodel.call("get_current_animation_name")) != "shoot_empty":
		_fail("Glock-18 empty-fire animation mapping failed.")
		return
	if not bool(viewmodel.call("play_reload")) or str(viewmodel.call("get_current_animation_name")) != "reload":
		_fail("Glock-18 reload animation mapping failed.")
		return
	if not bool(viewmodel.call("play_reload", "reload2")) or str(viewmodel.call("get_current_animation_name")) != "reload2":
		_fail("Glock-18 alternate reload animation mapping failed.")
		return
	if not bool(viewmodel.call("play_holster")) or str(viewmodel.call("get_current_animation_name")) != "holster":
		_fail("Glock-18 holster animation mapping failed.")
		return

	if not bool(viewmodel.call("set_weapon", "usp")):
		_fail("Could not switch back to the original USP viewmodel.")
		return
	if str(viewmodel.call("get_current_animation_name")) != "idle":
		_fail("USP idle did not restore after weapon switching.")
		return

	for equipment_name in ["hegrenade", "flashbang", "smokegrenade", "c4"]:
		if not bool(viewmodel.call("set_equipment", equipment_name)):
			_fail("Original %s first-person model did not load with its extracted GoldSrc textures." % equipment_name)
			return
		var equipment_model := viewmodel.get("model_instance") as Node3D
		var surface_count := _count_mesh_surfaces(equipment_model)
		var textured_count := _count_textured_surfaces(equipment_model)
		if surface_count < 1 or textured_count != surface_count:
			_fail("%s first-person model has %d textured surfaces out of %d." % [equipment_name, textured_count, surface_count])
			return
	if not bool(viewmodel.call("set_weapon", "usp")):
		_fail("Could not restore the USP after equipment texture validation.")
		return

	print("CS16 first-person viewmodel audit passed: GoldSrc camera/FOV/bob placement, firearm animation sequences, and fully textured original grenade/C4 models.")
	player.queue_free()
	await process_frame
	quit(0)


func _count_mesh_surfaces(node: Node) -> int:
	if node == null:
		return 0
	var count := 0
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		count += (node as MeshInstance3D).mesh.get_surface_count()
	for child in node.get_children():
		count += _count_mesh_surfaces(child)
	return count


func _count_textured_surfaces(node: Node) -> int:
	if node == null:
		return 0
	var count := 0
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		var mesh_node := node as MeshInstance3D
		for surface_index in range(mesh_node.mesh.get_surface_count()):
			var material := mesh_node.get_active_material(surface_index)
			if material is BaseMaterial3D and (material as BaseMaterial3D).albedo_texture != null:
				count += 1
	for child in node.get_children():
		count += _count_textured_surfaces(child)
	return count


func _visual_layers_match(node: Node) -> bool:
	if node is VisualInstance3D and (node as VisualInstance3D).layers != VIEWMODEL_LAYER:
		return false
	if node is GeometryInstance3D and (node as GeometryInstance3D).cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
		return false
	for child in node.get_children():
		if not _visual_layers_match(child):
			return false
	return true


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
