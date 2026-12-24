extends SceneTree
## End-to-end audit for the actual playable scene's main-menu-to-de_dust2 flow.

const GAME_SCENE := preload("res://scenes/de_dust2_preview.tscn")
const MATCH_STATE_SCRIPT := preload("res://scripts/cs16_match_state.gd")


func _initialize() -> void:
	call_deferred("_run_audit")


func _run_audit() -> void:
	var game := GAME_SCENE.instantiate()
	if game == null:
		_fail("Could not instantiate the playable de_dust2 scene.")
		return
	root.add_child(game)
	await process_frame
	await process_frame

	var map_instance := game.get("map_instance") as Node3D
	var menu := game.get("main_menu") as CS16MainMenu
	var buy_menu := game.get("buy_menu") as CS16BuyMenu
	var match_state := game.get("match_state") as CS16MatchState
	if map_instance == null or not is_instance_valid(map_instance) or not map_instance.is_inside_tree():
		_fail("The authored de_dust2 map was not loaded into the playable scene.")
		return
	if menu == null or buy_menu == null or match_state == null:
		_fail("The main menu, team-selection menu or match state was not initialized.")
		return

	var exit_button := menu.get_node_or_null("MenuBackdrop/MenuCenter/MainPanel/MainMenuContent/ExitButton") as Button
	if exit_button == null or exit_button.text != "ВЫХОД ИЗ ИГРЫ":
		_fail("The main menu does not expose its exit-game button.")
		return
	if buy_menu.get("team_panel").visible:
		_fail("Team selection should not appear before the player starts a match.")

	menu.call("_start_classic_match")
	await process_frame
	var team_panel := buy_menu.get("team_panel") as Control
	if menu.get("_backdrop").visible or team_panel == null or not team_panel.visible:
		_fail("Classic match selection did not reveal the CT/T team selector.")
		return
	if buy_menu.layer <= menu.layer:
		_fail("The CT/T selector is not layered above the main menu.")
		return
	if not map_instance.is_visible_in_tree():
		_fail("The authored de_dust2 map is hidden after selecting classic match.")
		return
	var visible_meshes := 0
	for candidate in map_instance.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := candidate as MeshInstance3D
		if mesh_instance != null and mesh_instance.mesh != null and mesh_instance.is_visible_in_tree():
			visible_meshes += 1
	if visible_meshes == 0:
		_fail("The loaded de_dust2 scene has no visible map mesh geometry; the game would show only the player viewmodel.")
		return

	buy_menu.call("_select_team", MATCH_STATE_SCRIPT.Team.COUNTER_TERRORISTS)
	await process_frame
	if match_state.team != MATCH_STATE_SCRIPT.Team.COUNTER_TERRORISTS or not match_state.round_active:
		_fail("Selecting CT did not start the first classic round.")
		return
	if not menu.game_started or team_panel.visible:
		_fail("The game did not leave the menu and enter the playable match.")
		return
	var player := game.get("player") as CharacterBody3D
	if player == null or not player.is_physics_processing():
		_fail("The player was not activated after CT selection.")
		return
	var player_camera := player.get_node_or_null("Camera3D") as Camera3D
	if player_camera == null:
		_fail("The player has no first-person camera.")
		return
	if not player_camera.get_cull_mask_value(2):
		_fail("The first-person camera culls the de_dust2 world geometry on visual layer 2.")
		return
	if not player_camera.get_cull_mask_value(3):
		_fail("The first-person camera does not render the weapon viewmodel on visual layer 3.")
		return
	if player_camera.get_cull_mask_value(4):
		_fail("The first-person camera renders the local third-person body on visual layer 4.")
		return

	print("CS16 match launch audit passed: exit button, loaded de_dust2, classic mode, CT selection and first round.")
	quit(0)


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
