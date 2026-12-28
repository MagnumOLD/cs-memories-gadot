extends RefCounted
class_name CS16GameInputRouter
## Owns local keyboard/mouse routing through typed dependencies, never GameSession.

const MATCH_STATE_SCRIPT = preload("res://scripts/cs16_match_state.gd")
var _context: CS16GameInputContext
var _filtered_mouse_motion := Vector2.ZERO

func configure(context: CS16GameInputContext) -> void:
	_context = context

func create_input_actions() -> void:
	ensure_key_action(&"cs_move_forward", KEY_W)
	ensure_key_action(&"cs_move_back", KEY_S)
	ensure_key_action(&"cs_move_left", KEY_A)
	ensure_key_action(&"cs_move_right", KEY_D)
	ensure_key_action(&"cs_jump", KEY_SPACE)
	ensure_key_action(&"cs_crouch", KEY_CTRL)
	ensure_key_action(&"cs_walk", KEY_SHIFT)

func ensure_key_action(action: StringName, keycode: int) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	elif not InputMap.action_get_events(action).is_empty():
		return
	var event := InputEventKey.new()
	event.physical_keycode = keycode
	InputMap.action_add_event(action, event)

func event_keycode(event: InputEvent) -> int:
	if not (event is InputEventKey): return KEY_NONE
	var key := event as InputEventKey
	return int(key.physical_keycode if key.physical_keycode != 0 else key.keycode)

func _matches_bound_key(event: InputEventKey, action: StringName) -> bool:
	for binding in InputMap.action_get_events(action):
		if binding is InputEventKey:
			var key := binding as InputEventKey
			if key.physical_keycode != 0 and event.physical_keycode == key.physical_keycode: return true
			if key.keycode != 0 and event.keycode == key.keycode: return true
	return false

func is_action_pressed(event: InputEvent, action: StringName, default_keycode: int) -> bool:
	if not (event is InputEventKey): return false
	var key := event as InputEventKey
	if not key.pressed or key.echo: return false
	if InputMap.has_action(action):
		return key.is_action_pressed(action) or _matches_bound_key(key, action)
	return event_keycode(key) == default_keycode

func _is_action_released(event: InputEvent, action: StringName, default_keycode: int) -> bool:
	if not (event is InputEventKey): return false
	var key := event as InputEventKey
	if key.pressed: return false
	if InputMap.has_action(action):
		return key.is_action_released(action) or _matches_bound_key(key, action)
	return event_keycode(key) == default_keycode

func handle_unhandled_input(event: InputEvent) -> void:
	if _context == null: return
	var radio := _context.radio_controller
	var buy_menu := _context.buy_menu
	var state := _context.match_state
	var purchases := _context.buy_system
	var weapons := _context.weapon_controller
	var settings := _context.main_menu
	var inventory := _context.inventory_controller

	if event is InputEventKey and event.pressed and not event.echo and (event.physical_keycode == KEY_ESCAPE or event.keycode == KEY_ESCAPE):
		if _context.escape_handler.is_valid(): _context.escape_handler.call()
		_mark_input_handled()
		return
	if event is InputEventKey and is_action_pressed(event, "cs_scoreboard", KEY_TAB):
		if (radio == null or not radio.is_menu_open()) and buy_menu != null: buy_menu.set_scoreboard_visible(true)
		_mark_input_handled()
		return
	if event is InputEventKey and _is_action_released(event, "cs_scoreboard", KEY_TAB):
		if buy_menu != null: buy_menu.set_scoreboard_visible(false)
		_mark_input_handled()
		return
	# Dead players may still open the scoreboard or pause, but cannot select, buy,
	# fire, reload, use, or drop items. Spectator camera movement is polled separately.
	if state != null and state.team in [MATCH_STATE_SCRIPT.Team.TERRORISTS, MATCH_STATE_SCRIPT.Team.COUNTER_TERRORISTS] and not _is_player_alive():
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if radio != null and radio.is_menu_open():
			if is_action_pressed(event, "cs_radio_menu1", KEY_Z): radio.close_menu()
			elif is_action_pressed(event, "cs_radio_menu2", KEY_X): radio.open_menu(2)
			elif is_action_pressed(event, "cs_radio_menu3", KEY_C): radio.open_menu(3)
			else: radio.handle_menu_key(event_keycode(event))
			return
		if buy_menu != null and buy_menu.handle_selection_key(event_keycode(event)): return
		if inventory != null and inventory.handle_weapon_selection_key(event): return
		if event_keycode(event) == KEY_N and not _is_debug_camera_active() and _is_player_alive() and purchases != null and purchases.nightvision_owned and (buy_menu == null or not buy_menu.visible_menu):
			_submit_player_command(CS16PlayerCommand.Action.TOGGLE_NIGHTVISION)
			return
		if not _is_debug_camera_active() and _is_player_alive() and state != null and state.team in [MATCH_STATE_SCRIPT.Team.TERRORISTS, MATCH_STATE_SCRIPT.Team.COUNTER_TERRORISTS] and (buy_menu == null or not buy_menu.visible_menu) and radio != null:
			if is_action_pressed(event, "cs_radio_menu1", KEY_Z): radio.toggle_menu(); return
			if is_action_pressed(event, "cs_radio_menu2", KEY_X): radio.open_menu(2); return
			if is_action_pressed(event, "cs_radio_menu3", KEY_C): radio.open_menu(3); return
		if is_action_pressed(event, "cs_team_menu", KEY_M) and buy_menu != null and state != null:
			_hide_weapon_selection()
			_submit_player_command(CS16PlayerCommand.Action.PRIMARY_ATTACK_RELEASE)
			buy_menu.show_team_selection()
			return
		if is_action_pressed(event, "cs_buy_menu", KEY_B) and not _is_debug_camera_active() and buy_menu != null:
			_hide_weapon_selection()
			_submit_player_command(CS16PlayerCommand.Action.PRIMARY_ATTACK_RELEASE)
			buy_menu.toggle_buy_menu()
			return
		if state != null and state.team == MATCH_STATE_SCRIPT.Team.NONE and buy_menu != null:
			if event_keycode(event) == KEY_1: buy_menu.select_team(MATCH_STATE_SCRIPT.Team.COUNTER_TERRORISTS); return
			if event_keycode(event) == KEY_2: buy_menu.select_team(MATCH_STATE_SCRIPT.Team.TERRORISTS); return
		if event_keycode(event) == KEY_F1:
			if _context.debug_camera_controller != null:
				_context.debug_camera_controller.toggle()
			return
		if not _is_debug_camera_active() and _is_player_alive() and weapons != null and state != null and state.team in [MATCH_STATE_SCRIPT.Team.TERRORISTS, MATCH_STATE_SCRIPT.Team.COUNTER_TERRORISTS] and (buy_menu == null or not buy_menu.visible_menu):
			if is_action_pressed(event, "cs_use", KEY_E):
				_submit_player_command(CS16PlayerCommand.Action.USE)
				return
			if is_action_pressed(event, "cs_drop", KEY_G):
				_submit_player_command(CS16PlayerCommand.Action.DROP)
				return
			if is_action_pressed(event, "cs_cycle_grenade", KEY_V):
				_submit_player_command(CS16PlayerCommand.Action.CYCLE_GRENADE)
				return
			if is_action_pressed(event, "cs_reload", KEY_R):
				_submit_player_command(CS16PlayerCommand.Action.RELOAD)
				return

	if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and not _is_debug_camera_active() and _is_player_alive() and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and weapons != null:
		var direction := 1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1
		if settings != null and settings.weapon_switch_mode == 1:
			if inventory != null: inventory.cycle_inventory_selection(direction)
		elif inventory != null:
			inventory.cycle_weapon_selection(direction)
		return
	if event is InputEventMouseButton and not event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_submit_player_command(CS16PlayerCommand.Action.PRIMARY_ATTACK_RELEASE)
	if event is InputEventMouseButton and event.pressed and not _is_debug_camera_active() and _is_player_alive() and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and weapons != null and state != null and state.team in [MATCH_STATE_SCRIPT.Team.TERRORISTS, MATCH_STATE_SCRIPT.Team.COUNTER_TERRORISTS]:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_submit_player_command(CS16PlayerCommand.Action.PRIMARY_ATTACK)
			return
		if event.button_index == MOUSE_BUTTON_RIGHT:
			_submit_player_command(CS16PlayerCommand.Action.SECONDARY_ATTACK)
			return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		process_mouse_motion((event as InputEventMouseMotion).relative)

