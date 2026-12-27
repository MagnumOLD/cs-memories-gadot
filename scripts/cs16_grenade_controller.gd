extends Node
class_name CS16GrenadeController
## Inventory and throwing controls for the three classic CS16 grenade types.

const PROJECTILE_SCRIPT := preload("res://scripts/cs16_grenade_projectile.gd")
const WORLD_ITEM_SCENE := preload("res://scenes/world_item.tscn")
const GRENADE_ORDER := ["hegrenade", "flashbang", "smokegrenade"]
const MAX_COUNTS := {"hegrenade": 1, "flashbang": 2, "smokegrenade": 1}
const THROW_SPEED := 16.5

signal inventory_changed(grenade_type: String, count: int)
signal selected_grenade_changed(grenade_type: String)

var inventory := {"hegrenade": 0, "flashbang": 0, "smokegrenade": 0}
var selected_grenade := ""
var _player: CharacterBody3D
var _camera: Camera3D
var _world_root: Node3D


func _ready() -> void:
	_player = get_parent() as CharacterBody3D
	if _player == null:
		push_error("CS16GrenadeController must be a child of the player CharacterBody3D.")
		return
	_camera = _player.get_node_or_null("Camera3D") as Camera3D
	if _camera == null:
		push_error("CS16GrenadeController requires the player's Camera3D.")


func configure_world(world_root: Node3D) -> void:
	_world_root = world_root


func can_add_grenade(grenade_type: String) -> bool:
	return MAX_COUNTS.has(grenade_type) and int(inventory.get(grenade_type, 0)) < int(MAX_COUNTS.get(grenade_type, 0))


func add_grenade(grenade_type: String) -> bool:
	if not can_add_grenade(grenade_type):
		return false
	inventory[grenade_type] = int(inventory[grenade_type]) + 1
	inventory_changed.emit(grenade_type, int(inventory[grenade_type]))
	return true


func reset_inventory() -> void:
	for grenade_type in GRENADE_ORDER:
		inventory[grenade_type] = 0
		inventory_changed.emit(grenade_type, 0)
	selected_grenade = ""
	selected_grenade_changed.emit(selected_grenade)


func get_grenade_count(grenade_type: String) -> int:
	return int(inventory.get(grenade_type, 0))


func drop_all() -> int:
	if _player == null:
		return 0
	var world := _world_root
	if world == null:
		return 0
	var forward := -_player.global_basis.z
	var dropped_count := 0
	var offset_index := 0
	for grenade_type in GRENADE_ORDER:
		var count := int(inventory[grenade_type])
		var dropped_for_type := 0
		for _item_index in range(count):
			var dropped := WORLD_ITEM_SCENE.instantiate() as CS16WorldItem
			if dropped == null:
				break
			dropped.configure(grenade_type)
			world.add_child(dropped)
			var side := _player.global_basis.x * (0.12 if offset_index % 2 == 0 else -0.12)
			dropped.global_position = _player.global_position + forward * 0.55 + Vector3.UP * 0.18 + side
			dropped.apply_central_impulse(forward * 0.055 + Vector3.UP * 0.045 + side * 0.08)
			dropped_count += 1
			dropped_for_type += 1
			offset_index += 1
		if dropped_for_type > 0:
			inventory[grenade_type] = count - dropped_for_type
			inventory_changed.emit(grenade_type, int(inventory[grenade_type]))
	selected_grenade = ""
	selected_grenade_changed.emit(selected_grenade)
	return dropped_count


func select_grenade(grenade_type: String) -> bool:
	if int(inventory.get(grenade_type, 0)) <= 0:
		return false
	selected_grenade = grenade_type
	selected_grenade_changed.emit(selected_grenade)
	return true


func clear_selection() -> void:
	if selected_grenade.is_empty():
		return
	selected_grenade = ""
	selected_grenade_changed.emit(selected_grenade)


func cycle_grenade() -> bool:
	var start_index := GRENADE_ORDER.find(selected_grenade)
	for offset in range(1, GRENADE_ORDER.size() + 1):
		var candidate: String = GRENADE_ORDER[(start_index + offset) % GRENADE_ORDER.size()]
		if int(inventory[candidate]) > 0:
			selected_grenade = candidate
			selected_grenade_changed.emit(selected_grenade)
			return true
	selected_grenade = ""
	selected_grenade_changed.emit(selected_grenade)
	return false


func has_selected_grenade() -> bool:
	return not selected_grenade.is_empty() and int(inventory.get(selected_grenade, 0)) > 0


func throw_selected() -> bool:
	if _player == null or _camera == null or not has_selected_grenade():
		return false
	var damageable := _player.get_node_or_null("CS16Damageable") as CS16Damageable
	if damageable != null and not damageable.is_alive:
		return false
	var projectile := RigidBody3D.new()
	projectile.set_script(PROJECTILE_SCRIPT)
	projectile.call("configure", selected_grenade, _player)
	var world := _world_root
	if world == null:
		projectile.free()
		return false
	world.add_child(projectile)
	projectile.global_position = _camera.global_position + (-_camera.global_basis.z * 0.42) - (_camera.global_basis.y * 0.12)
	var direction := (-_camera.global_basis.z + Vector3.UP * 0.16).normalized()
	projectile.linear_velocity = direction * THROW_SPEED + _player.velocity
	projectile.angular_velocity = Vector3(3.2, 4.1, 2.4)
	inventory[selected_grenade] = int(inventory[selected_grenade]) - 1
	var thrown_type := selected_grenade
	if int(inventory[thrown_type]) <= 0:
		selected_grenade = ""
		for candidate in GRENADE_ORDER:
			if int(inventory[candidate]) > 0:
				selected_grenade = candidate
				break
		selected_grenade_changed.emit(selected_grenade)
	inventory_changed.emit(thrown_type, int(inventory[thrown_type]))
	return true
