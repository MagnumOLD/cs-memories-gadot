extends RefCounted
class_name CS16AnimationBlend
## Reproduces the CS 1.6 3x3 player animation blend using the original
## horizontal-then-vertical position lerp and quaternion slerp algorithm.

var _animation_player: AnimationPlayer
var _skeleton: Skeleton3D
var _sequences: Dictionary = {}
var _clip_cache: Dictionary = {}
var _bone_names: Array[String] = []
var _current_sequence := -1
var _transition_active := false
var _transition_elapsed := 0.0
var _transition_from_positions: Array[Vector3] = []
var _transition_from_rotations: Array[Quaternion] = []
const SEQUENCE_TRANSITION_SECONDS := 0.2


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
	_current_sequence = -1
	_transition_active = false
	_transition_elapsed = 0.0
	_transition_from_positions.clear()
	_transition_from_rotations.clear()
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
		gait_sequence_is_walk: bool = false,
		delta_seconds: float = 0.0,
		gait_sequence_index: int = -1,
		gait_time_seconds: float = 0.0,
		gait_overlay_enabled: bool = true
	) -> bool:
	if _animation_player == null or _skeleton == null:
		return false
	var sequence: Dictionary = _sequences.get(sequence_index, {})
	if sequence.is_empty():
		return false

	if sequence_index != _current_sequence:
		_transition_from_positions.clear()
		_transition_from_rotations.clear()
		if _current_sequence >= 0:
			for bone_index in range(_bone_names.size()):
				_transition_from_positions.append(_skeleton.get_bone_pose_position(bone_index))
				_transition_from_rotations.append(_skeleton.get_bone_pose_rotation(bone_index))
			_transition_active = true
			_transition_elapsed = 0.0
		else:
			_transition_active = false
		_current_sequence = sequence_index

	var pose := _sample_sequence_pose(sequence, time_seconds, yaw_blend, pitch_blend, gait_sequence_is_walk)
	if pose.is_empty():
		return false
	var positions: Array[Vector3] = pose["positions"]
	var rotations: Array[Quaternion] = pose["rotations"]

	if _transition_active:
		_transition_elapsed = minf(SEQUENCE_TRANSITION_SECONDS, _transition_elapsed + maxf(delta_seconds, 0.0))
		var previous_weight := 1.0 - (_transition_elapsed / SEQUENCE_TRANSITION_SECONDS)
		for bone_index in range(_bone_names.size()):
			positions[bone_index] = positions[bone_index].lerp(_transition_from_positions[bone_index], previous_weight)
			rotations[bone_index] = rotations[bone_index].slerp(_transition_from_rotations[bone_index], previous_weight).normalized()
		if _transition_elapsed >= SEQUENCE_TRANSITION_SECONDS:
			_transition_active = false

	if gait_overlay_enabled and gait_sequence_index >= 0 and is_gait_overlay_allowed(sequence_index):
		var gait_sequence: Dictionary = _sequences.get(gait_sequence_index, {})
		if not gait_sequence.is_empty():
			var gait_pose := _sample_sequence_pose(gait_sequence, gait_time_seconds, yaw_blend, pitch_blend, false)
			if not gait_pose.is_empty():
				var gait_positions: Array[Vector3] = gait_pose["positions"]
				var gait_rotations: Array[Quaternion] = gait_pose["rotations"]
				var copy_gait_bones := true
				for bone_index in range(_bone_names.size()):
					var bone_name := _bone_names[bone_index]
					if bone_name == "Bip01 Spine":
						copy_gait_bones = false
					elif _skeleton.get_bone_parent(bone_index) >= 0:
						var parent_name := _bone_names[_skeleton.get_bone_parent(bone_index)]
						if parent_name == "Bip01 Pelvis":
							copy_gait_bones = true
					if copy_gait_bones:
						positions[bone_index] = gait_positions[bone_index]
						rotations[bone_index] = gait_rotations[bone_index]

	for bone_index in range(_bone_names.size()):
		_skeleton.set_bone_pose_position(bone_index, positions[bone_index])
		_skeleton.set_bone_pose_rotation(bone_index, rotations[bone_index])
	_skeleton.force_update_all_bone_transforms()
	return true


