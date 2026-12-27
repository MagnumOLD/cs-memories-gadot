extends SceneTree

const CS16AnimationBlendScript = preload("res://scripts/cs16_animation_blend.gd")
var model_name := "arctic"
const POSITION_TOLERANCE := 0.00001
const ROTATION_TOLERANCE_DEGREES := 0.09


func _initialize() -> void:
	var user_args := OS.get_cmdline_user_args()
	if not user_args.is_empty():
		model_name = user_args[0].to_lower()
	if not FileAccess.file_exists("res://models/player/%s/animation_blends.json" % model_name):
		push_error("Unknown classic player model: %s" % model_name)
		quit(1)
		return
	var manifest_file := FileAccess.open("res://models/player/%s/animation_blends.json" % model_name, FileAccess.READ)
	if manifest_file == null:
		push_error("Player animation blend manifest missing")
		quit(1)
		return
	var manifest_variant: Variant = JSON.parse_string(manifest_file.get_as_text())
	manifest_file.close()
	if not (manifest_variant is Dictionary):
		push_error("Player animation blend manifest is invalid")
		quit(1)
		return
	var manifest: Dictionary = manifest_variant

	var packed := load("res://models/player/%s/%s.scn" % [model_name, model_name]) as PackedScene
	if packed == null:
		push_error("Classic player scene could not be loaded")
		quit(1)
		return
	var container := Node3D.new()
	get_root().add_child(container)
	var reference_root := packed.instantiate()
	var tested_root := packed.instantiate()
	container.add_child(reference_root)
	container.add_child(tested_root)

	var reference_player := reference_root.get_node_or_null("AnimationPlayer") as AnimationPlayer
	var reference_skeleton := reference_root.get_node_or_null("Skeleton3D") as Skeleton3D
	var tested_player := tested_root.get_node_or_null("AnimationPlayer") as AnimationPlayer
	var tested_skeleton := tested_root.get_node_or_null("Skeleton3D") as Skeleton3D
	if reference_player == null or reference_skeleton == null or tested_player == null or tested_skeleton == null:
		push_error("Player scene is missing AnimationPlayer or Skeleton3D")
		quit(1)
		return

	var controller = CS16AnimationBlendScript.new()
	if not controller.configure(tested_player, tested_skeleton, manifest):
		push_error("CS16 animation blend controller configuration failed")
		quit(1)
		return

	var nine_blend_sequence: Dictionary = {}
	var single_blend_sequence: Dictionary = {}
	var gait_sequence: Dictionary = {}
	for sequence in manifest.get("sequences", []):
		if int(sequence.get("blend_count", 0)) == 9 and int(sequence.get("frame_count", 0)) > 2 and nine_blend_sequence.is_empty():
			nine_blend_sequence = sequence
		if int(sequence.get("blend_count", 0)) == 1 and int(sequence.get("frame_count", 0)) > 2 and single_blend_sequence.is_empty():
			single_blend_sequence = sequence
		if str(sequence.get("original_name", "")).to_lower() == "walk":
			gait_sequence = sequence
	if nine_blend_sequence.is_empty() or single_blend_sequence.is_empty() or gait_sequence.is_empty():
		push_error("Could not find representative single-blend and nine-blend sequences")
		quit(1)
		return

	var tests: Array[Dictionary] = []
	var max_position_error := 0.0
	var max_rotation_error := 0.0
	var corner_tests := [
		{"yaw": 0.0, "pitch": 0.0, "blend_index": 0, "label": "top_left"},
		{"yaw": 255.0, "pitch": 0.0, "blend_index": 2, "label": "top_right"},
		{"yaw": 0.0, "pitch": 255.0, "blend_index": 6, "label": "bottom_left"},
		{"yaw": 255.0, "pitch": 255.0, "blend_index": 8, "label": "bottom_right"},
	]
	var nine_time := minf(0.2, float(nine_blend_sequence["frame_count"] - 1) / float(nine_blend_sequence["fps"]))
	for corner in corner_tests:
		var imported_name := _safe_import_name(str(nine_blend_sequence["imported_names"][int(corner["blend_index"])]))
		var result := _compare_controller_to_animation_player(
			controller, tested_skeleton, tested_player,
			reference_skeleton, reference_player,
			int(nine_blend_sequence["index"]), nine_time,
			float(corner["yaw"]), float(corner["pitch"]), imported_name, false
		)
		result["test"] = str(corner["label"])
		tests.append(result)
		max_position_error = maxf(max_position_error, float(result["max_position_error"]))
		max_rotation_error = maxf(max_rotation_error, float(result["max_rotation_error_degrees"]))

	var single_name := _safe_import_name(str(single_blend_sequence["imported_names"][0]))
	var single_time := minf(0.2, float(single_blend_sequence["frame_count"] - 1) / float(single_blend_sequence["fps"]))
	var single_result := _compare_controller_to_animation_player(
		controller, tested_skeleton, tested_player,
		reference_skeleton, reference_player,
		int(single_blend_sequence["index"]), single_time,
		127.0, 127.0, single_name, false
	)
	single_result["test"] = "single_blend"
	tests.append(single_result)
	max_position_error = maxf(max_position_error, float(single_result["max_position_error"]))
	max_rotation_error = maxf(max_rotation_error, float(single_result["max_rotation_error_degrees"]))

	var transition_test := _audit_sequence_transition(
		controller, tested_skeleton, tested_player, reference_skeleton, reference_player,
		nine_blend_sequence, single_blend_sequence, nine_time, single_time
	)
	var gait_test := _audit_gait_overlay(
		controller, tested_skeleton, tested_player, reference_skeleton, reference_player,
		nine_blend_sequence, gait_sequence, nine_time
	)
	var gait_frame_tests := {
		"gait_overlay_walk_allowed": CS16AnimationBlendScript.is_gait_overlay_allowed(3),
		"gait_overlay_death_disabled": not CS16AnimationBlendScript.is_gait_overlay_allowed(101),
		"gait_overlay_swim_disabled": not CS16AnimationBlendScript.is_gait_overlay_allowed(8),
		"gait_overlay_emotion_disabled": not CS16AnimationBlendScript.is_gait_overlay_allowed(198),
		"linear_movement": is_equal_approx(
			CS16AnimationBlendScript.advance_gait_frame(2.0, 0.1, 25.0,
				{"frame_count": 10, "fps": 30.0, "linear_movement": [100.0, 0.0, 0.0]}),
			4.5
		),
		"fps_fallback": is_equal_approx(
			CS16AnimationBlendScript.advance_gait_frame(2.0, 0.1, 0.0,
				{"frame_count": 40, "fps": 30.0, "linear_movement": [0.0, 0.0, 0.0]}),
			5.0
		),
		"wraps_frame_count": is_equal_approx(
			CS16AnimationBlendScript.advance_gait_frame(39.0, 0.1, 0.0,
				{"frame_count": 40, "fps": 30.0, "linear_movement": [0.0, 0.0, 0.0]}),
			2.0
		),
	}
	var math_tests := {
		"pitch_minus_15_degrees": CS16AnimationBlendScript.calculate_pitch_blend(-15.0) == 255,
		"pitch_zero_degrees": CS16AnimationBlendScript.calculate_pitch_blend(0.0) == 127,
		"pitch_plus_15_degrees": CS16AnimationBlendScript.calculate_pitch_blend(15.0) == 0,
		"yaw_minus_90_degrees": int(CS16AnimationBlendScript.calculate_yaw_blend(-90.0, 0.0)["blend"]) == 255,
		"yaw_zero_degrees": int(CS16AnimationBlendScript.calculate_yaw_blend(0.0, 0.0)["blend"]) == 128,
		"yaw_plus_90_degrees": int(CS16AnimationBlendScript.calculate_yaw_blend(90.0, 0.0)["blend"]) == 0,
		"yaw_reverse_at_180_degrees": float(CS16AnimationBlendScript.calculate_yaw_blend(180.0, 0.0)["movement_sign"]) == -1.0,
	}
	var math_passed := true
	for value in math_tests.values():
		if not bool(value):
			math_passed = false

	var tests_passed := true
	for result in tests:
		if not bool(result["passed"]):
			tests_passed = false
	var extended_tests_passed := bool(transition_test["passed"]) and bool(gait_test["passed"])
	for value in gait_frame_tests.values():
		if not bool(value):
			extended_tests_passed = false
	var report := {
		"model": model_name,
		"nine_blend_sequence_index": nine_blend_sequence["index"],
		"single_blend_sequence_index": single_blend_sequence["index"],
		"corner_and_single_clip_tests": tests,
		"blend_input_math_tests": math_tests,
		"sequence_transition_test": transition_test,
		"gait_overlay_test": gait_test,
		"gait_frame_tests": gait_frame_tests,
		"maximum_position_error_godot_units": max_position_error,
		"maximum_rotation_error_degrees": max_rotation_error,
		"position_tolerance_godot_units": POSITION_TOLERANCE,
		"rotation_tolerance_degrees": ROTATION_TOLERANCE_DEGREES,
		"passed": tests_passed and math_passed and extended_tests_passed,
		"limitations": [
			"Tests the base single-clip and 3x3 corner-selection pose application.",
			"Tests the 0.2-second sequence transition, GoldSrc lower-body gait overlay, and gait frame advancement.",
		]
	}
	var output := FileAccess.open("res://cs16-animation-blend-runtime-audit-%s.json" % model_name, FileAccess.WRITE)
	if output == null:
		push_error("Could not write CS16 animation blend runtime audit")
		quit(1)
		return
	output.store_string(JSON.stringify(report, "\t"))
	output.close()
	print(JSON.stringify(report, "\t"))
	if bool(report["passed"]):
		print("CS16 animation blend runtime audit passed.")
		quit(0)
	else:
		push_error("CS16 animation blend runtime audit failed.")
		quit(1)


