extends Node3D
class_name CS16PlayerVisual
## Presents one of the original CS 1.6 player models and drives its GoldSrc animation blends.
## The model is rendered on a separate visual layer so the first-person camera does not see
## the local player's own body. Third-person/debug cameras can include layer 4.

const AnimationBlend = preload("res://scripts/cs16_animation_blend.gd")
const MODEL_NAMES := ["arctic", "gign", "gsg9", "guerilla", "leet", "sas", "terror", "urban"]
const MODEL_VISUAL_LAYER := 8
const HITBOX_COLLISION_LAYER := 4
const GOLDSRC_UNIT_SCALE := 0.025
const MODEL_TEXTURE_BINDER = preload("res://scripts/cs16_model_texture_binder.gd")

const THIRD_PERSON_WEAPON_SCENES := {
	"glock18": "res://models/weapons/glock18/playermodel.scn",
	"usp": "res://models/weapons/usp/playermodel.scn",
	"p228": "res://models/weapons/p228/playermodel.scn",
	"deagle": "res://models/weapons/deagle/playermodel.scn",
	"fiveseven": "res://models/weapons/fiveseven/playermodel.scn",
	"elite": "res://models/weapons/elite/playermodel.scn",
	"m3": "res://models/weapons/m3/playermodel.scn",
	"xm1014": "res://models/weapons/xm1014/playermodel.scn",
	"mac10": "res://models/weapons/mac10/playermodel.scn",
	"tmp": "res://models/weapons/tmp/playermodel.scn",
	"mp5": "res://models/weapons/mp5/playermodel.scn",
	"ump45": "res://models/weapons/ump45/playermodel.scn",
	"p90": "res://models/weapons/p90/playermodel.scn",
	"m249": "res://models/weapons/m249/playermodel.scn",
	"ak47": "res://models/weapons/ak47/playermodel.scn",
	"m4a1": "res://models/weapons/m4a1/playermodel.scn",
	"galil": "res://models/weapons/galil/playermodel.scn",
	"famas": "res://models/weapons/famas/playermodel.scn",
	"aug": "res://models/weapons/aug/playermodel.scn",
	"sg552": "res://models/weapons/sg552/playermodel.scn",
	"awp": "res://models/weapons/awp/playermodel.scn",
	"scout": "res://models/weapons/scout/playermodel.scn",
	"g3sg1": "res://models/weapons/g3sg1/playermodel.scn",
	"sg550": "res://models/weapons/sg550/playermodel.scn",
	"knife": "res://models/weapons/knife/playermodel.scn",
}
const REQUIRED_WEAPON_BONES := ["Bip01 R Clavicle", "Bip01 R UpperArm", "Bip01 R Forearm", "Bip01 R Hand"]

@export_enum("arctic", "gign", "gsg9", "guerilla", "leet", "sas", "terror", "urban")
var model_name: String = "urban"

var animation_ready := false
var current_sequence_index := -1
var current_gait_sequence_index := -1
var model_instance: Node3D
var skeleton: Skeleton3D
var animation_player: AnimationPlayer
var animation_controller
var animation_manifest: Dictionary = {}
var hitboxes_enabled := true
var hitbox_areas: Array[Area3D] = []
var third_person_weapon_instance: Node3D
var third_person_weapon_skeleton: Skeleton3D
var _third_person_weapon_name := "usp"
var _third_person_bone_pairs: Array[Vector2i] = []

var _player: PmoveCharacter3D
var _sequence_time := 0.0
var _gait_frame := 0.0
var _last_gait_sequence := -1
var _error_reported := false
var _death_active := false
var _death_sequence_index := -1
var _death_elapsed := 0.0
var _death_duration := 0.0


func _ready() -> void:
	_player = get_parent() as PmoveCharacter3D
	if _player == null:
		push_error("CS16PlayerVisual must be a child of PmoveCharacter3D.")
		return
	if not set_model(model_name):
		push_error("Could not initialize classic CS 1.6 player model: " + model_name)
		return
	var weapon_controller := _player.get_node_or_null("WeaponController") as CS16WeaponController
	if weapon_controller != null:
		_third_person_weapon_name = weapon_controller.current_weapon
		weapon_controller.weapon_changed.connect(_on_weapon_changed)
		set_third_person_weapon(_third_person_weapon_name)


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
	third_person_weapon_instance = null
	third_person_weapon_skeleton = null
	_third_person_bone_pairs.clear()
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
	_death_active = false
	_death_sequence_index = -1
	_death_elapsed = 0.0
	_death_duration = 0.0
	current_sequence_index = -1
	current_gait_sequence_index = -1
	_error_reported = false
	if not set_third_person_weapon(_third_person_weapon_name):
		push_error("Could not attach the selected third-person CS 1.6 weapon: " + _third_person_weapon_name)
	return true


