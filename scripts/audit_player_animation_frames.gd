extends SceneTree
## Compares every imported bone transform at every source MDL animation frame.
## This validates animation data, not rendered screenshots or runtime hit registration.

const MODEL_NAMES := [
	"arctic", "gign", "gsg9", "guerilla", "leet",
	"sas", "terror", "urban", "vip",
]
const UNIT_SCALE := 0.025
const POSITION_TOLERANCE := 0.0006
const ROTATION_TOLERANCE_DEGREES := 0.075
const MDL_HEADER_SIZE := 244
const MDL_BONE_SIZE := 112
const MDL_SEQUENCE_SIZE := 176


func _initialize() -> void:
	var model_results: Array[Dictionary] = []
	var total_sequences := 0
	var total_blend_clips := 0
	var total_frames := 0
	var total_bone_samples := 0
	var global_max_position_error := 0.0
	var global_max_rotation_error_degrees := 0.0
	var failures: Array[String] = []

	var import_audit_file := FileAccess.open("res://player-animation-import-audit.json", FileAccess.READ)
	if import_audit_file == null:
		push_error("Animation metadata audit report is missing")
		quit(1)
		return
	var import_audit_variant: Variant = JSON.parse_string(import_audit_file.get_as_text())
	import_audit_file.close()
	if not (import_audit_variant is Dictionary):
		push_error("Animation metadata audit report is invalid")
		quit(1)
		return
	var import_audit: Dictionary = import_audit_variant

	for model_name in MODEL_NAMES:
		var result := _audit_model(model_name, import_audit)
		model_results.append(result)
		total_sequences += int(result.get("sequence_count", 0))
		total_blend_clips += int(result.get("blend_clip_count", 0))
		total_frames += int(result.get("frame_count", 0))
		total_bone_samples += int(result.get("bone_sample_count", 0))
		global_max_position_error = maxf(global_max_position_error, float(result.get("max_position_error", 0.0)))
		global_max_rotation_error_degrees = maxf(global_max_rotation_error_degrees, float(result.get("max_rotation_error_degrees", 0.0)))
		if not bool(result.get("passed", false)):
			failures.append(model_name + ": " + str(result.get("failure_reason", "unknown mismatch")))

	var report := {
		"method": "Decode source MDL v10 RLE bone channels and compare every source frame against Godot Animation.track_interpolate values.",
		"position_tolerance_godot_units": POSITION_TOLERANCE,
		"rotation_tolerance_degrees": ROTATION_TOLERANCE_DEGREES,
		"models": model_results,
		"total_sequences_compared": total_sequences,
		"total_blend_clips_compared": total_blend_clips,
		"total_source_frames_compared": total_frames,
		"total_bone_frame_samples_compared": total_bone_samples,
		"maximum_position_error_godot_units": global_max_position_error,
		"maximum_rotation_error_degrees": global_max_rotation_error_degrees,
		"passed": failures.is_empty(),
		"failures": failures,
		"limitations": [
			"Compares local bone position and rotation values at source frame times; it does not compare rendered pixels.",
			"Only the first animation blend is checked, matching the current importer implementation.",
			"Root motion extraction and hitbox attachment transforms during animation are separate checks.",
		]
	}
	var output := FileAccess.open("res://player-animation-frame-audit.json", FileAccess.WRITE)
	if output == null:
		push_error("Could not write player-animation-frame-audit.json")
		quit(1)
		return
	output.store_string(JSON.stringify(report, "\t"))
	output.close()
	print(JSON.stringify(report, "\t"))
	if failures.is_empty():
		print("Classic player animation frame audit passed.")
		quit(0)
	else:
		push_error("Classic player animation frame audit failed: " + "; ".join(failures))
		quit(1)