func _compare_controller_to_animation_player(
		controller,
		tested_skeleton: Skeleton3D,
		tested_player: AnimationPlayer,
		reference_skeleton: Skeleton3D,
		reference_player: AnimationPlayer,
		sequence_index: int,
		time_seconds: float,
		yaw_blend: float,
		pitch_blend: float,
		reference_clip: String,
		gait_walk: bool
	) -> Dictionary:
	if not controller.apply_sequence(sequence_index, time_seconds, yaw_blend, pitch_blend, gait_walk, 0.2):
		return {"passed": false, "max_position_error": 999.0, "max_rotation_error_degrees": 999.0, "error": "controller rejected sequence"}
	reference_skeleton.reset_bone_poses()
	reference_player.play(reference_clip)
	reference_player.seek(time_seconds, true)
	reference_player.advance(0.0)
	var max_position_error := 0.0
	var max_rotation_error := 0.0
	for bone_index in range(tested_skeleton.get_bone_count()):
		var expected_position := reference_skeleton.get_bone_pose_position(bone_index)
		var expected_rotation := reference_skeleton.get_bone_pose_rotation(bone_index)
		var actual_position := tested_skeleton.get_bone_pose_position(bone_index)
		var actual_rotation := tested_skeleton.get_bone_pose_rotation(bone_index)
		max_position_error = maxf(max_position_error, expected_position.distance_to(actual_position))
		max_rotation_error = maxf(max_rotation_error, rad_to_deg(expected_rotation.angle_to(actual_rotation)))
	return {
		"reference_clip": reference_clip,
		"max_position_error": max_position_error,
		"max_rotation_error_degrees": max_rotation_error,
		"passed": max_position_error <= POSITION_TOLERANCE and max_rotation_error <= ROTATION_TOLERANCE_DEGREES,
	}