func _sample_sequence_pose(
		sequence: Dictionary,
		time_seconds: float,
		yaw_blend: float,
		pitch_blend: float,
		gait_sequence_is_walk: bool
	) -> Dictionary:
	var blend_count := int(sequence.get("blend_count", 0))
	var clip_names: Array = sequence.get("imported_names", [])
	if clip_names.size() != blend_count or blend_count not in [1, 9]:
		return {}
	var clips: Array[Dictionary] = []
	var blend := {"indices": [0, 0, 0, 0], "yaw_weight": 0.0, "pitch_weight": 0.0}
	if blend_count == 1:
		var clip := _get_clip_data(str(clip_names[0]))
		if clip.is_empty():
			return {}
		clip["sample_time"] = _normalize_clip_time(clip, time_seconds)
		clips.append(clip)
	else:
		blend = _select_9way_blends(yaw_blend, pitch_blend, gait_sequence_is_walk)
		for blend_index in blend["indices"]:
			var clip := _get_clip_data(str(clip_names[int(blend_index)]))
			if clip.is_empty():
				return {}
			clip["sample_time"] = _normalize_clip_time(clip, time_seconds)
			clips.append(clip)

	var positions: Array[Vector3] = []
	var rotations: Array[Quaternion] = []
	for bone_index in range(_bone_names.size()):
		if blend_count == 1:
			positions.append(_sample_vector3(clips[0], bone_index, clips[0]["sample_time"]))
			rotations.append(_sample_quaternion(clips[0], bone_index, clips[0]["sample_time"]))
		else:
			var p0 := _sample_vector3(clips[0], bone_index, clips[0]["sample_time"])
			var p1 := _sample_vector3(clips[1], bone_index, clips[1]["sample_time"])
			var p2 := _sample_vector3(clips[2], bone_index, clips[2]["sample_time"])
			var p3 := _sample_vector3(clips[3], bone_index, clips[3]["sample_time"])
			var q0 := _sample_quaternion(clips[0], bone_index, clips[0]["sample_time"])
			var q1 := _sample_quaternion(clips[1], bone_index, clips[1]["sample_time"])
			var q2 := _sample_quaternion(clips[2], bone_index, clips[2]["sample_time"])
			var q3 := _sample_quaternion(clips[3], bone_index, clips[3]["sample_time"])
			var upper_position := p0.lerp(p1, float(blend["yaw_weight"]))
			var lower_position := p2.lerp(p3, float(blend["yaw_weight"]))
			var upper_rotation := q0.slerp(q1, float(blend["yaw_weight"])).normalized()
			var lower_rotation := q2.slerp(q3, float(blend["yaw_weight"])).normalized()
			positions.append(upper_position.lerp(lower_position, float(blend["pitch_weight"])))
			rotations.append(upper_rotation.slerp(lower_rotation, float(blend["pitch_weight"])).normalized())
	return {"positions": positions, "rotations": rotations}


static func advance_gait_frame(
		current_frame: float,
		delta_seconds: float,
		movement_distance_goldsrc: float,
		sequence: Dictionary,
		playback_rate: float = 1.0
	) -> float:
	var frame_count := float(sequence.get("frame_count", 0))
	if frame_count <= 0.0:
		return 0.0
	var linear_movement: Array = sequence.get("linear_movement", [0.0, 0.0, 0.0])
	var advance := 0.0
	if linear_movement.size() >= 1 and float(linear_movement[0]) > 0.0:
		advance = (movement_distance_goldsrc / float(linear_movement[0])) * frame_count
	else:
		advance = float(sequence.get("fps", 0.0)) * clampf(delta_seconds, 0.0, 1.0) * playback_rate
	return fposmod(current_frame + advance, frame_count)


static func is_gait_overlay_allowed(sequence_index: int) -> bool:
	var is_death_sequence := sequence_index >= 101 and sequence_index <= 159
	var is_emotion_sequence := sequence_index >= 198 and sequence_index <= 207
	var is_swim_sequence := sequence_index == 8 or sequence_index == 9
	return not is_death_sequence and not is_emotion_sequence and not is_swim_sequence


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
