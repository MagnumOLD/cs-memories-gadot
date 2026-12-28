extends Node3D
class_name CS16ViewModel
## First-person viewmodel presenter for the original GoldSrc CS 1.6 weapon models.
## The source MDLs already include both hands. Their imported root orientation is preserved.

const MAP_VISUAL_LAYER := 2
const VIEWMODEL_LAYER := 4
const MODEL_TEXTURE_BINDER = preload("res://scripts/cs16_model_texture_binder.gd")
const GOLDSRC_UNIT_SCALE := 0.025
const SOURCE_AUDIT_PATH := "res://data/cs16_rifle_source_audit.json"
const EQUIPMENT_VIEWMODEL_SCENES := {
	"hegrenade": "res://models/items/hegrenade/viewmodel.scn",
	"flashbang": "res://models/items/flashbang/viewmodel.scn",
	"smokegrenade": "res://models/items/smokegrenade/viewmodel.scn",
	"c4": "res://models/items/c4/viewmodel.scn",
}
const VIEWMODEL_FORWARD_BOB_SCALE := 0.4
const WEAPON_SCENES := {
	"glock18": "res://models/weapons/glock18/viewmodel.scn",
	"usp": "res://models/weapons/usp/viewmodel.scn",
	"p228": "res://models/weapons/p228/viewmodel.scn",
	"deagle": "res://models/weapons/deagle/viewmodel.scn",
	"fiveseven": "res://models/weapons/fiveseven/viewmodel.scn",
	"elite": "res://models/weapons/elite/viewmodel.scn",
	"m3": "res://models/weapons/m3/viewmodel.scn",
	"xm1014": "res://models/weapons/xm1014/viewmodel.scn",
	"mac10": "res://models/weapons/mac10/viewmodel.scn",
	"tmp": "res://models/weapons/tmp/viewmodel.scn",
	"mp5": "res://models/weapons/mp5/viewmodel.scn",
	"ump45": "res://models/weapons/ump45/viewmodel.scn",
	"p90": "res://models/weapons/p90/viewmodel.scn",
	"m249": "res://models/weapons/m249/viewmodel.scn",
	"ak47": "res://models/weapons/ak47/viewmodel.scn",
	"m4a1": "res://models/weapons/m4a1/viewmodel.scn",
	"galil": "res://models/weapons/galil/viewmodel.scn",
	"famas": "res://models/weapons/famas/viewmodel.scn",
	"aug": "res://models/weapons/aug/viewmodel.scn",
	"sg552": "res://models/weapons/sg552/viewmodel.scn",
	"awp": "res://models/weapons/awp/viewmodel.scn",
	"scout": "res://models/weapons/scout/viewmodel.scn",
	"g3sg1": "res://models/weapons/g3sg1/viewmodel.scn",
	"sg550": "res://models/weapons/sg550/viewmodel.scn",
	"knife": "res://models/weapons/knife/viewmodel.scn",
}

@export_enum("glock18", "usp", "p228", "deagle", "fiveseven", "elite", "m3", "xm1014", "mac10", "tmp", "mp5", "ump45", "p90", "m249", "ak47", "m4a1", "galil", "famas", "aug", "sg552", "awp", "scout", "g3sg1", "sg550", "knife")
var weapon_name: String = "usp"

signal equipment_throw_released

var animation_ready := false
var equipment_name := ""
var _source_attachments: Array = []
var silenced := false

var model_instance: Node3D
var _pose_root: Node3D
var _mirror_root: Node3D
var skeleton: Skeleton3D
var animation_player: AnimationPlayer

var _camera: CS16PlayerCamera
var _current_action := "idle"
var _current_action_animation := ""
var _pending_silenced: Variant = null
var _shot_variant_index := 0
var _silencer_states := {"usp": false, "m4a1": false}
var _model_cache: Dictionary = {}