func _audit_model(model_name: String, import_audit: Dictionary) -> Dictionary:
	var mdl_path := "res://models/player/%s/%s.mdl" % [model_name, model_name]
	var scene_path := "res://models/player/%s/%s.scn" % [model_name, model_name]
	var file := FileAccess.open(mdl_path, FileAccess.READ)
	if file == null:
		return {"model": model_name, "passed": false, "failure_reason": "source MDL could not be opened"}
	if file.get_length() < MDL_HEADER_SIZE:
		return {"model": model_name, "passed": false, "failure_reason": "source MDL header is truncated"}

	file.seek(140)
	var bone_count := file.get_32()
	var bone_offset := file.get_32()
	file.seek(164)
	var sequence_count := file.get_32()
	var sequence_offset := file.get_32()
	if bone_count <= 0 or bone_count > 128 or sequence_count <= 0 or sequence_count > 2048:
		return {"model": model_name, "passed": false, "failure_reason": "invalid bone or sequence count"}
	if bone_offset < MDL_HEADER_SIZE or bone_offset + bone_count * MDL_BONE_SIZE > file.get_length():
		return {"model": model_name, "passed": false, "failure_reason": "bone table lies outside source MDL"}
	if sequence_offset < MDL_HEADER_SIZE or sequence_offset + sequence_count * MDL_SEQUENCE_SIZE > file.get_length():
		return {"model": model_name, "passed": false, "failure_reason": "sequence table lies outside source MDL"}

	var bones: Array[Dictionary] = []
	for bone_index in range(bone_count):
		file.seek(bone_offset + bone_index * MDL_BONE_SIZE)
		var bone_name := _read_c_string(file, 32)
		file.get_32() # parent
		file.get_32() # flags
		for controller_index in range(6):
			file.get_32()
		var values: Array[float] = []
		var scales: Array[float] = []
		for channel in range(6):
			values.append(file.get_float())
		for channel in range(6):
			scales.append(file.get_float())
		bones.append({"name": bone_name, "values": values, "scales": scales})

	var source_model_report: Dictionary = {}
	for model_report in import_audit.get("models", []):
		if str(model_report.get("model", "")) == model_name:
			source_model_report = model_report
			break
	if source_model_report.is_empty():
		return {"model": model_name, "passed": false, "failure_reason": "animation metadata report is missing this model"}
	var sequence_comparisons: Array = source_model_report.get("duration_comparisons", [])
	var expected_blend_count := 0
	for sequence_index in range(sequence_count):
		file.seek(sequence_offset + sequence_index * MDL_SEQUENCE_SIZE + 120)
		expected_blend_count += file.get_32()
	if sequence_comparisons.size() != expected_blend_count:
		return {"model": model_name, "passed": false, "failure_reason": "metadata report blend count does not match original MDL"}

	var sequences: Array[Dictionary] = []
	for comparison in sequence_comparisons:
		var sequence_index := int(comparison["index"])
		var blend_index := int(comparison["blend_index"])
		if sequence_index < 0 or sequence_index >= sequence_count:
			return {"model": model_name, "passed": false, "failure_reason": "metadata report has an invalid sequence index"}
		var offset := sequence_offset + sequence_index * MDL_SEQUENCE_SIZE
		file.seek(offset + 120)
		var blend_count := file.get_32()
		var base_animation_offset := file.get_32()
		file.seek(offset + 156)
		var sequence_group := file.get_32()
		file.seek(offset + 56)
		var mdl_frame_count := file.get_32()
		file.seek(offset + 32)
		var mdl_fps := file.get_float()
		var frame_count := int(comparison["source_frames"])
		var fps := float(comparison["source_fps"])
		if blend_index < 0 or blend_index >= blend_count:
			return {"model": model_name, "passed": false, "failure_reason": "invalid blend index %d for source sequence %d" % [blend_index, sequence_index]}
		if mdl_frame_count != frame_count or absf(mdl_fps - fps) > 0.0001:
			return {"model": model_name, "passed": false, "failure_reason": "source sequence metadata differs at index %d" % sequence_index}
		var animation_offset := base_animation_offset + blend_index * bone_count * 12
		sequences.append({
			"index": sequence_index,
			"blend_index": blend_index,
			"name": str(comparison["name"]),
			"imported_name": str(comparison["import_name"]).to_lower(),
			"fps": fps,
			"frame_count": frame_count,
			"animation_offset": animation_offset,
			"sequence_group": sequence_group,
		})

	var packed := load(scene_path) as PackedScene
	if packed == null:
		return {"model": model_name, "passed": false, "failure_reason": "imported PackedScene could not be loaded"}
	var model_root := packed.instantiate()
	var animation_player := model_root.get_node_or_null("AnimationPlayer") as AnimationPlayer
	var skeleton := model_root.get_node_or_null("Skeleton3D") as Skeleton3D
	if animation_player == null or skeleton == null:
		model_root.free()
		return {"model": model_name, "passed": false, "failure_reason": "AnimationPlayer or Skeleton3D missing"}
	if skeleton.get_bone_count() != bone_count:
		model_root.free()
		return {"model": model_name, "passed": false, "failure_reason": "source and imported skeleton bone counts differ"}

	var sequence_results: Array[Dictionary] = []
	var model_frames := 0
	var model_samples := 0
	var model_max_position_error := 0.0
	var model_max_rotation_error := 0.0
	var failure_reason := ""

	for sequence in sequences:
		if int(sequence["sequence_group"]) != 0:
			failure_reason = "sequence %d uses unsupported external sequence group %d" % [sequence["index"], sequence["sequence_group"]]
			break
		var expected_animation_name := str(sequence["imported_name"])
		if not animation_player.has_animation(expected_animation_name):
			var available_names: Array[String] = []
			for available_name in animation_player.get_animation_list():
				available_names.append(String(available_name))
			failure_reason = "imported animation missing: %s; available names start with: %s" % [expected_animation_name, str(available_names.slice(0, 12))]
			break
		var animation := animation_player.get_animation(expected_animation_name)

		var position_tracks: Array[int] = []
		var rotation_tracks: Array[int] = []
		for bone_index in range(bone_count):
			var bone_name := str(bones[bone_index]["name"])
			var path := NodePath("Skeleton3D:" + bone_name)
			var position_track := animation.find_track(path, Animation.TYPE_POSITION_3D)
			var rotation_track := animation.find_track(path, Animation.TYPE_ROTATION_3D)
			if position_track < 0 or rotation_track < 0:
				failure_reason = "%s: missing position/rotation track for bone %s" % [expected_animation_name, bone_name]
				break
			position_tracks.append(position_track)
			rotation_tracks.append(rotation_track)
		if not failure_reason.is_empty():
			break

		var decoded := _decode_source_frames(file, sequence, bones)
		if not bool(decoded.get("valid", false)):
			failure_reason = "%s: %s" % [expected_animation_name, decoded.get("error", "source animation decode failed")]
			break
		var frames: Array = decoded["frames"]
		var sequence_max_position_error := 0.0
		var sequence_max_rotation_error := 0.0
		var worst_bone := ""
		var worst_frame := -1

		for frame_index in range(frames.size()):
			var channels: Array = frames[frame_index]
			var time_seconds := float(frame_index) / float(sequence["fps"])
			for bone_index in range(bone_count):
				var base := bone_index * 6
				var expected_position := Vector3(
					float(channels[base]) * UNIT_SCALE,
					float(channels[base + 2]) * UNIT_SCALE,
					-float(channels[base + 1]) * UNIT_SCALE
				)
				var expected_rotation := _euler_to_godot_quaternion(
					float(channels[base + 3]),
					float(channels[base + 4]),
					float(channels[base + 5])
				)
				var actual_position := _sample_vector3_track(animation, position_tracks[bone_index], time_seconds)
				var actual_rotation := _sample_quaternion_track(animation, rotation_tracks[bone_index], time_seconds)
				var position_error := expected_position.distance_to(actual_position)
				var rotation_error := rad_to_deg(expected_rotation.angle_to(actual_rotation))
				sequence_max_position_error = maxf(sequence_max_position_error, position_error)
				sequence_max_rotation_error = maxf(sequence_max_rotation_error, rotation_error)
				if position_error >= sequence_max_position_error or rotation_error >= sequence_max_rotation_error:
					worst_bone = str(bones[bone_index]["name"])
					worst_frame = frame_index
				model_samples += 1
		model_frames += frames.size()
		model_max_position_error = maxf(model_max_position_error, sequence_max_position_error)
		model_max_rotation_error = maxf(model_max_rotation_error, sequence_max_rotation_error)
		sequence_results.append({
			"index": sequence["index"],
			"blend_index": sequence["blend_index"],
			"name": sequence["name"],
			"imported_name": expected_animation_name,
			"frame_count": frames.size(),
			"bone_samples": frames.size() * bone_count,
			"max_position_error_godot_units": sequence_max_position_error,
			"max_rotation_error_degrees": sequence_max_rotation_error,
			"worst_bone": worst_bone,
			"worst_frame": worst_frame,
		})

	model_root.free()
	var passed := failure_reason.is_empty() and model_max_position_error <= POSITION_TOLERANCE and model_max_rotation_error <= ROTATION_TOLERANCE_DEGREES and sequence_results.size() == expected_blend_count
	if failure_reason.is_empty() and model_max_position_error > POSITION_TOLERANCE:
		failure_reason = "position interpolation error %.7f exceeds %.7f Godot units" % [model_max_position_error, POSITION_TOLERANCE]
	if failure_reason.is_empty() and model_max_rotation_error > ROTATION_TOLERANCE_DEGREES:
		failure_reason = "rotation interpolation error %.6f degrees exceeds %.6f degrees" % [model_max_rotation_error, ROTATION_TOLERANCE_DEGREES]
	if failure_reason.is_empty() and sequence_results.size() != expected_blend_count:
		failure_reason = "not all source animation blends were compared"
	return {
		"model": model_name,
		"source_bone_count": bone_count,
		"sequence_count": sequence_count,
		"blend_clip_count": sequence_results.size(),
		"frame_count": model_frames,
		"bone_sample_count": model_samples,
		"max_position_error": model_max_position_error,
		"max_rotation_error_degrees": model_max_rotation_error,
		"sequences": sequence_results,
		"passed": passed,
		"failure_reason": failure_reason,
	}