func _safe_import_name(value: String) -> String:
	return value.replace(" ", "_").replace("/", "_").to_lower()


func _audit_sequence_transition(
		controller,
		tested_skeleton: Skeleton3D,
		tested_player: AnimationPlayer,
		reference_skeleton: Skeleton3D,
		reference_player: AnimationPlayer,
		previous_sequence: Dictionary,
		next_sequence: Dictionary,
		previous_time: float,
		next_time: float
	) -> Dictionary:
	controller.configure(tested_player, tested_skeleton, _load_manifest(model_name))
	var previous_clip := _safe_import_name(str(previous_sequence["imported_names"][0]))
	var next_clip := _safe_import_name(str(next_sequence["imported_names"][0]))
	if not controller.apply_sequence(int(previous_sequence["index"]), previous_time, 0.0, 0.0):
		return {"passed": false, "error": "could not apply previous transition sequence"}
	var previous_positions: Array[Vector3] = []
	var previous_rotations: Array[Quaternion] = []
	for bone_index in range(tested_skeleton.get_bone_count()):
		previous_positions.append(tested_skeleton.get_bone_pose_position(bone_index))
		previous_rotations.append(tested_skeleton.get_bone_pose_rotation(bone_index))
	if not controller.apply_sequence(int(next_sequence["index"]), next_time, 127.0, 127.0, false, 0.1):
		return {"passed": false, "error": "could not apply next transition sequence"}
	reference_skeleton.reset_bone_poses()
	reference_player.play(next_clip)
	reference_player.seek(next_time, true)
	reference_player.advance(0.0)
	var max_position_error := 0.0
	var max_rotation_error := 0.0
	for bone_index in range(tested_skeleton.get_bone_count()):
		var expected_position := reference_skeleton.get_bone_pose_position(bone_index).lerp(previous_positions[bone_index], 0.5)
		var expected_rotation := reference_skeleton.get_bone_pose_rotation(bone_index).slerp(previous_rotations[bone_index], 0.5).normalized()
		max_position_error = maxf(max_position_error, expected_position.distance_to(tested_skeleton.get_bone_pose_position(bone_index)))
		max_rotation_error = maxf(max_rotation_error, rad_to_deg(expected_rotation.angle_to(tested_skeleton.get_bone_pose_rotation(bone_index))))
	return {
		"passed": max_position_error <= POSITION_TOLERANCE and max_rotation_error <= ROTATION_TOLERANCE_DEGREES,
		"max_position_error": max_position_error,
		"max_rotation_error_degrees": max_rotation_error,
		"transition_seconds": 0.2,
		"sampled_at_seconds": 0.1,
	}


