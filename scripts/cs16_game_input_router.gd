extends RefCounted
class_name CS16GameInputRouter
## Owns local keyboard/mouse event routing and default gameplay action bindings.

const MATCH_STATE_SCRIPT = preload("res://scripts/cs16_match_state.gd")

var _session: Node


func configure(session: Node) -> void:
	_session = session


func create_input_actions() -> void:
	_ensure_key_action(&"cs_move_forward", KEY_W)
	_ensure_key_action(&"cs_move_back", KEY_S)
	_ensure_key_action(&"cs_move_left", KEY_A)
	_ensure_key_action(&"cs_move_right", KEY_D)
	_ensure_key_action(&"cs_jump", KEY_SPACE)
	_ensure_key_action(&"cs_crouch", KEY_CTRL)
	_ensure_key_action(&"cs_walk", KEY_SHIFT)


func _ensure_key_action(action: StringName, keycode: int) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	elif not InputMap.action_get_events(action).is_empty():
		return
	var event := InputEventKey.new()
	event.physical_keycode = keycode
	InputMap.action_add_event(action, event)


func _event_keycode(event: InputEvent) -> int:
	if not (event is InputEventKey):
		return KEY_NONE
	var key_event := event as InputEventKey
	return int(key_event.physical_keycode if key_event.physical_keycode != 0 else key_event.keycode)


func _matches_bound_key(event: InputEventKey, action_name: StringName) -> bool:
	for binding in InputMap.action_get_events(action_name):
		if not (binding is InputEventKey):
			continue
		var bound_key := binding as InputEventKey
		if bound_key.physical_keycode != 0 and event.physical_keycode == bound_key.physical_keycode:
			return true
		if bound_key.keycode != 0 and event.keycode == bound_key.keycode:
			return true
	return false


func _is_action_pressed(event: InputEvent, action_name: StringName, default_keycode: int) -> bool:
	if not (event is InputEventKey):
		return false
	var key_event := event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return false
	if InputMap.has_action(action_name):
		if key_event.is_action_pressed(action_name):
			return true
		return _matches_bound_key(key_event, action_name)
	return _event_keycode(key_event) == default_keycode


func _is_action_released(event: InputEvent, action_name: StringName, default_keycode: int) -> bool:
	if not (event is InputEventKey):
		return false
	var key_event := event as InputEventKey
	if key_event.pressed:
		return false
	if InputMap.has_action(action_name):
		if key_event.is_action_released(action_name):
			return true
		return _matches_bound_key(key_event, action_name)
	return _event_keycode(key_event) == default_keycode


