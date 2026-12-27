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
	var gamma_material := game.get("_gamma_material") as ShaderMaterial
	var gamma_rect := game.get("_gamma_rect") as ColorRect
	var gamma_layer := game.get("_gamma_layer") as CanvasLayer
	var hud_canvas := game.get("buy_menu") as CanvasLayer
	if gamma_layer == null or hud_canvas == null or gamma_layer.layer >= hud_canvas.layer:
		_fail("Gamma correction must render below the HUD canvas so it cannot recolor HUD elements.")
		return
	var original_gamma := menu.gamma
	menu._on_gamma_changed(1.35)
	await process_frame
	if gamma_material == null or gamma_rect == null or not is_equal_approx(float(gamma_material.get_shader_parameter("gamma_value")), 1.35) or not gamma_rect.visible:
		_fail("Video gamma did not reach the live 3D viewport while leaving HUD rendering separate.")
		return
	menu._on_gamma_changed(original_gamma)
	await process_frame
	if gamma_rect.visible == is_equal_approx(original_gamma, 1.0):
		_fail("Gamma overlay did not return to the saved setting.")
		return
	var game_viewport_container := app.get("_game_viewport_container") as SubViewportContainer
	var game_subviewport := app.get("_game_subviewport") as SubViewport
	if game_viewport_container == null or game_subviewport == null or game.get_parent() != game_subviewport or game_viewport_container.focus_mode != Control.FOCUS_ALL:
		_fail("The live match must run inside the focused aspect-correct SubViewport.")
		return
	menu._on_aspect_ratio_selected(1)
	await process_frame
	if absf(game_viewport_container.size.x / game_viewport_container.size.y - (4.0 / 3.0)) > 0.01 or game_subviewport.size.x * 3 != game_subviewport.size.y * 4:
		_fail("Selecting 4:3 did not produce a true 4:3 game viewport with correct letterboxing.")
		return
	menu._on_aspect_ratio_selected(0)
	await process_frame
	if absf(game_viewport_container.size.x / game_viewport_container.size.y - (16.0 / 9.0)) > 0.01 or game_subviewport.size.x * 9 != game_subviewport.size.y * 16:
		_fail("Selecting 16:9 did not restore a true widescreen game viewport.")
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
	var escape_key := InputEventKey.new()
	escape_key.physical_keycode = KEY_ESCAPE
	escape_key.pressed = true
	game.call("_unhandled_input", escape_key)
	await process_frame
	await process_frame
	if app.get("game_session") != null or not menu.is_menu_visible():
		_fail("ESC during initial CT/T selection must return to the standalone main menu and unload the unassigned match.")
		return

	# Start the same configured match again and continue the gameplay audit.
	var restart_rules: Dictionary = menu.custom_rules.duplicate(true)
	restart_rules["mode"] = "custom"
	restart_rules["map"] = "de_dust2"
	restart_rules["player_name"] = "RulesAudit"
	menu.start_requested.emit(restart_rules)
	await process_frame
	await process_frame
	game = app.get("game_session") as Node3D
	if game == null:
		_fail("The match could not be started again after cancelling initial team selection.")
		return
	map_instance = game.get("map_instance") as Node3D
	buy_menu = game.get("buy_menu") as CS16BuyMenu
	match_state = game.get("match_state") as CS16MatchState
	team_panel = buy_menu.get("team_panel") as Control if buy_menu != null else null
	if map_instance == null or buy_menu == null or match_state == null or team_panel == null or not team_panel.visible:
		_fail("Restarting after cancelling team selection did not restore de_dust2 and the CT/T selector.")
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
	var mouse_motion := InputEventMouseMotion.new()
	mouse_motion.relative = Vector2(10.0, 10.0)
	game.call("_process_mouse_motion", mouse_motion.relative)
	if absf(player.rotation.y - (original_yaw - 0.04)) > 0.0001 or absf(player.pitch - (original_pitch - 0.04)) > 0.0001:
		_fail("Mouse sensitivity setting did not change first-person yaw and pitch by the expected amount.")
		return
	player.rotation.y = original_yaw
	player.pitch = original_pitch
	menu._on_invert_mouse_toggled(true)
	game.call("_process_mouse_motion", mouse_motion.relative)
	if absf(player.pitch - (original_pitch + 0.04)) > 0.0001:
		_fail("Invert mouse setting did not reverse vertical look in the live game.")
		return
	player.rotation.y = original_yaw
	player.pitch = original_pitch
	menu._on_invert_mouse_toggled(false)
	menu._on_mouse_filter_toggled(true)
	game.set("_filtered_mouse_motion", Vector2.ZERO)
	game.call("_process_mouse_motion", mouse_motion.relative)
	if absf(player.rotation.y - (original_yaw - 0.02)) > 0.0001 or absf(player.pitch - (original_pitch - 0.02)) > 0.0001:
		_fail("Mouse filter setting did not smooth first-person look input.")
		return
	player.rotation.y = original_yaw
	player.pitch = original_pitch
	menu._on_mouse_sensitivity_changed(original_sensitivity)
	menu._on_invert_mouse_toggled(original_invert)
	menu._on_mouse_filter_toggled(original_filter)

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

	# Exercise every original CT and T model through the actual model-selection buttons.
	var model_list := buy_menu.get("model_list") as VBoxContainer
	var model_sets := [
		{"team": MATCH_STATE_SCRIPT.Team.COUNTER_TERRORISTS, "models": ["urban", "gsg9", "sas", "gign"]},
		{"team": MATCH_STATE_SCRIPT.Team.TERRORISTS, "models": ["terror", "leet", "arctic", "guerilla"]},
	]
	for model_set in model_sets:
		var expected_models: Array = model_set["models"]
		for model_index in range(expected_models.size()):
			buy_menu.call("_select_team", int(model_set["team"]))
			if model_list == null or model_list.get_child_count() != expected_models.size():
				_fail("Team model selector does not expose all four models for the selected side.")
				return
			var model_button := model_list.get_child(model_index) as Button
			if model_button == null:
				_fail("Team model selector contains a non-button entry.")
				return
			model_button.pressed.emit()
			await process_frame
			if player_visual == null or player_visual.model_name != str(expected_models[model_index]):
				_fail("Selecting %s did not apply the requested classic player model." % str(expected_models[model_index]))
				return
			var expected_team: int = int(model_set["team"])
			var expected_weapon := "usp" if expected_team == MATCH_STATE_SCRIPT.Team.COUNTER_TERRORISTS else "glock18"
			if match_state.team != expected_team or weapon_controller.current_weapon != expected_weapon:
				_fail("Model selection changed the team or starting weapon incorrectly.")
				return

	# Complete a real menu-started round through T planting C4 and CT defusing it.
	var bomb := game.get("bomb_controller") as CS16BombController
	var buy_system := game.get("buy_system") as CS16BuySystem
	var movement_state: Variant = player.get("state")
	var site_b := map_instance.get_node_or_null("func_bomb_target_16/Volume") as Area3D
	if bomb == null or buy_system == null or movement_state == null or site_b == null:
		_fail("Full match round is missing its C4, buy system, movement state or original B bombsite.")
		return
	if match_state.team != MATCH_STATE_SCRIPT.Team.TERRORISTS or not bomb.has_bomb:
		_fail("T round did not retain the assigned C4 after player model selection.")
		return
	# Verify that a left click without selecting a grenade does not consume one.
	var grenade_controller := game.get("grenade_controller") as CS16GrenadeController
	if grenade_controller == null or not grenade_controller.add_grenade("hegrenade"):
		_fail("Could not prepare a live HE grenade selection test.")
		return
	var grenade_count_before := grenade_controller.get_grenade_count("hegrenade")
	game.call("_handle_primary_attack")
	if grenade_controller.get_grenade_count("hegrenade") != grenade_count_before or grenade_controller.has_selected_grenade():
		_fail("Primary attack used an unselected grenade instead of requiring an inventory selection.")
		return
	var weapon_controller_for_grenade := player.get_node("WeaponController") as CS16WeaponController
	weapon_controller_for_grenade.set_primary_attack_held(false)
	var grenade_slot_key := InputEventKey.new()
	grenade_slot_key.physical_keycode = KEY_4
	grenade_slot_key.pressed = true
	game.call("_unhandled_input", grenade_slot_key)
	var grenade_slot_candidates: Array = game.get("weapon_selection_candidates")
	if grenade_controller.has_selected_grenade() or grenade_slot_candidates.size() != 1 or grenade_slot_candidates[0] != "grenade:hegrenade":
		_fail("Default hud_fastswitch=0 did not open the owned grenade selection menu in slot 4.")
		return
	game.call("_unhandled_input", grenade_slot_key)
	if grenade_controller.has_selected_grenade() or (game.get("weapon_selection_candidates") as Array) != ["grenade:hegrenade"]:
		_fail("Repeating slot 4 must cycle within the GoldSrc grenade slot, not confirm the item.")
		return
	game.call("_handle_primary_attack")
	if not grenade_controller.has_selected_grenade():
		_fail("Primary attack did not confirm the highlighted grenade selection.")
		return
	game.call("_handle_primary_attack")
	# The original v_hegrenade model plays pullpin before the throw event releases the projectile.
	await create_timer(1.2).timeout
	if grenade_controller.get_grenade_count("hegrenade") != grenade_count_before - 1:
		_fail("Selected grenade was not thrown through the live primary-attack handler.")
		return
	if not bomb.select_bomb():
		_fail("T player could not select the carried C4 after throwing a grenade.")
		return
	var site_b_shape := site_b.get_node("ConvexShape_0") as CollisionShape3D
	var site_b_local_bounds := site_b_shape.shape.get_debug_mesh().get_aabb()
	var site_b_trigger_center := site_b_local_bounds.get_center()
	var site_b_floor_position := site_b_shape.global_transform * Vector3(site_b_trigger_center.x, site_b_local_bounds.position.y + 0.9, site_b_trigger_center.z)
	player.global_position = site_b_floor_position
	# Wait for the real Area3D overlap rather than manually emitting body_entered.
	for _frame in range(3):
		await physics_frame
	# The audit teleports the player; restore the known grounded state before testing the plant action.
	movement_state.on_floor = true
	if not site_b.get_overlapping_bodies().has(player) or bomb.current_bomb_site != "B":
		var shape_diagnostics: Array[String] = []
		for shape_node in site_b.find_children("*", "CollisionShape3D", true, false):
			var collision_shape := shape_node as CollisionShape3D
			shape_diagnostics.append("%s pos=%s disabled=%s shape=%s" % [str(collision_shape.get_path()), str(collision_shape.global_position), str(collision_shape.disabled), str(collision_shape.shape)])
		_fail("T player did not enter the original B bombsite trigger through real physics overlap. player=%s layer=%d mask=%d area=%s layer=%d mask=%d monitoring=%s overlaps=%s shapes=%s" % [str(player.global_position), player.collision_layer, player.collision_mask, str(site_b.global_position), site_b.collision_layer, site_b.collision_mask, str(site_b.monitoring), str(site_b.get_overlapping_bodies().map(func(body): return body.name)), str(shape_diagnostics)])
		return
	if not bomb.begin_plant():
		_fail("T player could not begin planting C4 at the original B bombsite.")
		return
	bomb._complete_plant()
	if bomb.bomb_state != CS16BombController.BombState.PLANTED:
		_fail("T player did not complete C4 planting during the live match.")
		return
	var planted_position: Vector3 = bomb.planted_position
	buy_menu.call("_select_team", MATCH_STATE_SCRIPT.Team.COUNTER_TERRORISTS)
	buy_menu.call("_select_model", "urban")
	await process_frame
	player.global_position = planted_position
	buy_system.defuse_kit_owned = true
	if match_state.team != MATCH_STATE_SCRIPT.Team.COUNTER_TERRORISTS or not bomb.try_interact():
		_fail("CT player could not begin defusing the planted C4.")
		return
	bomb._defuse_started_at_msec = Time.get_ticks_msec() - int(CS16BombController.DEFUSE_WITH_KIT_SECONDS * 1000.0)
	bomb._process(0.0)
	if bomb.bomb_state != CS16BombController.BombState.DEFUSED or match_state.round_active or match_state.round_winner != MATCH_STATE_SCRIPT.Team.COUNTER_TERRORISTS:
		_fail("Successful CT defuse did not complete the live match round.")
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