func set_third_person_weapon(value: String) -> bool:
	if not THIRD_PERSON_WEAPON_SCENES.has(value) or skeleton == null or model_instance == null:
		return false
	_third_person_weapon_name = value
	if is_instance_valid(third_person_weapon_instance):
		model_instance.remove_child(third_person_weapon_instance)
		third_person_weapon_instance.queue_free()
	third_person_weapon_instance = null
	third_person_weapon_skeleton = null
	_third_person_bone_pairs.clear()

	var scene_path: String = THIRD_PERSON_WEAPON_SCENES[value]
	var packed := load(scene_path) as PackedScene
	if packed == null:
		push_error("Original third-person weapon scene is missing: " + scene_path)
		return false
	var next_instance := packed.instantiate() as Node3D
	if next_instance == null:
		push_error("Original third-person weapon root is not Node3D: " + scene_path)
		return false
	var textured_surface_count := MODEL_TEXTURE_BINDER.apply(next_instance, value, "playermodel")
	if textured_surface_count <= 0:
		next_instance.free()
		push_error("Original third-person weapon has no bound GoldSrc textures: " + value)
		return false
	var next_skeleton := _find_skeleton(next_instance)
	if next_skeleton == null:
		next_instance.free()
		push_error("Original third-person weapon has no Skeleton3D: " + scene_path)
		return false

	for bone_name in REQUIRED_WEAPON_BONES:
		if skeleton.find_bone(bone_name) < 0 or next_skeleton.find_bone(bone_name) < 0:
			next_instance.free()
			push_error("Third-person weapon skeleton is missing required arm bone '%s': %s" % [bone_name, scene_path])
			return false
	for weapon_bone in range(next_skeleton.get_bone_count()):
		var bone_name := next_skeleton.get_bone_name(weapon_bone)
		var player_bone := skeleton.find_bone(bone_name)
		if player_bone >= 0:
			_third_person_bone_pairs.append(Vector2i(player_bone, weapon_bone))

	third_person_weapon_instance = next_instance
	third_person_weapon_skeleton = next_skeleton
	third_person_weapon_instance.name = value.capitalize() + "ThirdPersonWeapon"
	_add_visual_layer(third_person_weapon_instance)
	model_instance.add_child(third_person_weapon_instance)
	_sync_third_person_weapon_pose()
	return true


func get_third_person_weapon_bone_count() -> int:
	return _third_person_bone_pairs.size()


func _on_weapon_changed(value: String) -> void:
	set_third_person_weapon(value)


func _sync_third_person_weapon_pose() -> void:
	if skeleton == null or third_person_weapon_skeleton == null:
		return
	for pair in _third_person_bone_pairs:
		third_person_weapon_skeleton.set_bone_pose(pair.y, skeleton.get_bone_pose(pair.x))
	third_person_weapon_skeleton.force_update_all_bone_transforms()


func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null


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
	if _death_active:
		_death_elapsed = minf(_death_elapsed + maxf(delta, 0.0), _death_duration)
		_apply_death_pose(delta)
		return
	update_animation(delta)


func play_death_animation(was_crouched: bool = false) -> bool:
	if not animation_ready or animation_controller == null or animation_player == null:
		return false
	var sequence_index: int = 110 if was_crouched else [101, 102, 103][randi_range(0, 2)]
	var metadata := _sequence_metadata(sequence_index)
	if metadata.is_empty():
		return false
	var imported_names: Array = metadata.get("imported_names", [])
	var duration := 0.0
	if not imported_names.is_empty():
		var clip := animation_player.get_animation(str(imported_names[0]))
		if clip != null:
			duration = clip.length
	if duration <= 0.0:
		var fps := maxf(float(metadata.get("fps", 0.0)), 0.001)
		duration = maxf(float(metadata.get("frame_count", 1) - 1) / fps, 0.0)
	if duration <= 0.0:
		return false
	_death_active = true
	_death_sequence_index = sequence_index
	_death_elapsed = 0.0
	_death_duration = duration
	_sequence_time = 0.0
	_gait_frame = 0.0
	_last_gait_sequence = -1
	current_sequence_index = sequence_index
	current_gait_sequence_index = -1
	return _apply_death_pose(0.0)


func get_death_animation_duration() -> float:
	return _death_duration if _death_active else 0.0


func reset_death_animation() -> void:
	_death_active = false
	_death_sequence_index = -1
	_death_elapsed = 0.0
	_death_duration = 0.0
	current_sequence_index = -1
	current_gait_sequence_index = -1
	_sequence_time = 0.0
	_gait_frame = 0.0
	_last_gait_sequence = -1


func _apply_death_pose(delta: float) -> bool:
	if animation_controller == null or _death_sequence_index < 0:
		return false
	var applied: bool = animation_controller.apply_sequence(
		_death_sequence_index,
		_death_elapsed,
		127.0,
		127.0,
		false,
		delta,
		-1,
		0.0,
		false
	)
	_sync_third_person_weapon_pose()
	return applied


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
	_sync_third_person_weapon_pose()
	return applied


func _sequence_metadata(sequence_index: int) -> Dictionary:
	for sequence in animation_manifest.get("sequences", []):
		if int(sequence.get("index", -1)) == sequence_index:
			return sequence
	return {}