func handle_unhandled_input(event: InputEvent) -> void:
	var radio_controller := _session.get("radio_controller") as CS16RadioController
	var buy_menu := _session.get("buy_menu") as CS16BuyMenu
	var match_state := _session.get("match_state") as CS16MatchState
	var buy_system := _session.get("buy_system") as CS16BuySystem
	var weapon_controller := _session.get("weapon_controller") as CS16WeaponController
	var bomb_controller := _session.get("bomb_controller") as CS16BombController
	var grenade_controller := _session.get("grenade_controller") as CS16GrenadeController
	var main_menu := _session.get("main_menu") as CS16MainMenu
	var debug_camera_active := bool(_session.get("debug_camera_active"))

	if event is InputEventKey and event.pressed and not event.echo and (event.physical_keycode == KEY_ESCAPE or event.keycode == KEY_ESCAPE):
		_session.call("handle_gameplay_escape")
		var escape_viewport := _session.get_viewport()
		if escape_viewport != null:
			escape_viewport.set_input_as_handled()
		return
	if event is InputEventKey and _is_action_pressed(event, "cs_scoreboard", KEY_TAB):
		if radio_controller == null or not radio_controller.is_menu_open():
			if buy_menu != null:
				buy_menu.set_scoreboard_visible(true)
		var input_viewport := _session.get_viewport()
		if input_viewport != null:
			input_viewport.set_input_as_handled()
		return
	if event is InputEventKey and _is_action_released(event, "cs_scoreboard", KEY_TAB):
		if buy_menu != null:
			buy_menu.set_scoreboard_visible(false)
		var input_viewport := _session.get_viewport()
		if input_viewport != null:
			input_viewport.set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if radio_controller != null and radio_controller.is_menu_open():
			if _is_action_pressed(event, "cs_radio_menu1", KEY_Z):
				radio_controller.close_menu()
			elif _is_action_pressed(event, "cs_radio_menu2", KEY_X):
				radio_controller.open_menu(2)
			elif _is_action_pressed(event, "cs_radio_menu3", KEY_C):
				radio_controller.open_menu(3)
			else:
				radio_controller.handle_menu_key(_event_keycode(event))
			return
		if buy_menu != null and buy_menu.handle_selection_key(_event_keycode(event)):
			return
		if _handle_weapon_selection_key(event):
			return
		if _event_keycode(event) == KEY_N and not debug_camera_active and _is_player_alive() and buy_system != null and buy_system.nightvision_owned and (buy_menu == null or not buy_menu.visible_menu):
			buy_system.toggle_night_vision()
			_update_nightvision_overlay()
			return
		if not debug_camera_active and _is_player_alive() and match_state != null and match_state.team in [MATCH_STATE_SCRIPT.Team.TERRORISTS, MATCH_STATE_SCRIPT.Team.COUNTER_TERRORISTS] and (buy_menu == null or not buy_menu.visible_menu) and radio_controller != null:
			if _is_action_pressed(event, "cs_radio_menu1", KEY_Z):
				radio_controller.toggle_menu()
				return
			if _is_action_pressed(event, "cs_radio_menu2", KEY_X):
				radio_controller.open_menu(2)
				return
			if _is_action_pressed(event, "cs_radio_menu3", KEY_C):
				radio_controller.open_menu(3)
				return
		if _is_action_pressed(event, "cs_team_menu", KEY_M) and buy_menu != null and match_state != null:
			_hide_weapon_selection()
			if match_state.team != MATCH_STATE_SCRIPT.Team.NONE:
				if weapon_controller != null:
					weapon_controller.set_primary_attack_held(false)
				buy_menu.show_team_selection()
				return
			elif match_state.team == MATCH_STATE_SCRIPT.Team.NONE:
				buy_menu.show_team_selection()
				return
		if _is_action_pressed(event, "cs_buy_menu", KEY_B) and not debug_camera_active and buy_menu != null:
			_hide_weapon_selection()
			if weapon_controller != null:
				weapon_controller.set_primary_attack_held(false)
			buy_menu.toggle_buy_menu()
			return
		if match_state != null and match_state.team == MATCH_STATE_SCRIPT.Team.NONE and buy_menu != null:
			if _event_keycode(event) == KEY_1:
				buy_menu.select_team(MATCH_STATE_SCRIPT.Team.COUNTER_TERRORISTS)
				return
			if _event_keycode(event) == KEY_2:
				buy_menu.select_team(MATCH_STATE_SCRIPT.Team.TERRORISTS)
				return
		if _event_keycode(event) == KEY_F1:
			_toggle_debug_camera()
			return
		if not debug_camera_active and _is_player_alive() and weapon_controller != null and match_state != null and match_state.team in [MATCH_STATE_SCRIPT.Team.TERRORISTS, MATCH_STATE_SCRIPT.Team.COUNTER_TERRORISTS] and (buy_menu == null or not buy_menu.visible_menu):
			if _is_action_pressed(event, "cs_use", KEY_E):
				if bomb_controller != null and bomb_controller.try_interact():
					return
				if weapon_controller.try_pickup_nearby():
					return
				_try_pickup_world_items()
				return
			if _is_action_pressed(event, "cs_drop", KEY_G):
				if bomb_controller != null and bomb_controller.has_selected_bomb():
					bomb_controller.drop_carried_bomb()
				else:
					weapon_controller.drop_current_weapon()
				return
			if _is_action_pressed(event, "cs_cycle_grenade", KEY_V) and grenade_controller != null:
				if bomb_controller != null:
					bomb_controller.clear_selection()
				if grenade_controller.cycle_grenade():
					var viewmodel := _get_viewmodel()
					if viewmodel != null:
						viewmodel.set_equipment(grenade_controller.selected_grenade)
				else:
					print("No grenades in inventory.")
				return
			if _is_action_pressed(event, "cs_reload", KEY_R):
				weapon_controller.try_reload()
				return

	if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and not debug_camera_active and _is_player_alive() and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and weapon_controller != null:
		var wheel_direction := 1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1
		if main_menu != null and main_menu.weapon_switch_mode == 1:
			_cycle_inventory_selection(wheel_direction)
		else:
			_cycle_weapon_selection(wheel_direction)
		return

	if event is InputEventMouseButton and not event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if weapon_controller != null:
			weapon_controller.set_primary_attack_held(false)
		if bomb_controller != null:
			bomb_controller.release_plant_input()

	if event is InputEventMouseButton and event.pressed and not debug_camera_active and _is_player_alive() and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and weapon_controller != null and match_state != null and match_state.team in [MATCH_STATE_SCRIPT.Team.TERRORISTS, MATCH_STATE_SCRIPT.Team.COUNTER_TERRORISTS]:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_handle_primary_attack()
			return
		if event.button_index == MOUSE_BUTTON_RIGHT:
			weapon_controller.try_secondary()
			return

	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var mouse_motion := event as InputEventMouseMotion
		_process_mouse_motion(mouse_motion.relative)