func process_mouse_motion(mouse_delta: Vector2) -> void:
	if _context == null or _context.player == null or _context.player_camera == null: return
	if not _is_player_alive() and not _is_debug_camera_active():
		return
	var settings := _context.main_menu
	if settings != null and settings.get_mouse_filter_enabled(): _filtered_mouse_motion = _filtered_mouse_motion.lerp(mouse_delta, 0.5)
	else: _filtered_mouse_motion = mouse_delta
	var invert_y := -1.0 if settings != null and settings.get_invert_mouse() else 1.0
	if _is_debug_camera_active():
		_context.debug_camera_controller.rotate_camera(_filtered_mouse_motion, invert_y)
		return
	var sensitivity := settings.get_mouse_sensitivity() if settings != null else 0.0025
	var weapons := _context.weapon_controller
	if weapons != null and weapons.is_scope_enabled() and settings != null:
		sensitivity *= settings.get_zoom_sensitivity_ratio()
	var look_delta := Vector2(_filtered_mouse_motion.x * sensitivity, _filtered_mouse_motion.y * sensitivity * invert_y)
	_submit_player_command(CS16PlayerCommand.Action.LOOK, look_delta)

func get_filtered_mouse_motion() -> Vector2:
	return _filtered_mouse_motion

func set_filtered_mouse_motion(value: Vector2) -> void:
	_filtered_mouse_motion = value

func _is_player_alive() -> bool:
	if _context == null: return false
	if _context.player_team_controller != null: return _context.player_team_controller.is_player_alive()
	if _context.player == null: return false
	var damageable := _context.player.get_node_or_null("CS16Damageable") as CS16Damageable
	return damageable != null and damageable.is_alive

func _is_debug_camera_active() -> bool:
	return _context != null and _context.debug_camera_controller != null and _context.debug_camera_controller.active

func _hide_weapon_selection() -> void:
	if _context != null and _context.inventory_controller != null: _context.inventory_controller.hide_weapon_selection()

func _get_viewmodel() -> CS16ViewModel:
	return _context.player_camera.get_node_or_null("ViewModel") as CS16ViewModel if _context != null and _context.player_camera != null else null

func _submit_player_command(action: CS16PlayerCommand.Action, look_delta: Vector2 = Vector2.ZERO) -> bool:
	if _context == null or _context.command_processor == null:
		return false
	return _context.command_processor.submit(CS16PlayerCommand.new(action, look_delta))


func _refresh_nightvision() -> void:
	if _context != null and _context.nightvision_refresh.is_valid(): _context.nightvision_refresh.call()

func _mark_input_handled() -> void:
	if _context == null or _context.player == null: return
	var viewport := _context.player.get_viewport()
	if viewport != null: viewport.set_input_as_handled()