func _audit_gait_overlay(
		controller,
		tested_skeleton: Skeleton3D,
		tested_player: AnimationPlayer,
		reference_skeleton: Skeleton3D,
		reference_player: AnimationPlayer,
		base_sequence: Dictionary,
		gait_sequence: Dictionary,
		base_time: float
	) -> Dictionary:
	controller.configure(tested_player, tested_skeleton, _load_manifest(model_name))
	var base_clip := _safe_import_name(str(base_sequence["imported_names"][0]))
	var gait_clip := _safe_import_name(str(gait_sequence["imported_names"][0]))
	var gait_time := 0.1
	if not controller.apply_sequence(
			int(base_sequence["index"]), base_time, 0.0, 0.0, false, 0.2,
			int(gait_sequence["index"]), gait_time, true):
		return {"passed": false, "error": "could not apply gait overlay"}

	reference_skeleton.reset_bone_poses()
	reference_player.play(base_clip)
	reference_player.seek(base_time, true)
	reference_player.advance(0.0)
	var base_positions: Array[Vector3] = []
	var base_rotations: Array[Quaternion] = []
	for bone_index in range(reference_skeleton.get_bone_count()):
		base_positions.append(reference_skeleton.get_bone_pose_position(bone_index))
		base_rotations.append(reference_skeleton.get_bone_pose_rotation(bone_index))

	reference_skeleton.reset_bone_poses()
	reference_player.play(gait_clip)
	reference_player.seek(gait_time, true)
	reference_player.advance(0.0)
	var gait_positions: Array[Vector3] = []
	var gait_rotations: Array[Quaternion] = []
	for bone_index in range(reference_skeleton.get_bone_count()):
		gait_positions.append(reference_skeleton.get_bone_pose_position(bone_index))
		gait_rotations.append(reference_skeleton.get_bone_pose_rotation(bone_index))

	var copy_gait_bones := true
	var max_position_error := 0.0
	var max_rotation_error := 0.0
	for bone_index in range(tested_skeleton.get_bone_count()):
		var bone_name := String(tested_skeleton.get_bone_name(bone_index))
		if bone_name == "Bip01 Spine":
			copy_gait_bones = false
		elif tested_skeleton.get_bone_parent(bone_index) >= 0:
			var parent_name := String(tested_skeleton.get_bone_name(tested_skeleton.get_bone_parent(bone_index)))
			if parent_name == "Bip01 Pelvis":
				copy_gait_bones = true
		var expected_position := gait_positions[bone_index] if copy_gait_bones else base_positions[bone_index]
		var expected_rotation := gait_rotations[bone_index] if copy_gait_bones else base_rotations[bone_index]
		max_position_error = maxf(max_position_error, expected_position.distance_to(tested_skeleton.get_bone_pose_position(bone_index)))
		max_rotation_error = maxf(max_rotation_error, rad_to_deg(expected_rotation.angle_to(tested_skeleton.get_bone_pose_rotation(bone_index))))
	return {
		"passed": max_position_error <= POSITION_TOLERANCE and max_rotation_error <= ROTATION_TOLERANCE_DEGREES,
		"max_position_error": max_position_error,
		"max_rotation_error_degrees": max_rotation_error,
		"gait_sequence_index": gait_sequence["index"],
		"gait_sequence_name": gait_sequence["original_name"],
	}


func _load_manifest(model_name: String) -> Dictionary:
	var file := FileAccess.open("res://models/player/%s/animation_blends.json" % model_name, FileAccess.READ)
	if file == null:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	return parsed if parsed is Dictionary else {}
