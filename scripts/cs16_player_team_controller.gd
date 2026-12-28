extends Node
class_name CS16PlayerTeamController
## Owns player team registration, model/spawn selection and round respawns.

const MATCH_STATE_SCRIPT := preload("res://scripts/cs16_match_state.gd")

var player: CharacterBody3D
var player_camera: Camera3D
var preview_camera: Camera3D
var weapon_controller: CS16WeaponController
var grenade_controller: CS16GrenadeController
var buy_menu: CS16BuyMenu
var bomb_controller: CS16BombController
var match_state: CS16MatchState
var map_definition: CS16MapDefinition
var map_manager: CS16MapManager
var debug_camera_active := false


func configure(
		controlled_player: CharacterBody3D,
		controlled_camera: Camera3D,
		spectator_camera: Camera3D,
		weapons: CS16WeaponController,
		grenades: CS16GrenadeController,
		menu: CS16BuyMenu,
		bomb: CS16BombController,
		state: CS16MatchState,
		definition: CS16MapDefinition,
		map: CS16MapManager
) -> void:
	player = controlled_player
	player_camera = controlled_camera
	preview_camera = spectator_camera
	weapon_controller = weapons
	grenade_controller = grenades
	buy_menu = menu
	bomb_controller = bomb
	match_state = state
	map_definition = definition
	map_manager = map


func select_team(team_value: int) -> bool:
	if player == null:
		return false
	if weapon_controller != null:
		weapon_controller.set_primary_attack_held(false)
	if team_value == MATCH_STATE_SCRIPT.Team.SPECTATOR:
		if player_camera != null and preview_camera != null:
			preview_camera.global_transform = player_camera.global_transform
		player.velocity = Vector3.ZERO
		player.set_physics_process(false)
		player.visible = false
		if player_camera != null:
			player_camera.current = false
		_register_player_team(team_value)
		debug_camera_active = true
		if preview_camera != null:
			preview_camera.make_current()
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		return true

	player.visible = true
	debug_camera_active = false
	var spawn_data := _get_spawn_data(team_value)
	player.global_position = spawn_data.position
	player.rotation.y = float(spawn_data.yaw)
	player.velocity = Vector3.ZERO
	var starting_weapon := "usp" if team_value == MATCH_STATE_SCRIPT.Team.COUNTER_TERRORISTS else "glock18"
	if weapon_controller != null and not weapon_controller.set_starting_weapon(starting_weapon):
		push_error("Could not initialize the selected team's CS 1.6 starting weapon: " + starting_weapon)
		return false
	var player_visual := player.get_node_or_null("CharacterVisual") as CS16PlayerVisual
	var starting_model := buy_menu.selected_model if buy_menu != null else ""
	if starting_model.is_empty():
		starting_model = "urban" if team_value == MATCH_STATE_SCRIPT.Team.COUNTER_TERRORISTS else "leet"
	if player_visual != null and not player_visual.set_model(starting_model):
		push_error("Could not initialize the selected team's classic player model: " + starting_model)
		return false
	player.set_physics_process(true)
	_register_player_team(team_value)
	if player_camera != null:
		player_camera.make_current()
	if bomb_controller != null:
		if team_value == MATCH_STATE_SCRIPT.Team.TERRORISTS:
			bomb_controller.assign_bomb(player)
		else:
			bomb_controller.clear_carried_bomb()
	return true


func respawn_for_round() -> void:
	if match_state == null or player == null:
		return
	var team_value := match_state.team
	var spawn_data := _get_spawn_data(team_value)
	player.global_position = spawn_data.position
	player.rotation.y = float(spawn_data.yaw)
	player.velocity = Vector3.ZERO
	player.set_physics_process(true)
	var damageable := player.get_node("CS16Damageable") as CS16Damageable
	damageable.health = 100.0
	damageable.is_alive = true
	damageable.armor = 0.0
	damageable.has_helmet = false
	var starting_weapon := "usp" if team_value == MATCH_STATE_SCRIPT.Team.COUNTER_TERRORISTS else "glock18"
	if weapon_controller != null:
		weapon_controller.set_starting_weapon(starting_weapon)
	var player_visual := player.get_node_or_null("CharacterVisual") as CS16PlayerVisual
	if player_visual != null:
		player_visual.reset_death_animation()
	_register_player_team(team_value)
	if team_value == MATCH_STATE_SCRIPT.Team.TERRORISTS and bomb_controller != null:
		bomb_controller.assign_bomb(player)
	if buy_menu != null and buy_menu.visible_menu:
		buy_menu.hide_menu()


func handle_player_died() -> void:
	if player == null:
		return
	if weapon_controller != null:
		weapon_controller.set_primary_attack_held(false)
	var player_visual := player.get_node_or_null("CharacterVisual") as CS16PlayerVisual
	var pmove_player := player as PmoveCharacter3D
	var damageable := player.get_node_or_null("CS16Damageable") as CS16Damageable
	if pmove_player != null:
		# Keep GoldSrc movement and ground collision alive during the death sequence.
		# Remove player input without discarding the body velocity.
		pmove_player.read_input = false
		pmove_player.move_input = Vector2.ZERO
		pmove_player.jump = false
		pmove_player.crouch = false
		pmove_player.walk = false
		if damageable != null and damageable.last_hit_direction.length_squared() > 0.000001:
			var knockback := clampf(damageable.last_health_damage * 0.02, 0.6, 2.5)
			pmove_player.velocity += damageable.last_hit_direction * knockback + Vector3.UP * knockback * 0.22
	if player_visual != null:
		player_visual.play_death_animation(
			pmove_player != null and pmove_player.is_crouched,
			damageable.last_hitgroup if damageable != null else CS16Damageable.HITGROUP_GENERIC,
			damageable.last_hit_direction if damageable != null else Vector3.ZERO
		)
	player.set_physics_process(true)
	if weapon_controller != null:
		weapon_controller.drop_primary_on_death()
	# CS 1.6 drops the primary firearm, carried grenades and C4 on death.
	if grenade_controller != null:
		grenade_controller.drop_all()
	if bomb_controller != null:
		bomb_controller.drop_carried_bomb()


func is_player_alive() -> bool:
	if player == null or not is_instance_valid(player):
		return false
	var damageable := player.get_node_or_null("CS16Damageable") as CS16Damageable
	return damageable != null and damageable.is_alive


func _register_player_team(team_value: int) -> void:
	player.remove_from_group("cs16_team_t")
	player.remove_from_group("cs16_team_ct")
	if team_value == MATCH_STATE_SCRIPT.Team.TERRORISTS:
		player.add_to_group("cs16_team_t")
	elif team_value == MATCH_STATE_SCRIPT.Team.COUNTER_TERRORISTS:
		player.add_to_group("cs16_team_ct")


func _get_spawn_data(team_value: int) -> Dictionary:
	var spawn_class := String(map_definition.ct_spawn_class if team_value == MATCH_STATE_SCRIPT.Team.COUNTER_TERRORISTS else map_definition.t_spawn_class)
	return map_manager.get_spawn_data(spawn_class)