func _sample_vector3_track(animation: Animation, track_index: int, time_seconds: float) -> Vector3:
	var key_count := animation.track_get_key_count(track_index)
	if key_count <= 0:
		return Vector3.ZERO
	var first_time := animation.track_get_key_time(track_index, 0)
	if time_seconds <= first_time:
		return animation.track_get_key_value(track_index, 0)
	var last_index := key_count - 1
	var last_time := animation.track_get_key_time(track_index, last_index)
	if time_seconds >= last_time:
		return animation.track_get_key_value(track_index, last_index)
	for key_index in range(1, key_count):
		var next_time := animation.track_get_key_time(track_index, key_index)
		if time_seconds <= next_time:
			var previous_time := animation.track_get_key_time(track_index, key_index - 1)
			var span := next_time - previous_time
			if span <= 0.0000001:
				return animation.track_get_key_value(track_index, key_index)
			var weight := clampf((time_seconds - previous_time) / span, 0.0, 1.0)
			var previous_value: Vector3 = animation.track_get_key_value(track_index, key_index - 1)
			var next_value: Vector3 = animation.track_get_key_value(track_index, key_index)
			return previous_value.lerp(next_value, weight)
	return animation.track_get_key_value(track_index, last_index)


func _sample_quaternion_track(animation: Animation, track_index: int, time_seconds: float) -> Quaternion:
	var key_count := animation.track_get_key_count(track_index)
	if key_count <= 0:
		return Quaternion.IDENTITY
	var first_time := animation.track_get_key_time(track_index, 0)
	if time_seconds <= first_time:
		return animation.track_get_key_value(track_index, 0)
	var last_index := key_count - 1
	var last_time := animation.track_get_key_time(track_index, last_index)
	if time_seconds >= last_time:
		return animation.track_get_key_value(track_index, last_index)
	for key_index in range(1, key_count):
		var next_time := animation.track_get_key_time(track_index, key_index)
		if time_seconds <= next_time:
			var previous_time := animation.track_get_key_time(track_index, key_index - 1)
			var span := next_time - previous_time
			if span <= 0.0000001:
				return animation.track_get_key_value(track_index, key_index)
			var weight := clampf((time_seconds - previous_time) / span, 0.0, 1.0)
			var previous_value: Quaternion = animation.track_get_key_value(track_index, key_index - 1)
			var next_value: Quaternion = animation.track_get_key_value(track_index, key_index)
			return previous_value.slerp(next_value, weight).normalized()
	return animation.track_get_key_value(track_index, last_index)


