extends RefCounted
class_name CS16AnimationBlend
## Reproduces the CS 1.6 3x3 player animation blend using the original
## horizontal-then-vertical position lerp and quaternion slerp algorithm.

var _animation_player: AnimationPlayer
var _skeleton: Skeleton3D
var _sequences: Dictionary = {}
var _clip_cache: Dictionary = {}
var _bone_names: Array[String] = []


func configure(animation_player: AnimationPlayer, skeleton: Skeleton3D, manifest: Dictionary) -> bool:
	if animation_player == null or skeleton == null:
		return false
	if int(manifest.get("format_version", 0)) != 1:
		return false
	_animation_player = animation_player
	_skeleton = skeleton
	_sequences.clear()
	_clip_cache.clear()
	_bone_names.clear()
	_animation_player.stop()
	for bone_index in range(_skeleton.get_bone_count()):
		_bone_names.append(String(_skeleton.get_bone_name(bone_index)))
	for sequence in manifest.get("sequences", []):
		_sequences[int(sequence["index"])] = sequence
	_skeleton.reset_bone_poses()
	return not _sequences.is_empty()


func apply_sequence(
		sequence_index: int,
		time_seconds: float,
		yaw_blend: float = 127.0,
		pitch_blend: float = 127.0,
		gait_sequence_is_walk: bool = false
	) -> bool:
	if _animation_player == null or _skeleton == null:
		return false
	var sequence: Dictionary = _sequences.get(sequence_index, {})
	if sequence.is_empty():
		return false
	var blend_count := int(sequence.get("blend_count", 0))
	var clip_names: Array = sequence.get("imported_names", [])
	if clip_names.size() != blend_count:
		return false

	if blend_count == 1:
		var clip := _get_clip_data(str(clip_names[0]))
		if clip.is_empty():
			return false
		var clip_time := _normalize_clip_time(clip, time_seconds)
		for bone_index in range(_bone_names.size()):
			var position := _sample_vector3(clip, bone_index, clip_time)
			var rotation := _sample_quaternion(clip, bone_index, clip_time)
			_skeleton.set_bone_pose_position(bone_index, position)
			_skeleton.set_bone_pose_rotation(bone_index, rotation)
	elif blend_count == 9:
		var blend := _select_9way_blends(yaw_blend, pitch_blend, gait_sequence_is_walk)
		var clips: Array[Dictionary] = []
		for blend_index in blend["indices"]:
			var clip := _get_clip_data(str(clip_names[int(blend_index)]))
			if clip.is_empty():
				return false
			clip["sample_time"] = _normalize_clip_time(clip, time_seconds)
			clips.append(clip)
		var yaw_weight := float(blend["yaw_weight"])
		var pitch_weight := float(blend["pitch_weight"])
		for bone_index in range(_bone_names.size()):
			var p0 := _sample_vector3(clips[0], bone_index, clips[0]["sample_time"])
			var p1 := _sample_vector3(clips[1], bone_index, clips[1]["sample_time"])
			var p2 := _sample_vector3(clips[2], bone_index, clips[2]["sample_time"])
			var p3 := _sample_vector3(clips[3], bone_index, clips[3]["sample_time"])
			var q0 := _sample_quaternion(clips[0], bone_index, clips[0]["sample_time"])
			var q1 := _sample_quaternion(clips[1], bone_index, clips[1]["sample_time"])
			var q2 := _sample_quaternion(clips[2], bone_index, clips[2]["sample_time"])
			var q3 := _sample_quaternion(clips[3], bone_index, clips[3]["sample_time"])
			var upper_position := p0.lerp(p1, yaw_weight)
			var lower_position := p2.lerp(p3, yaw_weight)
			var upper_rotation := q0.slerp(q1, yaw_weight).normalized()
			var lower_rotation := q2.slerp(q3, yaw_weight).normalized()
			var final_position := upper_position.lerp(lower_position, pitch_weight)
			var final_rotation := upper_rotation.slerp(lower_rotation, pitch_weight).normalized()
			_skeleton.set_bone_pose_position(bone_index, final_position)
			_skeleton.set_bone_pose_rotation(bone_index, final_rotation)
	else:
		return false

	_skeleton.force_update_all_bone_transforms()
	return true


static func calculate_pitch_blend(pitch_degrees: float) -> int:
	var pitch_value := pitch_degrees * 3.0
	if pitch_value <= -45.0:
		return 255
	if pitch_value >= 45.0:
		return 0
	return int(255.0 * (45.0 - pitch_value) / 90.0)


static func calculate_yaw_blend(player_yaw: float, gait_yaw: float) -> Dictionary:
	var yaw_delta := fmod(player_yaw - gait_yaw, 360.0)
	if yaw_delta < -180.0:
		yaw_delta += 360.0
	elif yaw_delta > 180.0:
		yaw_delta -= 360.0
	var movement_sign := 1.0
	if yaw_delta > 120.0:
		gait_yaw -= 180.0
		movement_sign = -1.0
		yaw_delta -= 180.0
	elif yaw_delta < -120.0:
		gait_yaw += 180.0
		movement_sign = -1.0
		yaw_delta += 180.0
	var blend_value := 255.0 - clampf((yaw_delta / 90.0) * 128.0 + 127.0, 0.0, 255.0)
	return {
		"blend": int(blend_value),
		"gait_yaw": fposmod(gait_yaw, 360.0),
		"movement_sign": movement_sign,
	}


