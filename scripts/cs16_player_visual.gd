extends Node3D
class_name CS16PlayerVisual
## Presents one of the original CS 1.6 player models and drives its GoldSrc animation blends.
## The model is rendered on a separate visual layer so the first-person camera does not see
## the local player's own body. Third-person/debug cameras can include layer 2.

const AnimationBlend = preload("res://scripts/cs16_animation_blend.gd")
const MODEL_NAMES := ["arctic", "gign", "gsg9", "guerilla", "leet", "sas", "terror", "urban", "vip"]
const MODEL_VISUAL_LAYER := 2
const HITBOX_COLLISION_LAYER := 4
const GOLDSRC_UNIT_SCALE := 0.025

@export_enum("arctic", "gign", "gsg9", "guerilla", "leet", "sas", "terror", "urban", "vip")
var model_name: String = "urban"

var animation_ready := false
var current_sequence_index := -1
var current_gait_sequence_index := -1
var model_instance: Node3D
var skeleton: Skeleton3D
var animation_player: AnimationPlayer
var animation_controller
var animation_manifest: Dictionary = {}
var hitboxes_enabled := false
var hitbox_areas: Array[Area3D] = []

var _player: PmoveCharacter3D
var _sequence_time := 0.0
var _gait_frame := 0.0
var _last_gait_sequence := -1
var _error_reported := false


func _ready() -> void:
	_player = get_parent() as PmoveCharacter3D
	if _player == null:
		push_error("CS16PlayerVisual must be a child of PmoveCharacter3D.")
		return
	if not set_model(model_name):
		push_error("Could not initialize classic CS 1.6 player model: " + model_name)


func set_model(value: String) -> bool:
	if value not in MODEL_NAMES:
		push_warning("Unsupported classic CS 1.6 player model: " + value)
		return false
	var scene_path := "res://models/player/%s/%s.scn" % [value, value]
	var manifest_path := "res://models/player/%s/animation_blends.json" % value
	var packed := load(scene_path) as PackedScene
	if packed == null:
		push_error("Classic player model scene is missing or invalid: " + scene_path)
		return false
	var manifest_file := FileAccess.open(manifest_path, FileAccess.READ)
	if manifest_file == null:
		push_error("Classic player animation manifest is missing: " + manifest_path)
		return false
	var parsed: Variant = JSON.parse_string(manifest_file.get_as_text())
	manifest_file.close()
	if not (parsed is Dictionary) or int(parsed.get("format_version", 0)) != 1:
		push_error("Classic player animation manifest is invalid: " + manifest_path)
		return false

	var next_instance := packed.instantiate() as Node3D
	if next_instance == null:
		push_error("Classic player model root is not Node3D: " + scene_path)
		return false
	var next_skeleton := next_instance.find_child("Skeleton3D", true, false) as Skeleton3D
	var next_animation_player := next_instance.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if next_skeleton == null or next_animation_player == null:
		next_instance.free()
		push_error("Classic player model has no Skeleton3D or AnimationPlayer: " + scene_path)
		return false

	var next_controller = AnimationBlend.new()
	if not next_controller.configure(next_animation_player, next_skeleton, parsed):
		next_instance.free()
		push_error("Could not configure GoldSrc animation blending for: " + value)
		return false

	if model_instance != null:
		remove_child(model_instance)
		model_instance.queue_free()
	model_name = value
	model_instance = next_instance
	model_instance.name = value.capitalize() + "Model"
	_add_visual_layer(model_instance)
	add_child(model_instance)
	skeleton = next_skeleton
	animation_player = next_animation_player
	animation_controller = next_controller
	animation_manifest = parsed
	animation_ready = true
	_refresh_hitbox_areas()
	_sequence_time = 0.0
	_gait_frame = 0.0
	_last_gait_sequence = -1
	current_sequence_index = -1
	current_gait_sequence_index = -1
	_error_reported = false
	return true


func set_hitboxes_enabled(enabled: bool) -> int:
	hitboxes_enabled = enabled
	var configured := 0
	for area in hitbox_areas:
		if not is_instance_valid(area):
			continue
		area.collision_layer = HITBOX_COLLISION_LAYER if enabled else 0
		area.collision_mask = 0
		area.monitoring = false
		area.monitorable = true
		configured += 1
	return configured


func get_hitbox_count() -> int:
	return hitbox_areas.size()


