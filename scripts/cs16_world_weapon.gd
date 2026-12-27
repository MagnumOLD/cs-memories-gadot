extends RigidBody3D
class_name CS16WorldWeapon
## Original CS 1.6 world weapon model with a player-only proximity pickup area.

const MODEL_TEXTURE_BINDER = preload("res://scripts/cs16_model_texture_binder.gd")

const WORLD_MODEL_SCENES := {
	"glock18": "res://models/weapons/glock18/worldmodel.scn",
	"usp": "res://models/weapons/usp/worldmodel.scn",
	"p228": "res://models/weapons/p228/worldmodel.scn",
	"deagle": "res://models/weapons/deagle/worldmodel.scn",
	"fiveseven": "res://models/weapons/fiveseven/worldmodel.scn",
	"elite": "res://models/weapons/elite/worldmodel.scn",
	"m3": "res://models/weapons/m3/worldmodel.scn",
	"xm1014": "res://models/weapons/xm1014/worldmodel.scn",
	"mac10": "res://models/weapons/mac10/worldmodel.scn",
	"tmp": "res://models/weapons/tmp/worldmodel.scn",
	"mp5": "res://models/weapons/mp5/worldmodel.scn",
	"ump45": "res://models/weapons/ump45/worldmodel.scn",
	"p90": "res://models/weapons/p90/worldmodel.scn",
	"m249": "res://models/weapons/m249/worldmodel.scn",
	"ak47": "res://models/weapons/ak47/worldmodel.scn",
	"m4a1": "res://models/weapons/m4a1/worldmodel.scn",
	"galil": "res://models/weapons/galil/worldmodel.scn",
	"famas": "res://models/weapons/famas/worldmodel.scn",
	"aug": "res://models/weapons/aug/worldmodel.scn",
	"sg552": "res://models/weapons/sg552/worldmodel.scn",
	"awp": "res://models/weapons/awp/worldmodel.scn",
	"scout": "res://models/weapons/scout/worldmodel.scn",
	"g3sg1": "res://models/weapons/g3sg1/worldmodel.scn",
	"sg550": "res://models/weapons/sg550/worldmodel.scn",
}

@export var weapon_name := "usp"
@export_range(0, 100) var magazine_ammo := 12
@export_range(0, 200) var reserve_ammo := 24

var model_ready := false
var _nearby_players: Array[Node3D] = []
var _model_instance: Node3D


func configure(value: String, magazine_value: int, reserve_value: int) -> void:
	weapon_name = value
	magazine_ammo = magazine_value
	reserve_ammo = reserve_value


func _ready() -> void:
	add_to_group("cs16_world_weapons")
	var scene_path: String = WORLD_MODEL_SCENES.get(weapon_name, "")
	if scene_path.is_empty():
		push_error("Unsupported CS16 world weapon: " + weapon_name)
		return
	var packed := load(scene_path) as PackedScene
	if packed == null:
		push_error("Original CS16 world model scene is missing: " + scene_path)
		return
	_model_instance = packed.instantiate() as Node3D
	if _model_instance == null:
		push_error("Original CS16 world model root is not Node3D: " + scene_path)
		return
	var textured_surface_count := MODEL_TEXTURE_BINDER.apply(_model_instance, weapon_name, "worldmodel")
	if textured_surface_count <= 0:
		_model_instance.free()
		_model_instance = null
		push_error("Original CS16 world weapon has no bound GoldSrc textures: " + weapon_name)
		return
	_model_instance.name = "OriginalWorldModel"
	add_child(_model_instance)
	_fit_collision_to_model()
	var area := get_node_or_null("PickupArea") as Area3D
	if area == null:
		push_error("CS16 world weapon scene has no PickupArea.")
		return
	area.collision_layer = 0
	area.collision_mask = 2
	area.monitoring = true
	area.body_entered.connect(_on_body_entered)
	area.body_exited.connect(_on_body_exited)
	model_ready = true


func try_pickup(player: Node3D) -> bool:
	if not model_ready or not is_instance_valid(player):
		return false
	var pickup_area := get_node_or_null("PickupArea") as Area3D
	var inside_area := _nearby_players.has(player)
	if pickup_area != null and pickup_area.overlaps_body(player):
		inside_area = true
	# Physics overlap signals can arrive one tick after a freshly dropped item is moved.
	# Keep E pickup responsive during that transition without depending on signal timing.
	if not inside_area and player.global_position.distance_to(global_position) > 1.5:
		return false
	var controller := player.get_node_or_null("WeaponController")
	if controller == null or not controller.has_method("pickup_weapon"):
		return false
	var auto_switch := bool(player.get_meta("cs16_auto_weapon_switch", true))
	if not bool(controller.call("pickup_weapon", weapon_name, magazine_ammo, reserve_ammo, auto_switch)):
		return false
	queue_free()
	return true


func _on_body_entered(body: Node3D) -> void:
	if body.is_in_group("cs16_players") and not _nearby_players.has(body):
		_nearby_players.append(body)


func _on_body_exited(body: Node3D) -> void:
	_nearby_players.erase(body)


func _fit_collision_to_model() -> void:
	var collision := get_node_or_null("WorldCollision") as CollisionShape3D
	if collision == null or _model_instance == null:
		return
	var bounds := AABB()
	var has_bounds := false
	var pending: Array[Node] = [_model_instance]
	while not pending.is_empty():
		var current: Node = pending.pop_back()
		if current is VisualInstance3D:
			var visual := current as VisualInstance3D
			var local_aabb := visual.get_aabb()
			if local_aabb.size.length_squared() > 0.000001:
				var to_body := global_transform.affine_inverse() * visual.global_transform
				var transformed_aabb: AABB = local_aabb * to_body
				if has_bounds:
					bounds = bounds.merge(transformed_aabb)
				else:
					bounds = transformed_aabb
					has_bounds = true
		for child in current.get_children():
			pending.append(child)
	if not has_bounds:
		return
	var box := BoxShape3D.new()
	box.size = Vector3(
		maxf(bounds.size.x, 0.10),
		maxf(bounds.size.y, 0.06),
		maxf(bounds.size.z, 0.10)
	) * 1.08
	collision.shape = box
	collision.position = bounds.position + bounds.size * 0.5
	collision.rotation = Vector3.ZERO
