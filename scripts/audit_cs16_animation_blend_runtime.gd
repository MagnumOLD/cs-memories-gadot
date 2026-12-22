extends SceneTree

const CS16AnimationBlendScript = preload("res://scripts/cs16_animation_blend.gd")
const MODEL_NAME := "arctic"
const POSITION_TOLERANCE := 0.00001
const ROTATION_TOLERANCE_DEGREES := 0.001


func _initialize() -> void:
	var manifest_file := FileAccess.open("res://models/player/%s/animation_blends.json" % MODEL_NAME, FileAccess.READ)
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

	var packed := load("res://models/player/%s/%s.scn" % [MODEL_NAME, MODEL_NAME]) as PackedScene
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
	for sequence in manifest.get("sequences", []):
		if int(sequence.get("blend_count", 0)) == 9 and int(sequence.get("frame_count", 0)) > 2 and nine_blend_sequence.is_empty():
			nine_blend_sequence = sequence
		if int(sequence.get("blend_count", 0)) == 1 and int(sequence.get("frame_count", 0)) > 2 and single_blend_sequence.is_empty():
			single_blend_sequence = sequence
	if nine_blend_sequence.is_empty() or single_blend_sequence.is_empty():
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
	var report := {
		"model": MODEL_NAME,
		"nine_blend_sequence_index": nine_blend_sequence["index"],
		"single_blend_sequence_index": single_blend_sequence["index"],
		"corner_and_single_clip_tests": tests,
		"blend_input_math_tests": math_tests,
		"maximum_position_error_godot_units": max_position_error,
		"maximum_rotation_error_degrees": max_rotation_error,
		"position_tolerance_godot_units": POSITION_TOLERANCE,
		"rotation_tolerance_degrees": ROTATION_TOLERANCE_DEGREES,
		"passed": tests_passed and math_passed,
		"limitations": [
			"Tests the base single-clip and 3x3 corner-selection pose application.",
			"Continuous gait overlay and 0.2-second sequence transitions are not implemented yet.",
		]
	}
	var output := FileAccess.open("res://cs16-animation-blend-runtime-audit.json", FileAccess.WRITE)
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
	if not controller.apply_sequence(sequence_index, time_seconds, yaw_blend, pitch_blend, gait_walk):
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