func _refresh_hitbox_areas() -> void:
	hitbox_areas.clear()
	if skeleton == null:
		return
	for attachment_node in skeleton.get_children():
		if not (attachment_node is BoneAttachment3D):
			continue
		var attachment := attachment_node as BoneAttachment3D
		var hitbox_index := -1
		var name_parts := String(attachment.name).split("_")
		if name_parts.size() >= 2 and name_parts[-1].is_valid_int():
			hitbox_index = int(name_parts[-1])
		for area_node in attachment.get_children():
			if not (area_node is Area3D):
				continue
			var area := area_node as Area3D
			if not area.has_meta("hitbox_group"):
				push_error("Imported player hitbox has no original hitgroup metadata: " + str(area.get_path()))
				continue
			area.set_meta("hitbox_index", hitbox_index)
			for shape_node in area.get_children():
				if shape_node is CollisionShape3D:
					(shape_node as CollisionShape3D).disabled = false
			hitbox_areas.append(area)
	set_hitboxes_enabled(hitboxes_enabled)


func _add_visual_layer(node: Node) -> void:
	if node is VisualInstance3D:
		(node as VisualInstance3D).layers = MODEL_VISUAL_LAYER
	for child in node.get_children():
		_add_visual_layer(child)


func _physics_process(delta: float) -> void:
	update_animation(delta)


func update_animation(delta: float) -> bool:
	if not animation_ready or _player == null or animation_controller == null:
		return false
	var horizontal_speed := Vector2(_player.velocity.x, _player.velocity.z).length()
	var moving := horizontal_speed > 0.05
	var base_sequence := 1
	var gait_sequence := -1
	var airborne := not _player.on_floor and absf(_player.velocity.y) > 0.05

	if _player.in_water:
		base_sequence = 8 if moving else 9
	elif airborne:
		base_sequence = 6
	elif _player.is_crouched:
		base_sequence = 2
		if moving:
			gait_sequence = 5
	elif moving:
		base_sequence = 1
		gait_sequence = 3 if _player.walk else 4

	if base_sequence != current_sequence_index:
		current_sequence_index = base_sequence
		_sequence_time = 0.0
	else:
		_sequence_time += maxf(delta, 0.0)

	var yaw_blend := 127.0
	var movement_sign := 1.0
	if moving:
		var gait_yaw := rad_to_deg(atan2(-_player.velocity.x, -_player.velocity.z))
		var yaw_data: Dictionary = AnimationBlend.calculate_yaw_blend(
			rad_to_deg(_player.rotation.y), gait_yaw
		)
		yaw_blend = float(yaw_data["blend"])
		movement_sign = float(yaw_data["movement_sign"])
	var pitch_blend := float(AnimationBlend.calculate_pitch_blend(rad_to_deg(_player.pitch)))

	var gait_time := 0.0
	if gait_sequence >= 0:
		var gait_metadata := _sequence_metadata(gait_sequence)
		if gait_metadata.is_empty():
			return false
		if gait_sequence != _last_gait_sequence:
			_gait_frame = 0.0
			_last_gait_sequence = gait_sequence
		var movement_distance_goldsrc := horizontal_speed * maxf(delta, 0.0) / GOLDSRC_UNIT_SCALE
		_gait_frame = AnimationBlend.advance_gait_frame(
			_gait_frame,
			delta,
			movement_distance_goldsrc * movement_sign,
			gait_metadata
		)
		var gait_fps := maxf(float(gait_metadata.get("fps", 0.0)), 0.001)
		gait_time = _gait_frame / gait_fps
	else:
		_last_gait_sequence = -1
		_gait_frame = 0.0

	current_gait_sequence_index = gait_sequence
	var applied: bool = animation_controller.apply_sequence(
		base_sequence,
		_sequence_time,
		yaw_blend,
		pitch_blend,
		gait_sequence == 3,
		delta,
		gait_sequence,
		gait_time,
		gait_sequence >= 0
	)
	if not applied and not _error_reported:
		_error_reported = true
		push_error("GoldSrc player animation controller could not apply sequence %d for %s." % [base_sequence, model_name])
	return applied


func _sequence_metadata(sequence_index: int) -> Dictionary:
	for sequence in animation_manifest.get("sequences", []):
		if int(sequence.get("index", -1)) == sequence_index:
			return sequence
	return {}
