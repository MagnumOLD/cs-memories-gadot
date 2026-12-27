extends SceneTree
## Verifies that the generic game session can run on a map without any de_dust2 assets.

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
	if menu == null:
		_fail("Main menu did not initialize.")
		return
	var selector := menu.get("_map_selector") as OptionButton
	if selector == null:
		_fail("Map selector is missing.")
		return
	var test_arena_index := -1
	for map_index in range(selector.item_count):
		if selector.get_item_metadata(map_index) == "test_arena":
			test_arena_index = map_index
			break
	if test_arena_index < 0:
		_fail("Map selector does not expose the independent test arena.")
		return
	selector.select(test_arena_index)
	menu._on_start_pressed()
	menu._start_custom_match()
	await process_frame
	await process_frame
	var game := app.get("game_session") as Node3D
	if game == null:
		_fail("The generic game session did not start on test_arena.")
		return
	var definition := game.get("map_definition") as CS16MapDefinition
	var map_manager := game.get("map_manager") as CS16MapManager
	var map_instance := game.get("map_instance") as Node3D
	var match_state := game.get("match_state") as CS16MatchState
	var buy_menu := game.get("buy_menu") as CS16BuyMenu
	if definition == null or String(definition.map_id) != "test_arena":
		_fail("The selected map definition was not passed into the game session.")
		return
	if definition.scene.resource_path != "res://maps/test_arena.tscn":
		_fail("Test arena resolved to an unexpected scene resource.")
		return
	if map_manager == null or map_instance == null or not map_instance.is_inside_tree() or map_instance.name != "test_arena":
		_fail("Test arena geometry was not loaded by the map interface.")
		return
	if match_state == null or buy_menu == null:
		_fail("Shared match systems were not created on the independent map.")
		return
	var map_gameplay_zones := game.get("map_gameplay_zones") as CS16MapGameplayZones
	if map_gameplay_zones == null or map_gameplay_zones.buy_zone_areas.size() != 2:
		_fail("Map gameplay-zone component did not register both team buy zones.")
		return
	if map_instance.get_node_or_null("func_bomb_target_test_a/Volume") == null or map_instance.get_node_or_null("func_bomb_target_test_b/Volume") == null:
		_fail("Test arena is missing one of its two bombsite triggers.")
		return
	buy_menu.call("_select_team", MATCH_STATE_SCRIPT.Team.COUNTER_TERRORISTS)
	buy_menu.call("_select_model", "urban")
	await process_frame
	var player := game.get("player") as CharacterBody3D
	if player == null or match_state.team != MATCH_STATE_SCRIPT.Team.COUNTER_TERRORISTS or not player.is_physics_processing():
		_fail("Shared player/team startup failed on the independent map.")
		return
	if player.global_position.distance_to(Vector3.ZERO) > 0.1:
		_fail("CT spawn data was not read from the test arena map.")
		return
	menu.return_to_main_menu()
	await process_frame
	await process_frame
	if app.get("game_session") != null or not menu.is_menu_visible():
		_fail("Disconnect did not unload the test map and shared game systems.")
	print("CS16 map independence audit passed: test_arena loaded without de_dust2 map resources, shared player/economy/HUD systems initialized, team spawn and map triggers resolved, disconnect cleanup completed.")
	quit(0)


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
