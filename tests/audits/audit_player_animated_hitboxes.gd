extends SceneTree

const MODEL_NAMES := ["arctic", "gign", "gsg9", "guerilla", "leet", "sas", "terror", "urban", "vip"]
const SAMPLE_SEQUENCE_INDICES := [1, 3, 4, 6, 8, 9, 101, 110]
const POSITION_TOLERANCE := 0.00001
const BASIS_TOLERANCE := 0.00001


func _initialize() -> void:
	call_deferred("_run_audit")


func _run_audit() -> void:
	await process_frame
	var model_reports: Array[Dictionary] = []
	var all_passed := true
	for model_name in MODEL_NAMES:
		var report: Dictionary = await _audit_model(model_name)
		model_reports.append(report)
		if not bool(report.get("passed", false)):
			all_passed = false
	var total_samples := 0
	var total_hitboxes := 0
	var max_position_error := 0.0
	var max_basis_error := 0.0
	for report in model_reports:
		total_samples += int(report.get("sample_count", 0))
		total_hitboxes = max(total_hitboxes, int(report.get("hitbox_count", 0)))
		max_position_error = maxf(max_position_error, float(report.get("max_position_error", 0.0)))
		max_basis_error = maxf(max_basis_error, float(report.get("max_basis_error", 0.0)))
	var result := {
		"models": model_reports,
		"model_count": model_reports.size(),
		"total_animation_samples": total_samples,
		"hitboxes_per_model": total_hitboxes,
		"max_position_error_godot_units": max_position_error,
		"max_basis_axis_error": max_basis_error,
		"position_tolerance_godot_units": POSITION_TOLERANCE,
		"basis_tolerance": BASIS_TOLERANCE,
		"passed": all_passed,
		"method": "For each model, sample representative idle, locomotion, jump, swim and death clips at first, middle and last frames; compare every BoneAttachment3D and CollisionShape3D global transform with the current Skeleton3D bone pose multiplied by its original bone-local transforms.",
	}
	var output := FileAccess.open("res://animated-player-hitbox-audit.json", FileAccess.WRITE)
	if output == null:
		push_error("Could not write animated player hitbox audit")
		quit(1)
		return
	output.store_string(JSON.stringify(result, "\t"))
	output.close()
	print(JSON.stringify(result, "\t"))
	if all_passed:
		print("Animated player hitbox audit passed.")
		quit(0)
	else:
		push_error("Animated player hitbox audit failed.")
		quit(1)