func _select_9way_blends(yaw_blend: float, pitch_blend: float, gait_sequence_is_walk: bool) -> Dictionary:
	var yaw_value := clampf(yaw_blend, 0.0, 255.0)
	var pitch_value := clampf(pitch_blend, 0.0, 255.0)
	if gait_sequence_is_walk:
		if yaw_value <= 26.0:
			yaw_value = 0.0
		else:
			yaw_value -= 26.0

	var indices: Array[int]
	if yaw_value <= 127.0:
		yaw_value *= 2.0
		if pitch_value <= 127.0:
			pitch_value *= 2.0
			indices = [0, 1, 3, 4]
		else:
			pitch_value = 2.0 * (pitch_value - 127.0)
			indices = [3, 4, 6, 7]
	else:
		yaw_value = 2.0 * (yaw_value - 127.0)
		if pitch_value <= 127.0:
			pitch_value *= 2.0
			indices = [1, 2, 4, 5]
		else:
			pitch_value = 2.0 * (pitch_value - 127.0)
			indices = [4, 5, 7, 8]

	return {
		"indices": indices,
		"yaw_weight": clampf(yaw_value / 255.0, 0.0, 1.0),
		"pitch_weight": clampf(pitch_value / 255.0, 0.0, 1.0),
	}


func _get_clip_data(source_name: String) -> Dictionary:
	var clip_name := _safe_import_name(source_name)
	if _clip_cache.has(clip_name):
		return _clip_cache[clip_name]
	if not _animation_player.has_animation(clip_name):
		return {}
	var animation := _animation_player.get_animation(clip_name)
	if animation == null:
		return {}
	var position_tracks: Array[int] = []
	var rotation_tracks: Array[int] = []
	for bone_name in _bone_names:
		var path := NodePath("Skeleton3D:" + bone_name)
		var position_track := animation.find_track(path, Animation.TYPE_POSITION_3D)
		var rotation_track := animation.find_track(path, Animation.TYPE_ROTATION_3D)
		if position_track < 0 or rotation_track < 0:
			return {}
		position_tracks.append(position_track)
		rotation_tracks.append(rotation_track)
	var clip := {
		"name": clip_name,
		"animation": animation,
		"position_tracks": position_tracks,
		"rotation_tracks": rotation_tracks,
		"length": animation.length,
		"loop_mode": animation.loop_mode,
	}
	_clip_cache[clip_name] = clip
	return clip


func _normalize_clip_time(clip: Dictionary, time_seconds: float) -> float:
	var length := float(clip["length"])
	if length <= 0.0:
		return 0.0
	if int(clip["loop_mode"]) == Animation.LOOP_LINEAR:
		return fposmod(time_seconds, length)
	return clampf(time_seconds, 0.0, length)


func _sample_vector3(clip: Dictionary, bone_index: int, time_seconds: float) -> Vector3:
	var animation: Animation = clip["animation"]
	var track_index := int(clip["position_tracks"][bone_index])
	var key_count := animation.track_get_key_count(track_index)
	if key_count <= 0:
		return Vector3.ZERO
	var first_time := animation.track_get_key_time(track_index, 0)
	if time_seconds <= first_time:
		return animation.track_get_key_value(track_index, 0)
	var last_index := key_count - 1
	var last_time := animation.track_get_key_time(track_index, last_index)
	if time_seconds >= last_time:
		var last_value: Vector3 = animation.track_get_key_value(track_index, last_index)
		if int(clip["loop_mode"]) == Animation.LOOP_LINEAR and float(clip["length"]) > last_time:
			var loop_span := float(clip["length"]) - last_time
			if loop_span > 0.0000001:
				var first_value: Vector3 = animation.track_get_key_value(track_index, 0)
				var weight := clampf((time_seconds - last_time) / loop_span, 0.0, 1.0)
				return last_value.lerp(first_value, weight)
		return last_value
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


func _sample_quaternion(clip: Dictionary, bone_index: int, time_seconds: float) -> Quaternion:
	var animation: Animation = clip["animation"]
	var track_index := int(clip["rotation_tracks"][bone_index])
	var key_count := animation.track_get_key_count(track_index)
	if key_count <= 0:
		return Quaternion.IDENTITY
	var first_time := animation.track_get_key_time(track_index, 0)
	if time_seconds <= first_time:
		return animation.track_get_key_value(track_index, 0)
	var last_index := key_count - 1
	var last_time := animation.track_get_key_time(track_index, last_index)
	if time_seconds >= last_time:
		var last_value: Quaternion = animation.track_get_key_value(track_index, last_index)
		if int(clip["loop_mode"]) == Animation.LOOP_LINEAR and float(clip["length"]) > last_time:
			var loop_span := float(clip["length"]) - last_time
			if loop_span > 0.0000001:
				var first_value: Quaternion = animation.track_get_key_value(track_index, 0)
				var weight := clampf((time_seconds - last_time) / loop_span, 0.0, 1.0)
				return last_value.slerp(first_value, weight).normalized()
		return last_value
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


func _safe_import_name(value: String) -> String:
	return value.replace(" ", "_").replace("/", "_").to_lower()