func _ready() -> void:
	_camera = get_parent() as CS16PlayerCamera
	if _camera == null:
		push_error("CS16ViewModel must be a child of CS16PlayerCamera.")
		return

	# The importer converts MDL vertices and bones to Godot axes and applies the
	# +90-degree GoldSrc model-facing rotation. Keep that rotation for v_* models.
	# GoldSrc cl_righthand 1 mirrors the complete viewmodel in camera space.
	# MirrorRoot applies the right-hand reflection after PoseRoot; no guessed yaw/roll is added.
	# GoldSrc viewsize 100 offsets the model origin +1 unit from the eye origin.
	_camera.cull_mask = 1 | MAP_VISUAL_LAYER | VIEWMODEL_LAYER
	position = Vector3(0.0, GOLDSRC_UNIT_SCALE, 0.0)
	scale = Vector3.ONE
	rotation = Vector3.ZERO
	_pose_root = Node3D.new()
	_pose_root.name = "PoseRoot"
	add_child(_pose_root)
	_mirror_root = Node3D.new()
	_mirror_root.name = "MirrorRoot"
	_mirror_root.scale = Vector3(-1.0, 1.0, 1.0)
	_pose_root.add_child(_mirror_root)
	if not set_weapon(weapon_name):
		push_error("Could not initialize CS 1.6 viewmodel: " + weapon_name)


func _process(_delta: float) -> void:
	if _camera == null:
		return
	# GoldSrc V_CalcNormalRefdef offsets the gun 0.4 * bob along view-forward.
	# The camera itself already carries the vertical bob.
	var bob_units := _camera.get_bob_units()
	position = Vector3(0.0, GOLDSRC_UNIT_SCALE, -bob_units * VIEWMODEL_FORWARD_BOB_SCALE * GOLDSRC_UNIT_SCALE)

	# The model is parented to Camera3D, so base yaw/pitch/roll already follow
	# the view. Apply only GoldSrc's camera-relative gun-bob angles here; do not
	# invert camera pitch a second time (that sends the weapon out of frame).
	# PoseRoot is above MirrorRoot so these offsets are applied before cl_righthand.
	if _pose_root != null:
		_pose_root.rotation = Vector3(
			deg_to_rad(bob_units * 0.3),
			deg_to_rad(-bob_units * 0.5),
			deg_to_rad(bob_units)
		)


func get_muzzle_global_position() -> Vector3:
	if _camera == null:
		return global_position
	var muzzle_attachment := _get_attachment_global_position(0)
	if bool(muzzle_attachment.get("valid", false)):
		return muzzle_attachment.position
	if model_instance == null:
		return _camera.global_position + _camera.global_basis.x * 0.24 - _camera.global_basis.y * 0.17 - _camera.global_basis.z * 0.72
	# Models without an original GoldSrc attachment retain the geometric fallback.
	var forward := -_camera.global_basis.z
	var best_position := model_instance.global_position + forward * 0.35
	var best_depth := -INF
	var pending: Array[Node] = [model_instance]
	while not pending.is_empty():
		var node: Node = pending.pop_back()
		if node is MeshInstance3D:
			var mesh_instance := node as MeshInstance3D
			var bounds := mesh_instance.get_aabb()
			if bounds.size.length_squared() > 0.000001:
				for corner_index in range(8):
					var world_corner := mesh_instance.global_transform * bounds.get_endpoint(corner_index)
					var depth := (world_corner - _camera.global_position).dot(forward)
					if depth > best_depth:
						best_depth = depth
						best_position = world_corner
		for child in node.get_children():
			pending.append(child)
	return best_position + forward * 0.015


func get_ejection_global_position() -> Vector3:
	if _camera == null:
		return global_position
	var ejection_attachment := _get_attachment_global_position(1)
	if bool(ejection_attachment.get("valid", false)):
		return ejection_attachment.position
	var receiver_origin := model_instance.global_position if model_instance != null else global_position
	return receiver_origin + _camera.global_basis.x * 0.14 - _camera.global_basis.y * 0.035 - _camera.global_basis.z * 0.16


