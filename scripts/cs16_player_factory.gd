extends RefCounted
class_name CS16PlayerFactory
## Creates the local player actor and wires its scene-owned gameplay components.

const PLAYER_SCENE: PackedScene = preload("res://scenes/player.tscn")
const MOVEMENT_CONFIG = preload("res://scripts/cs16_movement_config.gd")
const GRENADE_CONTROLLER_SCRIPT = preload("res://scripts/cs16_grenade_controller.gd")


func create_player(
	world_root: Node3D,
	initial_spawn: Dictionary,
	surface_query: CS16SurfaceQuery,
	player_died_callback: Callable,
	equipment_throw_callback: Callable
) -> Dictionary:
	var player = PLAYER_SCENE.instantiate()
	if player == null:
		push_error("Could not instantiate the CS16 player scene.")
		return {}

	player.name = "Player"
	player.read_input = false
	player.add_to_group("cs16_players")
	player.position = initial_spawn.get("position", Vector3.ZERO)
	player.rotation.y = float(initial_spawn.get("yaw", 0.0))
	player.config = MOVEMENT_CONFIG.create()
	player.action_left = &"cs_move_left"
	player.action_right = &"cs_move_right"
	player.action_forward = &"cs_move_forward"
	player.action_back = &"cs_move_back"
	player.action_jump = &"cs_jump"
	player.action_crouch = &"cs_crouch"
	player.action_walk = &"cs_walk"
	world_root.add_child(player)

	var grenade_controller = GRENADE_CONTROLLER_SCRIPT.new()
	grenade_controller.name = "GrenadeController"
	player.add_child(grenade_controller)
	grenade_controller.configure_world(world_root)

	var damageable := player.get_node_or_null("CS16Damageable") as CS16Damageable
	if damageable != null and not damageable.died.is_connected(player_died_callback):
		damageable.died.connect(player_died_callback)

	player.set_physics_process(false)
	player.visible = false
	var weapon_controller := player.get_node_or_null("WeaponController") as CS16WeaponController
	if weapon_controller != null:
		weapon_controller.set_surface_query(surface_query)

	# The initial USP uses the original 250 Units/s pistol movement speed.
	player.contacts.unit = MOVEMENT_CONFIG.UNIT_SCALE
	player.game_speed_scale = 250.0 / 320.0
	var player_camera := player.get_node_or_null("Camera3D") as Camera3D
	var viewmodel := player_camera.get_node_or_null("ViewModel") as CS16ViewModel if player_camera != null else null
	if viewmodel != null and not viewmodel.equipment_throw_released.is_connected(equipment_throw_callback):
		viewmodel.equipment_throw_released.connect(equipment_throw_callback)
	# Keep the player camera inactive until team and player model selection finish.
	if player_camera != null:
		player_camera.current = false

	return {
		"player": player,
		"grenade_controller": grenade_controller,
		"weapon_controller": weapon_controller,
		"player_camera": player_camera,
	}
