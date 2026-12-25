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
	menu._start_classic_match()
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