func _get_attachment_global_position(attachment_index: int) -> Dictionary:
	if skeleton == null or model_instance == null or attachment_index < 0 or attachment_index >= _source_attachments.size():
		return {"valid": false, "position": global_position}
	var attachment: Dictionary = _source_attachments[attachment_index]
	var bone_index := int(attachment.get("bone", -1))
	var origin: Array = attachment.get("origin", [])
	if bone_index < 0 or bone_index >= skeleton.get_bone_count() or origin.size() != 3:
		return {"valid": false, "position": global_position}
	# GoldSrcMDL converts model-local positions as (x, y, z) -> (x, z, -y).
	# The source attachment offset is converted into the same bone-local space.
	var source_position := Vector3(float(origin[0]), float(origin[1]), float(origin[2]))
	var godot_local_position := Vector3(source_position.x, source_position.z, -source_position.y) * GOLDSRC_UNIT_SCALE
	var bone_world := skeleton.global_transform * skeleton.get_bone_global_pose(bone_index)
	return {"valid": true, "position": bone_world * godot_local_position}


func _load_source_attachments(value: String) -> void:
	_source_attachments.clear()
	if not FileAccess.file_exists(SOURCE_AUDIT_PATH):
		return
	var file := FileAccess.open(SOURCE_AUDIT_PATH, FileAccess.READ)
	if file == null:
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if not parsed is Dictionary:
		return
	var weapons: Dictionary = parsed.get("weapons", {})
	var weapon_data: Dictionary = weapons.get(value, {})
	var viewmodel_data: Dictionary = weapon_data.get("viewmodel", {})
	_source_attachments = viewmodel_data.get("attachments", [])


func set_weapon(value: String, reset_state: bool = false) -> bool:
	if not WEAPON_SCENES.has(value):
		push_warning("Unsupported CS 1.6 viewmodel: " + value)
		return false
	if value == weapon_name and equipment_name.is_empty() and animation_ready and model_instance != null and not reset_state:
		return true
	if reset_state:
		if _silencer_states.has(value):
			_silencer_states[value] = false
	else:
		if _silencer_states.has(weapon_name):
			_silencer_states[weapon_name] = silenced
	var key := "weapon:" + value
	_cache_active_model()
	var entry: Dictionary
	if _model_cache.has(key):
		entry = _model_cache[key]
		_model_cache.erase(key)
	else:
		var packed := load(WEAPON_SCENES[value]) as PackedScene
		if packed == null:
			push_error("CS 1.6 viewmodel scene is missing or invalid: " + WEAPON_SCENES[value])
			return false
		var instance := packed.instantiate() as Node3D
		if instance == null:
			push_error("CS 1.6 viewmodel root is not Node3D: " + value)
			return false
		if MODEL_TEXTURE_BINDER.apply(instance, value, "viewmodel") <= 0:
			instance.free()
			push_error("CS 1.6 viewmodel has no bound original GoldSrc textures: " + value)
			return false
		instance.rotation.y = deg_to_rad(90.0)
		var next_skeleton := _find_skeleton(instance)
		var next_animation_player := _find_animation_player(instance)
		if next_skeleton == null or next_animation_player == null:
			instance.free()
			push_error("CS 1.6 viewmodel has no Skeleton3D or AnimationPlayer: " + value)
			return false
		entry = {"instance": instance, "skeleton": next_skeleton, "animation_player": next_animation_player, "attachments": _read_source_attachments(value)}
	_activate_model_entry(entry, value, false)
	silenced = bool(_silencer_states.get(value, false))
	_pending_silenced = null
	_shot_variant_index = 0
	_current_action = "idle"
	_current_action_animation = _idle_animation_name()
	_prepare_idle_loops()
	return _play_idle()


