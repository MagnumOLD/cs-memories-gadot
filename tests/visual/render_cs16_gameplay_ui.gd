extends SceneTree
## Captures the live de_dust2 HUD, radar, scoreboard, buy menu and radio overlay.

const PREVIEW_SCENE := preload("res://scenes/de_dust2_preview.tscn")
const MENU_SCRIPT := preload("res://scripts/cs16_main_menu.gd")
const MATCH_STATE_SCRIPT := preload("res://scripts/cs16_match_state.gd")
const OUTPUT_DIR := "res://cs16-gameplay-ui-captures"
const CAPTURE_SIZE := Vector2i(1280, 720)

var _capture_viewport: SubViewport


func _initialize() -> void:
	call_deferred("_render")


func _render() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT_DIR))
	_capture_viewport = SubViewport.new()
	_capture_viewport.name = "GameplayUICaptureViewport"
	_capture_viewport.size = CAPTURE_SIZE
	_capture_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_capture_viewport.transparent_bg = false
	_capture_viewport.own_world_3d = true
	root.add_child(_capture_viewport)

	var preview := PREVIEW_SCENE.instantiate()
	_capture_viewport.add_child(preview)
	var menu := MENU_SCRIPT.new() as CS16MainMenu
	_capture_viewport.add_child(menu)
	for _frame in range(5):
		await process_frame

	preview.call("configure_menu", menu)
	var rules: Dictionary = menu.custom_rules.duplicate(true)
	rules["mode"] = "classic"
	rules["map"] = "de_dust2"
	rules["player_name"] = menu.player_name
	preview.call("_on_start_requested", rules)
	for _frame in range(3):
		await process_frame

	var buy_menu := preview.get("buy_menu") as CS16BuyMenu
	if buy_menu == null or not buy_menu.get("team_panel").visible:
		_fail("The match did not open its CT/T selection before gameplay UI capture.")
		return
	buy_menu.call("_select_team", MATCH_STATE_SCRIPT.Team.COUNTER_TERRORISTS)
	buy_menu.call("_select_model", "urban")
	for _frame in range(8):
		await process_frame

	var match_state := preview.get("match_state") as CS16MatchState
	if match_state == null or match_state.team != MATCH_STATE_SCRIPT.Team.COUNTER_TERRORISTS:
		_fail("Could not start the CT match for gameplay UI capture.")
		return

	var radar := buy_menu.get("radar") as CS16Radar
	if radar == null or not radar.visible:
		_fail("The live CT HUD did not show the de_dust2 radar.")
		return
	for _frame in range(3):
		await process_frame
	if radar.map_root == null or radar.player != preview.get("player"):
		_fail("The radar is not configured with the live de_dust2 map and controlled player.")
		return
	if radar.map_bounds.size.x < 1.0 or radar.map_bounds.size.z < 1.0:
		_fail("The radar did not calculate valid horizontal bounds from de_dust2.")
		return
	var radar_viewport := radar.get("_subviewport") as SubViewport
	if radar_viewport == null:
		_fail("The radar top-down SubViewport is missing.")
		return
	var radar_image := radar_viewport.get_texture().get_image()
	if radar_image == null or radar_image.is_empty():
		_fail("The radar map capture is empty.")
		return
	var sampled_luminance: Array[float] = []
	for sample_y in range(0, radar_image.get_height(), 9):
		for sample_x in range(0, radar_image.get_width(), 9):
			var sample_color := radar_image.get_pixel(sample_x, sample_y)
			sampled_luminance.append(sample_color.get_luminance())
	sampled_luminance.sort()
	var luminance_spread: float = sampled_luminance.back() - sampled_luminance.front() if not sampled_luminance.is_empty() else 0.0
	var distinct_samples := 0
	var previous_luminance := -1.0
	for luminance in sampled_luminance:
		if previous_luminance < 0.0 or absf(luminance - previous_luminance) > 0.015:
			distinct_samples += 1
			previous_luminance = luminance
	if luminance_spread < 0.08 or distinct_samples < 8:
		_fail("The radar viewport rendered a blank or nearly uniform map instead of de_dust2 geometry.")
		return
	if radar.player_marker == null or not radar.player_marker.visible:
		_fail("The live player marker is missing from the radar.")
		return
	var expected_marker_position: Vector2 = radar.call("_world_to_radar", radar.player.global_position)
	if radar.player_marker.position.distance_to(expected_marker_position) > 0.1:
		_fail("The live player marker does not match the player's world position on the radar.")
		return
	var ally_test_position := radar.map_bounds.position + Vector3(radar.map_bounds.size.x * 0.34, 0.0, radar.map_bounds.size.z * 0.66)
	var ally_actor := CharacterBody3D.new()
	ally_actor.name = "RadarAllyAuditActor"
	ally_actor.add_to_group("cs16_players")
	ally_actor.add_to_group("cs16_team_ct")
	root.add_child(ally_actor)
	ally_actor.global_position = ally_test_position
	var enemy_actor := CharacterBody3D.new()
	enemy_actor.name = "RadarEnemyAuditActor"
	enemy_actor.add_to_group("cs16_players")
	enemy_actor.add_to_group("cs16_team_t")
	root.add_child(enemy_actor)
	enemy_actor.global_position = radar.map_bounds.position + Vector3(radar.map_bounds.size.x * 0.8, 0.0, radar.map_bounds.size.z * 0.2)
	radar.update_marker()
	var expected_ally_position: Vector2 = radar.call("_world_to_radar", ally_test_position)
	if radar.ally_markers.size() != 1 or not radar.ally_markers[0].visible or radar.ally_markers[0].position.distance_to(expected_ally_position) > 0.1:
		_fail("The radar did not show the allied player at the correct map position.")
		return
	ally_actor.queue_free()
	enemy_actor.queue_free()
	await process_frame
	radar.update_marker()
	if radar.ally_markers.size() != 1 or radar.ally_markers[0].visible:
		_fail("The radar kept an allied marker visible after its player left the match.")
		return
	if radar.bomb_marker == null or radar.bomb_marker.visible:
		_fail("The radar must hide the C4 marker while no bomb is carried, dropped, or planted.")
		return
	if radar.bomb_controller == null:
		_fail("The radar is not connected to the live C4 controller.")
		return
	radar.bomb_controller.has_bomb = true
	radar.bomb_controller.bomb_state = CS16BombController.BombState.CARRIED
	radar.bomb_controller.player = radar.player
	radar.update_marker()
	var expected_bomb_position: Vector2 = radar.call("_world_to_radar", radar.player.global_position)
	if not radar.bomb_marker.visible or radar.bomb_marker.position.distance_to(expected_bomb_position) > 0.1:
		_fail("The carried C4 marker is missing or does not follow its carrier.")
		return
	radar.bomb_controller.has_bomb = false
	var dropped_c4 := CS16WorldItem.new()
	dropped_c4.configure("c4")
	dropped_c4.load_visual_model = false
	root.add_child(dropped_c4)
	for _frame in range(2):
		await process_frame
	var dropped_test_position := radar.map_bounds.position + Vector3(radar.map_bounds.size.x * 0.28, 0.0, radar.map_bounds.size.z * 0.72)
	dropped_c4.global_position = dropped_test_position
	radar.bomb_controller.bomb_state = CS16BombController.BombState.DROPPED
	radar.update_marker()
	expected_bomb_position = radar.call("_world_to_radar", dropped_test_position)
	if not radar.bomb_marker.visible or radar.bomb_marker.position.distance_to(expected_bomb_position) > 0.1:
		_fail("The dropped C4 marker is missing or does not match the backpack position.")
		return
	dropped_c4.queue_free()
	var planted_test_position := radar.map_bounds.position + Vector3(radar.map_bounds.size.x * 0.62, 0.0, radar.map_bounds.size.z * 0.38)
	radar.bomb_controller.bomb_state = CS16BombController.BombState.PLANTED
	radar.bomb_controller.planted_position = planted_test_position
	radar.update_marker()
	expected_bomb_position = radar.call("_world_to_radar", planted_test_position)
	if not radar.bomb_marker.visible or radar.bomb_marker.position.distance_to(expected_bomb_position) > 0.1:
		_fail("The planted C4 marker is missing or does not match the planted world position.")
		return
	radar.bomb_controller.bomb_state = CS16BombController.BombState.NONE
	radar.update_marker()
	if radar.bomb_marker.visible:
		_fail("The C4 marker remained visible after the bomb state returned to NONE.")
		return
	# Start the round only after temporary radar test actors have been removed, so they cannot trigger elimination.
	if not match_state.round_active and not match_state.start_round():
		_fail("Could not start a live round for gameplay HUD capture.")
		return
	for _frame in range(3):
		await process_frame
	# Run the same HUD refresh callback used by the live CanvasLayer before taking a deterministic capture.
	buy_menu.call("_process", 0.016)
	var timer_panel := buy_menu.get("hud_top_panel") as Control
	var timer_digits := buy_menu.find_child("HUDTimerDigits", true, false) as HBoxContainer
	if not match_state.round_active or timer_panel == null or not timer_panel.visible or timer_digits == null or timer_digits.get_child_count() == 0:
		_fail("The live round timer did not render in the bottom-center CS16 HUD position. round_active=%s team=%s panel_visible=%s panel_rect=%s overlay=%s digits=%s value=%s" % [str(match_state.round_active), str(match_state.team), str(timer_panel.visible if timer_panel != null else false), str(timer_panel.get_global_rect() if timer_panel != null else Rect2()), str(buy_menu.get("gameplay_overlay_enabled")), str(timer_digits.get_child_count() if timer_digits != null else -1), str(timer_digits.get_meta("last_value", "") if timer_digits != null else "missing")])
		return
	print("CS16 HUD timer diagnostic: round_active=", match_state.round_active, " visible=", timer_panel.visible, " rect=", timer_panel.get_global_rect(), " digits=", timer_digits.get_child_count(), " value=", str(timer_digits.get_meta("last_value", "")))
	var money_panel := buy_menu.get("hud_money_panel") as Control
	var ammo_panel := buy_menu.get("hud_right_panel") as Control
	if money_panel == null or ammo_panel == null:
		_fail("The classic HUD money or ammo panel is missing.")
		return
	var money_rect := money_panel.get_global_rect()
	var ammo_rect := ammo_panel.get_global_rect()
	if money_rect.position.y >= ammo_rect.position.y or money_rect.end.y > ammo_rect.position.y:
		_fail("The money counter must sit directly above the ammo counter in the bottom-right HUD.")
		return
	if absf(money_rect.end.x - ammo_rect.end.x) > 1.0:
		_fail("The money counter and ammo counter must share the same right alignment.")
		return
	var money_icon := money_panel.get_node_or_null("HUDMoneyIcon") as TextureRect
	var money_digits := money_panel.get_node_or_null("HUDMoneyDigits") as HBoxContainer
	if money_icon == null or money_digits == null:
		_fail("The original dollar icon or money digits are missing from the HUD.")
		return
	print("CS16 HUD money diagnostic: rect=", money_rect, " ammo_rect=", ammo_rect)
	_capture("hud-radar")

	buy_menu.set_scoreboard_visible(true)
	for _frame in range(2):
		await process_frame
	var scoreboard := buy_menu.get("scoreboard") as Control
	if scoreboard == null or not scoreboard.visible:
		_fail("The classic scoreboard did not open for visual capture.")
		return
	_capture("scoreboard")
	buy_menu.set_scoreboard_visible(false)

	buy_menu.show_buy_menu()
	for _frame in range(2):
		await process_frame
	var buy_panel := buy_menu.get("buy_panel") as Control
	if buy_panel == null or not buy_panel.visible:
		_fail("The classic buy menu did not open for visual capture.")
		return
	_capture("buy-menu")
	buy_menu.call("_select_category", "pistols")
	for _frame in range(2):
		await process_frame
	_capture("buy-menu-pistols")
	buy_menu.hide_menu()

	var radio := preview.get("radio_controller") as CS16RadioController
	if radio == null:
		_fail("The live match did not create its radio controller.")
		return
	radio.open_menu(1)
	for _frame in range(2):
		await process_frame
	if not radio.is_menu_open():
		_fail("The radio overlay did not open for visual capture.")
		return
	_capture("radio-menu")

	print("CS16 gameplay UI visual captures completed.")
	preview.queue_free()
	menu.queue_free()
	_capture_viewport.queue_free()
	await process_frame
	quit(0)


func _capture(label: String) -> void:
	var image := _capture_viewport.get_texture().get_image()
	if image == null or image.is_empty() or image.get_width() != CAPTURE_SIZE.x or image.get_height() != CAPTURE_SIZE.y:
		_fail("Gameplay UI capture is empty or has unexpected dimensions: " + label)
		return
	var path := "%s/%s.png" % [OUTPUT_DIR, label]
	var error := image.save_png(ProjectSettings.globalize_path(path))
	if error != OK:
		_fail("Could not save gameplay UI capture: " + path)
		return
	print("CS16_GAMEPLAY_UI_CAPTURE ", path)


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
