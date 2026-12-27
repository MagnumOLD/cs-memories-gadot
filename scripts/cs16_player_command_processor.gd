extends Node
class_name CS16PlayerCommandProcessor
## Executes player intents independently of their source (local input or future host transport).

const MATCH_STATE_SCRIPT := preload("res://scripts/cs16_match_state.gd")

var context: CS16GameInputContext


func configure(input_context: CS16GameInputContext) -> void:
	context = input_context


func submit(command: CS16PlayerCommand) -> bool:
	if context == null or command == null:
		return false
	match command.action:
		CS16PlayerCommand.Action.USE:
			if not _can_control_player():
				return false
			if context.bomb_controller != null and context.bomb_controller.try_interact():
				return true
			if context.weapon_controller != null and context.weapon_controller.try_pickup_nearby():
				return true
			return context.world_item_manager != null and context.world_item_manager.try_pickup_world_items()
		CS16PlayerCommand.Action.DROP:
			if not _can_control_player() or context.weapon_controller == null:
				return false
			if context.bomb_controller != null and context.bomb_controller.has_selected_bomb():
				return context.bomb_controller.drop_carried_bomb()
			return context.weapon_controller.drop_current_weapon()
		CS16PlayerCommand.Action.CYCLE_GRENADE:
			if not _can_control_player() or context.grenade_controller == null:
				return false
			if context.bomb_controller != null:
				context.bomb_controller.clear_selection()
			if not context.grenade_controller.cycle_grenade():
				return false
			var viewmodel := _get_viewmodel()
			if viewmodel != null:
				viewmodel.set_equipment(context.grenade_controller.selected_grenade)
			return true
		CS16PlayerCommand.Action.RELOAD:
			return _can_control_player() and context.weapon_controller != null and context.weapon_controller.try_reload()
		CS16PlayerCommand.Action.PRIMARY_ATTACK:
			if not _can_control_player() or context.inventory_controller == null:
				return false
			context.inventory_controller.handle_primary_attack()
			return true
		CS16PlayerCommand.Action.PRIMARY_ATTACK_RELEASE:
			if context.weapon_controller != null:
				context.weapon_controller.set_primary_attack_held(false)
			if context.bomb_controller != null:
				context.bomb_controller.release_plant_input()
			return true
		CS16PlayerCommand.Action.SECONDARY_ATTACK:
			return _can_control_player() and context.weapon_controller != null and context.weapon_controller.try_secondary()
		CS16PlayerCommand.Action.TOGGLE_NIGHTVISION:
			if not _can_control_player() or context.buy_system == null or not context.buy_system.nightvision_owned:
				return false
			context.buy_system.toggle_night_vision()
			if context.nightvision_refresh.is_valid():
				context.nightvision_refresh.call()
			return true
		CS16PlayerCommand.Action.TOGGLE_DEBUG_CAMERA:
			if context.debug_camera_controller == null:
				return false
			context.debug_camera_controller.toggle()
			return true
		CS16PlayerCommand.Action.LOOK:
			return _apply_look(command.look_delta)
		_:
			return false


func _can_control_player() -> bool:
	if context == null or context.match_state == null:
		return false
	if context.match_state.team not in [MATCH_STATE_SCRIPT.Team.TERRORISTS, MATCH_STATE_SCRIPT.Team.COUNTER_TERRORISTS]:
		return false
	if context.player_team_controller != null:
		return context.player_team_controller.is_player_alive()
	if context.player == null or not is_instance_valid(context.player):
		return false
	var damageable := context.player.get_node_or_null("CS16Damageable") as CS16Damageable
	return damageable != null and damageable.is_alive


func _apply_look(mouse_delta: Vector2) -> bool:
	if context == null or context.player == null or context.player_camera == null:
		return false
	if context.debug_camera_controller != null and context.debug_camera_controller.active:
		var invert_debug := -1.0 if context.main_menu != null and context.main_menu.get_invert_mouse() else 1.0
		context.debug_camera_controller.rotate_camera(mouse_delta, invert_debug)
		return true
	var settings := context.main_menu
	var weapons := context.weapon_controller
	var sensitivity := settings.get_mouse_sensitivity() if settings != null else 0.0025
	var invert_y := -1.0 if settings != null and settings.get_invert_mouse() else 1.0
	if weapons != null and weapons.is_scope_enabled() and settings != null:
		sensitivity *= settings.get_zoom_sensitivity_ratio()
	context.player.rotation.y -= mouse_delta.x * sensitivity
	context.player.pitch = clampf(context.player.pitch - mouse_delta.y * sensitivity * invert_y, deg_to_rad(-89.0), deg_to_rad(89.0))
	context.player_camera.rotation.x = context.player.pitch + (weapons.get_recoil_pitch() if weapons != null else 0.0)
	return true


func _get_viewmodel() -> CS16ViewModel:
	return context.player_camera.get_node_or_null("ViewModel") as CS16ViewModel if context != null and context.player_camera != null else null