func set_equipment(value: String) -> bool:
	if not EQUIPMENT_VIEWMODEL_SCENES.has(value):
		push_warning("Unsupported original CS 1.6 equipment viewmodel: " + value)
		return false
	if value == equipment_name and animation_ready and model_instance != null:
		return true
	var key := "equipment:" + value
	_cache_active_model()
	var entry: Dictionary
	if _model_cache.has(key):
		entry = _model_cache[key]
		_model_cache.erase(key)
	else:
		var scene_path: String = EQUIPMENT_VIEWMODEL_SCENES[value]
		var packed := load(scene_path) as PackedScene
		if packed == null:
			push_error("Original CS 1.6 equipment viewmodel scene is missing: " + scene_path)
			return false
		var instance := packed.instantiate() as Node3D
		if instance == null:
			push_error("Original CS 1.6 equipment viewmodel root is not Node3D: " + value)
			return false
		if MODEL_TEXTURE_BINDER.apply_equipment(instance, value) <= 0:
			instance.free()
			push_error("Original CS 1.6 equipment viewmodel has no bound embedded GoldSrc textures: " + value)
			return false
		instance.rotation.y = deg_to_rad(90.0)
		var next_skeleton := _find_skeleton(instance)
		var next_animation_player := _find_animation_player(instance)
		if next_skeleton == null or next_animation_player == null:
			instance.free()
			push_error("Original CS 1.6 equipment viewmodel has no Skeleton3D or AnimationPlayer: " + value)
			return false
		entry = {"instance": instance, "skeleton": next_skeleton, "animation_player": next_animation_player, "attachments": []}
	_activate_model_entry(entry, value, true)
	silenced = false
	_pending_silenced = null
	_shot_variant_index = 0
	_current_action = "idle"
	_current_action_animation = _idle_animation_name()
	_prepare_idle_loops()
	var draw_animation := "draw" if value == "c4" else "deploy"
	return _play_action(draw_animation, "draw")


func _cache_active_model() -> void:
	if model_instance == null:
		return
	var key := "equipment:" + equipment_name if not equipment_name.is_empty() else "weapon:" + weapon_name
	if _model_cache.has(key):
		return
	if model_instance.get_parent() != null:
		model_instance.get_parent().remove_child(model_instance)
	_model_cache[key] = {"instance": model_instance, "skeleton": skeleton, "animation_player": animation_player, "attachments": _source_attachments.duplicate(true)}
	model_instance = null
	skeleton = null
	animation_player = null
	animation_ready = false


func _activate_model_entry(entry: Dictionary, value: String, is_equipment: bool) -> void:
	model_instance = entry.instance
	skeleton = entry.skeleton
	animation_player = entry.animation_player
	_source_attachments = entry.get("attachments", []).duplicate(true)
	weapon_name = "" if is_equipment else value
	equipment_name = value if is_equipment else ""
	_mirror_root.scale = Vector3(-1.0, 1.0, 1.0) if is_equipment or value != "knife" else Vector3.ONE
	model_instance.name = value.capitalize() + ("EquipmentViewModel" if is_equipment else "ViewModel")
	_set_visual_layers(model_instance, VIEWMODEL_LAYER)
	_disable_shadows(model_instance)
	_mirror_root.add_child(model_instance)
	_stop_other_animation_players(model_instance, animation_player)
	animation_player.stop()
	if not animation_player.animation_finished.is_connected(_on_animation_finished):
		animation_player.animation_finished.connect(_on_animation_finished)
	animation_ready = true
	_pending_silenced = null
	_current_action = "idle"
	_current_action_animation = _idle_animation_name()
	_shot_variant_index = 0


func _read_source_attachments(value: String) -> Array:
	if not FileAccess.file_exists(SOURCE_AUDIT_PATH):
		return []
	var file := FileAccess.open(SOURCE_AUDIT_PATH, FileAccess.READ)
	if file == null:
		return []
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if not parsed is Dictionary:
		return []
	var weapons: Dictionary = parsed.get("weapons", {})
	var weapon_data: Dictionary = weapons.get(value, {})
	var viewmodel_data: Dictionary = weapon_data.get("viewmodel", {})
	return viewmodel_data.get("attachments", []).duplicate(true)



func play_equipment_throw() -> bool:
	if not animation_ready or equipment_name not in ["hegrenade", "flashbang", "smokegrenade"]:
		return false
	return _play_action("pullpin", "equipment_pullpin")


