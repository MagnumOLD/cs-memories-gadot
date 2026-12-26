extends SceneTree
## End-to-end audit of menu-only startup, local match creation and disconnect cleanup.

const APP_SCENE := preload("res://scenes/main_menu.tscn")
const MATCH_STATE_SCRIPT := preload("res://scripts/cs16_match_state.gd")


func _initialize() -> void:
	call_deferred("_run_audit")


func _run_audit() -> void:
	var app := APP_SCENE.instantiate()
	root.add_child(app)
	await process_frame
	await process_frame
	var menu := app.get("menu") as CS16MainMenu
	if menu == null or not menu.is_menu_visible():
		_fail("Application did not start in the standalone main menu.")
		return
	if app.get("game_session") != null:
		_fail("Gameplay scene was loaded before the user selected NEW GAME.")
		return
	var exit_button := menu.find_child("ExitButton", true, false) as Button
	if exit_button == null or exit_button.text != "QUIT":
		_fail("Main menu does not expose QUIT.")
		return
	menu._on_start_pressed()
	var custom_values := {
		"starting_money": 8000,
		"max_money": 30000,
		"round_time": 90,
		"buy_time": 30,
		"round_win_reward": 4500,
		"rounds_to_win": 12,
		"max_rounds": 24,
	}
	for rule_key in custom_values:
		var rule_slider := menu.find_child("RuleSlider_%s" % rule_key, true, false) as HSlider
		if rule_slider == null:
			_fail("New Game is missing the slider for " + rule_key + ".")
			return
		rule_slider.value = float(custom_values[rule_key])
	menu._on_player_name_changed("RulesAudit")
	menu._start_custom_match()
	await process_frame
	await process_frame
	var game := app.get("game_session") as Node3D
	if game == null:
		_fail("START did not create a gameplay scene.")
		return
	var map_instance := game.get("map_instance") as Node3D
	var buy_menu := game.get("buy_menu") as CS16BuyMenu
	var match_state := game.get("match_state") as CS16MatchState
	if map_instance == null or not map_instance.is_inside_tree() or buy_menu == null or match_state == null:
		_fail("de_dust2, team selector or match state was not initialized.")
		return
	var match_state_rule_keys := {
		"round_time": "round_time_seconds",
		"buy_time": "buy_time_seconds",
	}
	for rule_key in custom_values:
		var state_key: String = str(match_state_rule_keys.get(rule_key, rule_key))
		var state_value: Variant = match_state.get(state_key)
		var expected_value: int = int(custom_values[rule_key])
		if state_value == null or int(state_value) != expected_value:
			_fail("New Game setting %s did not reach the live match state (expected %d, got %s)." % [rule_key, expected_value, str(state_value)])
			return
	if match_state.player_name != "RulesAudit" or match_state.money != 8000:
		_fail("Custom player name or starting money was not applied to the live match.")
		return
	if not map_instance.is_visible_in_tree():
		_fail("de_dust2 is hidden after START.")
		return
	var team_panel := buy_menu.get("team_panel") as Control
	if team_panel == null or not team_panel.visible:
		_fail("CT/T selection did not appear after START.")
		return
	var visible_meshes := 0
	for candidate in map_instance.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := candidate as MeshInstance3D
		if mesh_instance != null and mesh_instance.mesh != null and mesh_instance.is_visible_in_tree():
			visible_meshes += 1
	if visible_meshes == 0:
		_fail("Loaded de_dust2 has no visible map geometry.")
		return
	buy_menu.call("_select_team", MATCH_STATE_SCRIPT.Team.COUNTER_TERRORISTS)
	buy_menu.call("_select_model", "urban")
	await process_frame
	if match_state.team != MATCH_STATE_SCRIPT.Team.COUNTER_TERRORISTS or not match_state.round_active:
		_fail("Selecting CT did not start the first classic round.")
		return
	var player := game.get("player") as CharacterBody3D
	if player == null or not player.is_physics_processing():
		_fail("Player did not activate after CT selection.")
		return
	var camera := player.get_node_or_null("Camera3D") as Camera3D
	if camera == null or not camera.get_cull_mask_value(2) or not camera.get_cull_mask_value(3) or camera.get_cull_mask_value(4):
		_fail("First-person camera layer configuration is incorrect.")
		return

	# Verify that live mouse settings actually control first-person look, not just the Options values.
	var original_sensitivity := menu.mouse_sensitivity
	var original_invert := menu.invert_mouse
	var original_filter := menu.mouse_filter_enabled
	var original_yaw: float = player.rotation.y
	var original_pitch: float = float(player.pitch)
	menu._on_mouse_sensitivity_changed(0.004)
	menu._on_invert_mouse_toggled(false)
	menu._on_mouse_filter_toggled(false)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var mouse_motion := InputEventMouseMotion.new()
	mouse_motion.relative = Vector2(10.0, 10.0)
	game.call("_unhandled_input", mouse_motion)
	if absf(player.rotation.y - (original_yaw - 0.04)) > 0.0001 or absf(player.pitch - (original_pitch - 0.04)) > 0.0001:
		_fail("Mouse sensitivity setting did not change first-person yaw and pitch by the expected amount.")
		return
	player.rotation.y = original_yaw
	player.pitch = original_pitch
	menu._on_invert_mouse_toggled(true)
	game.call("_unhandled_input", mouse_motion)
	if absf(player.pitch - (original_pitch + 0.04)) > 0.0001:
		_fail("Invert mouse setting did not reverse vertical look in the live game.")
		return
	player.rotation.y = original_yaw
	player.pitch = original_pitch
	menu._on_invert_mouse_toggled(false)
	menu._on_mouse_filter_toggled(true)
	game.set("_filtered_mouse_motion", Vector2.ZERO)
	game.call("_unhandled_input", mouse_motion)
	if absf(player.rotation.y - (original_yaw - 0.02)) > 0.0001 or absf(player.pitch - (original_pitch - 0.02)) > 0.0001:
		_fail("Mouse filter setting did not smooth first-person look input.")
		return
	player.rotation.y = original_yaw
	player.pitch = original_pitch
	menu._on_mouse_sensitivity_changed(original_sensitivity)
	menu._on_invert_mouse_toggled(original_invert)
	menu._on_mouse_filter_toggled(original_filter)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	# Pause menu must reopen team selection and resume the tree before accepting a new team.
	menu.toggle_pause()
	if not menu.is_game_paused() or not root.get_tree().paused:
		_fail("Pause menu did not enter the paused state before changing teams.")
		return
	var change_team_button := menu.find_child("ChangeTeamButton", true, false) as Button
	if change_team_button == null:
		_fail("Pause menu is missing CHANGE TEAM.")
		return
	change_team_button.pressed.emit()
	if menu.is_game_paused() or root.get_tree().paused or not team_panel.visible:
		_fail("CHANGE TEAM did not resume the game and reopen CT/T selection.")
		return
	# Select a T model from the pause-menu team selector.
	if not team_panel.visible:
		_fail("The in-match team menu did not reopen.")
		return
	buy_menu.call("_select_team", MATCH_STATE_SCRIPT.Team.TERRORISTS)
	buy_menu.call("_select_model", "arctic")
	await process_frame
	var player_visual := player.get_node_or_null("CharacterVisual") as CS16PlayerVisual
	var weapon_controller := player.get_node_or_null("WeaponController") as CS16WeaponController
	if match_state.team != MATCH_STATE_SCRIPT.Team.TERRORISTS or player_visual == null or player_visual.model_name != "arctic":
		_fail("Selecting T/Arctic did not apply the requested original player model.")
		return
	if weapon_controller == null or weapon_controller.current_weapon != "glock18":
		_fail("T selection did not equip the original Glock-18 starting weapon.")
		return

	# The spectator option must leave the player hidden and hand camera control to the observer camera.
	buy_menu.show_team_selection()
	buy_menu.call("_select_spectator")
	await process_frame
	var observer_camera := game.get("preview_camera") as Camera3D
	if match_state.team != MATCH_STATE_SCRIPT.Team.SPECTATOR or player.visible or player.is_physics_processing():
		_fail("Spectator selection did not hide and freeze the player.")
		return
	if observer_camera == null or not observer_camera.current:
		_fail("Spectator selection did not activate the observer camera.")
		return

	menu.return_to_main_menu()
	await process_frame
	await process_frame
	if app.get("game_session") != null or not menu.is_menu_visible():
		_fail("DISCONNECT did not free gameplay and restore the main menu.")
		return
	print("CS16 match launch audit passed: menu-only startup, de_dust2 creation, CT round and full disconnect cleanup.")
	quit(0)


func _fail(message: String) -> void:
	push_error(message)
	paused = false
	quit(1)