func _audit_model(model_name: String) -> Dictionary:
	var manifest_path := "res://models/player/%s/animation_blends.json" % model_name
	var manifest_file := FileAccess.open(manifest_path, FileAccess.READ)
	if manifest_file == null:
		return {"model": model_name, "passed": false, "error": "animation manifest missing"}
	var parsed: Variant = JSON.parse_string(manifest_file.get_as_text())
	manifest_file.close()
	if not (parsed is Dictionary):
		return {"model": model_name, "passed": false, "error": "animation manifest invalid"}
	var manifest: Dictionary = parsed

	var scene_path := "res://models/player/%s/%s.scn" % [model_name, model_name]
	var packed := load(scene_path) as PackedScene
	if packed == null:
		return {"model": model_name, "passed": false, "error": "player scene missing"}
	var model_root := packed.instantiate() as Node3D
	if model_root == null:
		return {"model": model_name, "passed": false, "error": "player scene root is not Node3D"}
	get_root().add_child(model_root)
	await process_frame

	var skeleton := model_root.find_child("Skeleton3D", true, false) as Skeleton3D
	var animation_player := model_root.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if skeleton == null or animation_player == null:
		model_root.queue_free()
		return {"model": model_name, "passed": false, "error": "Skeleton3D or AnimationPlayer missing"}

	var attachments: Array[BoneAttachment3D] = []
	var shape_count := 0
	for child in skeleton.get_children():
		if child is BoneAttachment3D:
			var attachment := child as BoneAttachment3D
			if attachment.bone_idx < 0 or attachment.bone_idx >= skeleton.get_bone_count():
				model_root.queue_free()
				return {"model": model_name, "passed": false, "error": "invalid hitbox bone attachment"}
			attachments.append(attachment)
			for area_node in attachment.get_children():
				if area_node is Area3D:
					for shape_node in area_node.get_children():
						if shape_node is CollisionShape3D:
							shape_count += 1
	if attachments.is_empty() or shape_count == 0:
		model_root.queue_free()
		return {"model": model_name, "passed": false, "error": "no bone-attached hitbox shapes found"}

	var sequence_lookup: Dictionary = {}
	for sequence in manifest.get("sequences", []):
		sequence_lookup[int(sequence["index"])] = sequence
	var sample_count := 0
	var max_position_error := 0.0
	var max_basis_error := 0.0
	var errors: Array[String] = []
	var first_mismatch: Dictionary = {}
	for sequence_index in SAMPLE_SEQUENCE_INDICES:
		var sequence: Dictionary = sequence_lookup.get(sequence_index, {})
		if sequence.is_empty():
			errors.append("missing sequence %d" % sequence_index)
			continue
		var imported_names: Array = sequence.get("imported_names", [])
		if imported_names.is_empty():
			errors.append("sequence %d has no imported clips" % sequence_index)
			continue
		var clip_name := _safe_import_name(str(imported_names[0]))
		if not animation_player.has_animation(clip_name):
			errors.append("missing animation clip %s" % clip_name)
			continue
		var animation := animation_player.get_animation(clip_name)
		var frame_count := int(sequence.get("frame_count", 0))
		var fps := float(sequence.get("fps", 0.0))
		if frame_count <= 0 or fps <= 0.0:
			errors.append("invalid frame metadata for sequence %d" % sequence_index)
			continue
		var sample_frames: Array[int] = [0, int((frame_count - 1) / 2), frame_count - 1]
		var seen_frames: Dictionary = {}
		for frame_index in sample_frames:
			if seen_frames.has(frame_index):
				continue
			seen_frames[frame_index] = true
			var sample_time := minf(float(frame_index) / fps, animation.length)
			skeleton.reset_bone_poses()
			animation_player.play(clip_name)
			animation_player.seek(sample_time, true)
			animation_player.advance(0.0)
			skeleton.force_update_all_bone_transforms()
			await process_frame
			skeleton.force_update_all_bone_transforms()
			for attachment in attachments:
				var bone_index := attachment.bone_idx
				# BoneAttachment3D already replaces its local transform with the bone's global pose
				# inside the Skeleton3D. Multiplying the bone pose again would apply it twice.
				var expected_attachment := skeleton.global_transform * attachment.transform
				var actual_attachment := attachment.global_transform
				var attachment_position_error := expected_attachment.origin.distance_to(actual_attachment.origin)
				var attachment_basis_error := _basis_axis_error(expected_attachment.basis, actual_attachment.basis)
				max_position_error = maxf(max_position_error, attachment_position_error)
				max_basis_error = maxf(max_basis_error, attachment_basis_error)
				if first_mismatch.is_empty() and (attachment_position_error > POSITION_TOLERANCE or attachment_basis_error > BASIS_TOLERANCE):
					first_mismatch = {
						"sequence_index": sequence_index,
						"frame_index": frame_index,
						"bone_index": bone_index,
						"bone_name": skeleton.get_bone_name(bone_index),
						"expected_origin": _vec3_array(expected_attachment.origin),
						"actual_origin": _vec3_array(actual_attachment.origin),
						"expected_basis_x": _vec3_array(expected_attachment.basis.x),
						"actual_basis_x": _vec3_array(actual_attachment.basis.x),
						"attachment_local_origin": _vec3_array(attachment.transform.origin),
						"skeleton_global_origin": _vec3_array(skeleton.global_transform.origin),
					"bone_global_pose_origin": _vec3_array(skeleton.get_bone_global_pose(bone_index).origin),
					}
				for area_node in attachment.get_children():
					if not (area_node is Area3D):
						continue
					var area := area_node as Area3D
					for shape_node in area.get_children():
						if not (shape_node is CollisionShape3D):
							continue
						var collision := shape_node as CollisionShape3D
						var expected_shape := expected_attachment * area.transform * collision.transform
						var actual_shape := collision.global_transform
						max_position_error = maxf(max_position_error, expected_shape.origin.distance_to(actual_shape.origin))
						max_basis_error = maxf(max_basis_error, _basis_axis_error(expected_shape.basis, actual_shape.basis))
				sample_count += 1
	model_root.queue_free()
	return {
		"model": model_name,
		"attachment_count": attachments.size(),
		"hitbox_count": shape_count,
		"sample_count": sample_count,
		"max_position_error": max_position_error,
		"max_basis_error": max_basis_error,
		"first_mismatch": first_mismatch,
		"errors": errors,
		"passed": errors.is_empty() and max_position_error <= POSITION_TOLERANCE and max_basis_error <= BASIS_TOLERANCE,
	}


func _vec3_array(value: Vector3) -> Array[float]:
	return [value.x, value.y, value.z]


func _basis_axis_error(expected: Basis, actual: Basis) -> float:
	return maxf(
		expected.x.distance_to(actual.x),
		maxf(expected.y.distance_to(actual.y), expected.z.distance_to(actual.z))
	)


func _safe_import_name(value: String) -> String:
	return value.replace(" ", "_").replace("/", "_").to_lower()