func play_equipment_plant() -> bool:
	if not animation_ready or equipment_name != "c4":
		return false
	return _play_action("pressbutton", "plant")


func cancel_equipment_plant() -> bool:
	if equipment_name != "c4" or _current_action != "plant":
		return false
	_play_idle()
	return true


func play_fire(empty_magazine: bool = false, burst_mode: bool = false) -> bool:
	if not animation_ready:
		return false
	if empty_magazine and weapon_name not in ["usp", "glock18"]:
		# Only the original USP and Glock viewmodels provide a dedicated empty-fire sequence.
		return false
	var animation_name := ""
	match weapon_name:
		"glock18":
			if empty_magazine:
				animation_name = "shoot_empty"
			elif burst_mode:
				var variants := ["shoot", "shoot2"]
				animation_name = _first_available_animation(variants, _shot_variant_index)
				_shot_variant_index += 1
			else:
				animation_name = _first_available_animation(["shoot3"])
		"usp":
			if empty_magazine:
				animation_name = "shoot_empty"
			else:
				var suffix := "" if silenced else "_unsil"
				var variants := ["shoot1", "shoot2", "shoot3"]
				animation_name = variants[_shot_variant_index % variants.size()] + suffix
				_shot_variant_index += 1
		"m4a1":
			var suffix := "" if silenced else "_unsil"
			var variants := ["shoot1", "shoot2", "shoot3"]
			animation_name = variants[_shot_variant_index % variants.size()] + suffix
			_shot_variant_index += 1
		"scout":
			var variants := ["shoot_s001", "shoot_s002"]
			animation_name = variants[_shot_variant_index % variants.size()]
			_shot_variant_index += 1
		"g3sg1", "sg550":
			var variants := ["shoot", "shoot2"]
			animation_name = _first_available_animation(variants, _shot_variant_index)
			_shot_variant_index += 1
		"elite":
			var variants := ["shoot_right1", "shoot_left1", "shoot_right2", "shoot_left2", "shoot_right3", "shoot_left3", "shoot_right4", "shoot_left4", "shoot_right5", "shoot_left5", "shoot_rightlast", "shoot_leftlast"]
			animation_name = _first_available_animation(variants, _shot_variant_index)
			_shot_variant_index += 1
		"tmp":
			var variants := ["shoot_s003", "shoot_s004", "shoot_s005"]
			animation_name = _first_available_animation(variants, _shot_variant_index)
			_shot_variant_index += 1
		_:
			var variants := ["shoot1", "shoot2", "shoot3"]
			animation_name = _first_available_animation(variants, _shot_variant_index)
			_shot_variant_index += 1
	return _play_action(animation_name, "fire")

func play_knife_attack(stab: bool, hit: bool) -> bool:
	if not animation_ready or weapon_name != "knife":
		return false
	var animation_name := ""
	if stab:
		animation_name = "stab" if hit else "stab_miss"
	else:
		# GoldSrc CKnife::Swing plays the two mid-swing hit sequences, alternating
		# on every primary attack. slash1/slash2 are not the normal swing clips.
		var variants := ["midslash1", "midslash2"]
		animation_name = variants[_shot_variant_index % variants.size()]
		_shot_variant_index += 1
	return _play_action(animation_name, "fire")


func get_reload_animation_name() -> String:
	if weapon_name in ["usp", "m4a1"] and not silenced:
		return "reload_unsil"
	return "reload"


func play_reload(animation_name_override: String = "") -> bool:
	if not animation_ready:
		return false
	var animation_name := animation_name_override
	if animation_name.is_empty():
		animation_name = get_reload_animation_name()
	return _play_action(animation_name, "reload")


func play_draw() -> bool:
	if not animation_ready:
		return false
	var animation_name := "draw"
	if weapon_name in ["usp", "m4a1"] and not silenced:
		animation_name = "draw_unsil"
	return _play_action(animation_name, "draw")


func play_holster() -> bool:
	if not animation_ready or weapon_name != "glock18":
		return false
	return _play_action("holster", "holster")


