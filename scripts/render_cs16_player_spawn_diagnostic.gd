extends SceneTree
## Captures the real first-person view after the same classic-match/CT selection
## sequence used by the main menu. This checks what the player camera actually sees.

const GAME_SCENE := preload("res://scenes/de_dust2_preview.tscn")
const MATCH_STATE_SCRIPT := preload("res://scripts/cs16_match_state.gd")
const CAPTURE_SIZE := Vector2i(1280, 720)


func _initialize() -> void:
	call_deferred("_render_player_spawn")


func _render_player_spawn() -> void:
	root.size = CAPTURE_SIZE
	var game := GAME_SCENE.instantiate()
	if game == null:
		_fail("Could not instantiate the playable de_dust2 scene.")
		return
	root.add_child(game)
	for _frame in range(20):
		await process_frame

	var menu := game.get("main_menu") as CS16MainMenu
	var buy_menu := game.get("buy_menu") as CS16BuyMenu
	var map_instance := game.get("map_instance") as Node3D
	var player := game.get("player") as CharacterBody3D
	if menu == null or buy_menu == null or map_instance == null or player == null:
		_fail("The main menu, team selector, map or player was not initialized.")
		return

	menu.call("_start_classic_match")
	await process_frame
	buy_menu.call("_select_team", MATCH_STATE_SCRIPT.Team.COUNTER_TERRORISTS)
	for _frame in range(30):
		await process_frame

	var camera := player.get_node_or_null("Camera3D") as Camera3D
	if camera == null:
		_fail("The player has no first-person camera.")
		return
	camera.make_current()
	for _frame in range(8):
		await process_frame

	var image := root.get_texture().get_image()
	if image == null or image.is_empty():
		_fail("The first-person viewport capture is empty.")
		return

	var visible_meshes := 0
	for candidate in map_instance.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := candidate as MeshInstance3D
		if mesh_instance != null and mesh_instance.mesh != null and mesh_instance.is_visible_in_tree():
			visible_meshes += 1
	print("CS16 CT spawn camera: position=", camera.global_position, " rotation=", camera.global_rotation)
	print("CS16 CT spawn map meshes in scene: ", visible_meshes)
	_emit_capture("CT_SPAWN", image)
	print("CS16 CT first-person spawn capture completed.")
	quit(0)


func _emit_capture(label: String, image: Image) -> void:
	var jpg := image.save_jpg_to_buffer(0.7)
	print("VISUAL_CAPTURE_" + label + "_BASE64_BEGIN")
	print(Marshalls.raw_to_base64(jpg))
	print("VISUAL_CAPTURE_" + label + "_BASE64_END")


func _fail(message: String) -> void:
	push_error("CS16 first-person spawn visual diagnostic failed: " + message)
	quit(1)
