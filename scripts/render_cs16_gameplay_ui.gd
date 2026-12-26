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
	var radar := buy_menu.get("radar") as Control
	if radar == null or not radar.visible:
		_fail("The live CT HUD did not show the de_dust2 radar.")
		return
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