func _decode_source_frames(file: FileAccess, sequence: Dictionary, bones: Array[Dictionary]) -> Dictionary:
	var frame_count := int(sequence["frame_count"])
	var bone_count := bones.size()
	var frames: Array = []
	for frame_index in range(frame_count):
		var channels: Array[float] = []
		channels.resize(bone_count * 6)
		frames.append(channels)

	var animation_offset := int(sequence["animation_offset"])
	if animation_offset <= 0 or animation_offset + bone_count * 12 > file.get_length():
		return {"valid": false, "error": "animation header table lies outside MDL"}
	for bone_index in range(bone_count):
		file.seek(animation_offset + bone_index * 12)
		var channel_offsets: Array[int] = []
		for channel in range(6):
			var raw_offset := file.get_16()
			if raw_offset < 0:
				raw_offset += 65536
			channel_offsets.append(raw_offset)
		for channel in range(6):
			var bone_values: Array = bones[bone_index]["values"]
			var bone_scales: Array = bones[bone_index]["scales"]
			var base_value := float(bone_values[channel])
			var scale := float(bone_scales[channel])
			var relative_offset := int(channel_offsets[channel])
			if relative_offset == 0:
				for frame_index in range(frame_count):
					var channels: Array = frames[frame_index]
					channels[bone_index * 6 + channel] = base_value
					frames[frame_index] = channels
				continue

			var cursor := animation_offset + bone_index * 12 + relative_offset
			var decoded_frame := 0
			while decoded_frame < frame_count:
				if cursor + 2 > file.get_length():
					return {"valid": false, "error": "RLE channel header lies outside MDL"}
				file.seek(cursor)
				var valid := file.get_8()
				var total := file.get_8()
				cursor += 2
				if total == 0:
					break
				if cursor + valid * 2 > file.get_length():
					return {"valid": false, "error": "RLE channel values lie outside MDL"}
				var run_values: Array[int] = []
				for value_index in range(valid):
					file.seek(cursor + value_index * 2)
					var sample_value := file.get_16()
					if sample_value > 32767:
						sample_value -= 65536
					run_values.append(sample_value)
				for run_frame in range(total):
					if decoded_frame >= frame_count:
						break
					var value := base_value
					if valid > 0:
						value += float(run_values[min(run_frame, valid - 1)]) * scale
					var frame_channels: Array = frames[decoded_frame]
					frame_channels[bone_index * 6 + channel] = value
					frames[decoded_frame] = frame_channels
					decoded_frame += 1
				cursor += valid * 2
	return {"valid": true, "frames": frames}


func _read_c_string(file: FileAccess, length: int) -> String:
	var bytes := file.get_buffer(length)
	var terminator := bytes.find(0)
	if terminator >= 0:
		bytes = bytes.slice(0, terminator)
	return bytes.get_string_from_ascii()


func _euler_to_godot_quaternion(x: float, y: float, z: float) -> Quaternion:
	var cx := cos(x * 0.5)
	var sx := sin(x * 0.5)
	var cy := cos(y * 0.5)
	var sy := sin(y * 0.5)
	var cz := cos(z * 0.5)
	var sz := sin(z * 0.5)
	var qx := sx * cy * cz - cx * sy * sz
	var qy := cx * sy * cz + sx * cy * sz
	var qz := cx * cy * sz - sx * sy * cz
	var qw := cx * cy * cz + sx * sy * sz
	return Quaternion(qx, qz, -qy, qw).normalized()
