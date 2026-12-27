extends SceneTree
## Inspect the imported animated player hitbox hierarchy before enabling live registration.

const PLAYER_SCENE := preload("res://scenes/player.tscn")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await process_frame
	var player := PLAYER_SCENE.instantiate() as CharacterBody3D
	if player == null:
		_fail("Player scene could not be instantiated.")
		return
	get_root().add_child(player)
	player.set_physics_process(false)
	await process_frame
	await process_frame
	var visual := player.get_node_or_null("CharacterVisual") as CS16PlayerVisual
	if visual == null or visual.model_instance == null or visual.skeleton == null:
		_fail("Classic player visual did not initialize.")
		return
	var movement_state: Variant = player.get("state")
	movement_state.on_floor = true
	movement_state.is_crouched = false
	player.velocity = Vector3.ZERO
	visual.call("update_animation", 1.0 / 60.0)
	visual.skeleton.force_update_all_bone_transforms()
	await process_frame
	visual.skeleton.force_update_all_bone_transforms()
	var enabled_count := int(visual.call("set_hitboxes_enabled", true))
	await physics_frame

	var head_shape := _find_shape_for_group(visual, CS16Damageable.HITGROUP_HEAD)
	if head_shape == null:
		_fail("Original animated head hitbox shape is missing.")
		return
	var standing_head_position := head_shape.global_position
	movement_state.is_crouched = true
	visual.call("update_animation", 1.0 / 60.0)
	await create_timer(0.3).timeout
	visual.skeleton.force_update_all_bone_transforms()
	await process_frame
	var crouched_head_position := head_shape.global_position
	var crouch_hitbox_delta := standing_head_position.distance_to(crouched_head_position)
	if crouch_hitbox_delta < 0.02:
		_fail("Head hitbox did not follow the original crouch animation.")
		return

	var report := {
		"model": visual.model_name,
		"areas": [],
		"shapes": [],
		"bone_attachments": 0,
		"area_count": 0,
		"shape_count": 0,
		"enabled_area_count": enabled_count,
		"standing_head_position": _vec3(standing_head_position),
		"crouched_head_position": _vec3(crouched_head_position),
		"crouch_hitbox_delta": crouch_hitbox_delta,
	}
	for attachment in visual.skeleton.get_children():
		if not (attachment is BoneAttachment3D):
			continue
		report["bone_attachments"] += 1
		var bone_attachment := attachment as BoneAttachment3D
		for area_node in bone_attachment.get_children():
			if not (area_node is Area3D):
				continue
			var area := area_node as Area3D
			report["area_count"] += 1
			var area_data := {
				"path": str(area.get_path()),
				"name": area.name,
				"attachment": bone_attachment.name,
				"hitbox_index": area.get_meta("hitbox_index", -1),
				"hitbox_group": area.get_meta("hitbox_group", -1),
				"bone_index": bone_attachment.bone_idx,
				"bone_name": visual.skeleton.get_bone_name(bone_attachment.bone_idx),
				"collision_layer": area.collision_layer,
				"collision_mask": area.collision_mask,
				"monitoring": area.monitoring,
				"monitorable": area.monitorable,
				"shapes": [],
			}
			for shape_node in area.get_children():
				if not (shape_node is CollisionShape3D):
					continue
				var collision := shape_node as CollisionShape3D
				report["shape_count"] += 1
				var shape_data := {
					"name": collision.name,
					"shape_type": collision.shape.get_class() if collision.shape != null else "null",
					"local_position": _vec3(collision.position),
					"global_position": _vec3(collision.global_position),
					"local_size": _shape_size(collision.shape),
					"disabled": collision.disabled,
				}
				area_data["shapes"].append(shape_data)
				report["shapes"].append({
					"area": area.name,
					"attachment": bone_attachment.name,
					"hitbox_index": area.get_meta("hitbox_index", -1),
					"hitbox_group": area.get_meta("hitbox_group", -1),
					"bone_index": bone_attachment.bone_idx,
					"bone_name": visual.skeleton.get_bone_name(bone_attachment.bone_idx),
					"shape": shape_data,
				})
			report["areas"].append(area_data)
	print(JSON.stringify(report, "\t"))
	if report["shape_count"] != 21:
		_fail("Expected 21 original MDL hitboxes, found %d." % report["shape_count"])
		return
	if enabled_count != report["area_count"]:
		_fail("Not all original hitbox areas were enabled.")
		return
	for area_data in report["areas"]:
		if int(area_data["hitbox_group"]) < 0 or int(area_data["hitbox_group"]) > 8:
			_fail("An imported hitbox has an invalid CS hitgroup.")
			return
		if int(area_data["collision_layer"]) != 4 or int(area_data["collision_mask"]) != 0:
			_fail("Hitbox areas are not isolated on the dedicated bullet collision layer.")
			return
	print("CS16 animated hitbox hierarchy inspection passed.")
	player.queue_free()
	await process_frame
	quit(0)


func _find_shape_for_group(visual: CS16PlayerVisual, hitgroup: int) -> CollisionShape3D:
	for attachment in visual.skeleton.get_children():
		if not (attachment is BoneAttachment3D):
			continue
		for area_node in attachment.get_children():
			if area_node is Area3D and int(area_node.get_meta("hitbox_group", -1)) == hitgroup:
				for shape_node in area_node.get_children():
					if shape_node is CollisionShape3D:
						return shape_node as CollisionShape3D
	return null


func _vec3(value: Vector3) -> Array:
	return [value.x, value.y, value.z]


func _shape_size(shape: Shape3D) -> Array:
	if shape is BoxShape3D:
		var size := (shape as BoxShape3D).size
		return [size.x, size.y, size.z]
	if shape is CapsuleShape3D:
		var capsule := shape as CapsuleShape3D
		return [capsule.radius, capsule.height]
	if shape is SphereShape3D:
		return [(shape as SphereShape3D).radius]
	return []


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