func set_silenced(enabled: bool) -> bool:
	if not animation_ready or weapon_name not in ["usp", "m4a1"]:
		return false
	if silenced == enabled and _current_action != "silencer":
		return true
	_pending_silenced = enabled
	var animation_name := "add_silencer" if enabled else "detach_silencer"
	return _play_action(animation_name, "silencer")


func can_holster() -> bool:
	# GoldSrc C4 cannot be holstered after the planting action has begun.
	return _current_action != "plant"


func get_current_animation_name() -> String:
	if animation_player == null:
		return ""
	return String(animation_player.current_animation)


func get_available_animation_names() -> PackedStringArray:
	if animation_player == null:
		return PackedStringArray()
	return animation_player.get_animation_list()


func _first_available_animation(candidates: Array, start_index: int = 0) -> String:
	if animation_player == null or candidates.is_empty():
		return ""
	for offset in range(candidates.size()):
		var candidate := String(candidates[(start_index + offset) % candidates.size()])
		if animation_player.has_animation(candidate):
			return candidate
	return ""


func _play_action(animation_name: String, action: String) -> bool:
	if animation_player == null or animation_name.is_empty() or not animation_player.has_animation(animation_name):
		push_warning("Viewmodel animation is unavailable: " + weapon_name + "/" + animation_name)
		return false
	_current_action = action
	_current_action_animation = animation_name
	# GoldSrc viewmodel actions are exclusive. Clear queued clips and stop the
	# previous pose before every action, including knife swings and draw/reload.
	animation_player.clear_queue()
	animation_player.stop()
	animation_player.play(animation_name, 0.0, 1.0, false)
	return true


func _stop_other_animation_players(node: Node, active_player: AnimationPlayer) -> void:
	if node is AnimationPlayer and node != active_player:
		(node as AnimationPlayer).stop()
	for child in node.get_children():
		_stop_other_animation_players(child, active_player)


func _play_idle() -> bool:
	if animation_player == null:
		return false
	var animation_name := _idle_animation_name()
	if not animation_player.has_animation(animation_name):
		return false
	_current_action = "idle"
	_current_action_animation = animation_name
	animation_player.play(animation_name, 0.08, 1.0, false)
	return true


func _idle_animation_name() -> String:
	if weapon_name in ["m4a1", "usp"]:
		var silenced_idle := "idle" if silenced else "idle_unsil"
		if animation_player != null and animation_player.has_animation(silenced_idle):
			return silenced_idle
	if animation_player != null:
		for candidate in ["idle", "idle1", "idle_unsil"]:
			if animation_player.has_animation(candidate):
				return candidate
	return "idle"


func _prepare_idle_loops() -> void:
	if animation_player == null:
		return
	for animation_name in ["idle", "idle1", "idle_unsil"]:
		if animation_player.has_animation(animation_name):
			var animation := animation_player.get_animation(animation_name)
			if animation != null:
				animation.loop_mode = Animation.LOOP_LINEAR


func _on_animation_finished(animation_name: StringName) -> void:
	if String(animation_name) != _current_action_animation:
		return
	if _current_action == "equipment_pullpin":
		if animation_player != null and animation_player.has_animation("throw"):
			_play_action("throw", "equipment_throw")
			equipment_throw_released.emit()
			return
		equipment_throw_released.emit()
	if _current_action == "silencer" and _pending_silenced != null:
		silenced = bool(_pending_silenced)
		if _silencer_states.has(weapon_name):
			_silencer_states[weapon_name] = silenced
		_pending_silenced = null
	_prepare_idle_loops()
	_play_idle()


func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null


func _find_animation_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for child in node.get_children():
		var found := _find_animation_player(child)
		if found != null:
			return found
	return null


func _set_visual_layers(node: Node, layer_mask: int) -> void:
	if node is VisualInstance3D:
		(node as VisualInstance3D).layers = layer_mask
	for child in node.get_children():
		_set_visual_layers(child, layer_mask)


func _disable_shadows(node: Node) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child in node.get_children():
		_disable_shadows(child)
