extends RigidBody3D
class_name CS16WorldItem
## Original CS16 dropped grenade or C4 backpack with proximity pickup.

const MODEL_TEXTURE_BINDER = preload("res://scripts/cs16_model_texture_binder.gd")

const WORLD_MODEL_SCENES := {
	"hegrenade": "res://models/items/hegrenade/worldmodel.scn",
	"flashbang": "res://models/items/flashbang/worldmodel.scn",
	"smokegrenade": "res://models/items/smokegrenade/worldmodel.scn",
	"c4": "res://models/items/c4_backpack/worldmodel.scn",
}

@export_enum("hegrenade", "flashbang", "smokegrenade", "c4") var item_type := "hegrenade"

var model_ready := false
var load_visual_model := true
var _nearby_players: Array[Node3D] = []
var _model_instance: Node3D


func configure(value: String) -> void:
	item_type = value


func _ready() -> void:
	add_to_group("cs16_world_items")
	mass = 0.16 if item_type != "c4" else 0.28
	linear_damp = 1.5
	angular_damp = 2.0
	collision_layer = 0
	collision_mask = 1
	var collision := CollisionShape3D.new()
	collision.name = "WorldCollision"
	var sphere := SphereShape3D.new()
	sphere.radius = 0.045 if item_type != "c4" else 0.12
	collision.shape = sphere
	add_child(collision)

	var area := Area3D.new()
	area.name = "PickupArea"
	area.collision_layer = 0
	area.collision_mask = 2
	area.monitoring = true
	var pickup_shape := CollisionShape3D.new()
	var pickup_sphere := SphereShape3D.new()
	pickup_sphere.radius = 1.0
	pickup_shape.shape = pickup_sphere
	pickup_shape.position.y = 0.3
	area.add_child(pickup_shape)
	add_child(area)
	area.body_entered.connect(_on_body_entered)
	area.body_exited.connect(_on_body_exited)

	var scene_path: String = WORLD_MODEL_SCENES.get(item_type, "")
	if scene_path.is_empty():
		push_error("Unsupported CS16 world item: " + item_type)
		return
	if not load_visual_model:
		model_ready = true
		return
	var packed := load(scene_path) as PackedScene
	if packed == null:
		push_error("Original CS16 world item model scene is missing: " + scene_path)
		return
	_model_instance = packed.instantiate() as Node3D
	if _model_instance == null:
		push_error("Original CS16 world item model root is not Node3D: " + scene_path)
		return
	var texture_model_name := "c4_backpack" if item_type == "c4" else item_type
	var textured_surface_count := MODEL_TEXTURE_BINDER.apply_equipment_world(_model_instance, texture_model_name)
	if textured_surface_count <= 0:
		_model_instance.free()
		_model_instance = null
		push_error("Original CS16 world item has no bound GoldSrc textures: " + item_type)
		return
	_model_instance.name = "OriginalWorldModel"
	add_child(_model_instance)
	model_ready = true


func try_pickup(player: Node3D) -> bool:
	if not model_ready or not is_instance_valid(player) or not player.is_in_group("cs16_players"):
		return false
	var damageable := player.get_node_or_null("CS16Damageable") as CS16Damageable
	if damageable == null or not damageable.is_alive:
		return false
	var pickup_area := get_node_or_null("PickupArea") as Area3D
	var inside_area := _nearby_players.has(player)
	if pickup_area != null and pickup_area.overlaps_body(player):
		inside_area = true
	if not inside_area and player.global_position.distance_to(global_position) > 1.5:
		return false

	if item_type == "c4":
		if not player.is_in_group("cs16_team_t"):
			return false
		var bomb_controller: Node = player.get_parent().get_node_or_null("BombController")
		if bomb_controller == null or not bomb_controller.has_method("try_pickup_bomb"):
			return false
		if not bool(bomb_controller.call("try_pickup_bomb", player)):
			return false
	else:
		var grenade_controller: Node = player.get_node_or_null("GrenadeController")
		if grenade_controller == null or not grenade_controller.has_method("add_grenade"):
			return false
		if not bool(grenade_controller.call("add_grenade", item_type)):
			return false
	queue_free()
	return true


func _on_body_entered(body: Node3D) -> void:
	if body.is_in_group("cs16_players") and not _nearby_players.has(body):
		_nearby_players.append(body)


func _on_body_exited(body: Node3D) -> void:
	_nearby_players.erase(body)