# Event processing now belongs to this router; state mutations are delegated to the session.


func process_mouse_motion(mouse_delta: Vector2) -> void:
	var main_menu := _session.get("main_menu") as CS16MainMenu
	var debug_camera_active := bool(_session.get("debug_camera_active"))
	var player := _session.get("player") as CharacterBody3D
	var player_camera := _session.get("player_camera") as Camera3D
	var weapon_controller := _session.get("weapon_controller") as CS16WeaponController
	var filtered_mouse_motion: Vector2 = _session.get("_filtered_mouse_motion")
	if main_menu != null and main_menu.get_mouse_filter_enabled():
		filtered_mouse_motion = filtered_mouse_motion.lerp(mouse_delta, 0.5)
	else:
		filtered_mouse_motion = mouse_delta
	_session.set("_filtered_mouse_motion", filtered_mouse_motion)
	var invert_y := -1.0 if main_menu != null and main_menu.get_invert_mouse() else 1.0
	if debug_camera_active:
		_session.call("_rotate_debug_camera", filtered_mouse_motion, invert_y)
		return
	var mouse_sensitivity := main_menu.get_mouse_sensitivity() if main_menu != null else 0.0025
	if weapon_controller != null and weapon_controller.is_scope_enabled() and main_menu != null:
		mouse_sensitivity *= main_menu.get_zoom_sensitivity_ratio()
	player.rotation.y -= filtered_mouse_motion.x * mouse_sensitivity
	player.pitch = clampf(player.pitch - filtered_mouse_motion.y * mouse_sensitivity * invert_y,
			deg_to_rad(-89.0), deg_to_rad(89.0))
	player_camera.rotation.x = player.pitch + (weapon_controller.get_recoil_pitch() if weapon_controller != null else 0.0)


func _session_call(method_name: StringName, args: Array = []) -> Variant:
	return _session.callv(method_name, args)

func _is_player_alive() -> bool:
	return bool(_session.call("_is_player_alive"))


func _try_pickup_world_items() -> bool:
	return bool(_session.call("_try_pickup_world_items"))


func _toggle_debug_camera() -> void:
	_session.call("_toggle_debug_camera")


func _hide_weapon_selection() -> void:
	_session.call("_hide_weapon_selection")


func _handle_weapon_selection_key(event: InputEventKey) -> bool:
	return bool(_session.call("_handle_weapon_selection_key", event))


func _get_viewmodel() -> CS16ViewModel:
	return _session.call("_get_viewmodel") as CS16ViewModel


func _update_nightvision_overlay() -> void:
	_session.call("_update_nightvision_overlay")


func _handle_primary_attack() -> void:
	_session.call("_handle_primary_attack")


func _cycle_inventory_selection(direction: int) -> bool:
	return bool(_session.call("_cycle_inventory_selection", direction))


func _cycle_weapon_selection(direction: int) -> bool:
	return bool(_session.call("_cycle_weapon_selection", direction))
