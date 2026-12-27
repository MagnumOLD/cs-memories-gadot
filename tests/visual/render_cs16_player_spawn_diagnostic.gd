extends SceneTree
## Captures the real first-person view after the same classic-match/CT selection
## sequence used by the main menu. This checks what the player camera actually sees.

const APP_SCENE := preload("res://scenes/main_menu.tscn")
const MATCH_STATE_SCRIPT := preload("res://scripts/cs16_match_state.gd")
const CAPTURE_SIZE := Vector2i(1280, 720)


func _initialize() -> void:
	call_deferred("_render_player_spawn")


func _render_player_spawn() -> void:
	root.size = CAPTURE_SIZE
	var app := APP_SCENE.instantiate()
	if app == null:
		_fail("Could not instantiate the standalone application scene.")
		return
	root.add_child(app)
	for _frame in range(3):
		await process_frame

	var menu := app.get("menu") as CS16MainMenu
	if menu == null:
		_fail("The standalone main menu was not initialized.")
		return
	menu.call("_on_start_pressed")
	menu.call("_start_classic_match")
	for _frame in range(20):
		await process_frame

	var game := app.get("game_session") as Node3D
	if game == null:
		_fail("Create Server did not instantiate the de_dust2 game session.")
		return
	var buy_menu := game.get("buy_menu") as CS16BuyMenu
	var map_instance := game.get("map_instance") as Node3D
	var player := game.get("player") as CharacterBody3D
	if buy_menu == null or map_instance == null or player == null:
		_fail("The team selector, map or player was not initialized after START.")
		return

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
	var have_bounds := false
	var map_bounds := AABB()
	var layer_counts: Dictionary = {}
	for candidate in map_instance.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := candidate as MeshInstance3D
		if mesh_instance == null or mesh_instance.mesh == null or not mesh_instance.is_visible_in_tree():
			continue
		visible_meshes += 1
		var layer_mask := int(mesh_instance.layers)
		layer_counts[layer_mask] = int(layer_counts.get(layer_mask, 0)) + 1
		var world_bounds: AABB = mesh_instance.get_aabb() * mesh_instance.global_transform
		map_bounds = world_bounds if not have_bounds else map_bounds.merge(world_bounds)
		have_bounds = true
	if not camera.get_cull_mask_value(2) or not camera.get_cull_mask_value(3) or camera.get_cull_mask_value(4):
		_fail("First-person camera layer mask does not show map/viewmodel while hiding the local player model.")
		return
	print("CS16 CT spawn player position: ", player.global_position)
	print("CS16 CT spawn camera: position=", camera.global_position, " rotation=", camera.global_rotation, " cull_mask=", camera.cull_mask)
	print("CS16 CT spawn map meshes in scene: ", visible_meshes, " layer masks=", layer_counts)
	if have_bounds:
		print("CS16 de_dust2 world bounds: ", map_bounds, " contains player=", map_bounds.has_point(player.global_position))

	var original_player_rotation := player.rotation
	var original_player_pitch := float(player.get("pitch"))
	print("CS16 diagnostic original player rotation=", original_player_rotation, " pitch=", original_player_pitch, " camera=", camera.global_rotation, " current=", camera.current)
	for yaw_offset in [0.0, 90.0, 180.0, 270.0]:
		player.rotation.y = original_player_rotation.y + deg_to_rad(yaw_offset)
		camera.rotation.x = original_player_pitch
		camera.make_current()
		for _frame in range(8):
			await process_frame
		print("CS16 diagnostic yaw ", yaw_offset, " player=", player.rotation, " camera=", camera.global_rotation, " current=", camera.current)
		var frame_image := root.get_texture().get_image()
		_emit_capture("CT_SPAWN_YAW_" + str(int(yaw_offset)), frame_image)
	for pitch_offset in [-20.0, 20.0]:
		player.set("pitch", original_player_pitch + deg_to_rad(pitch_offset))
		camera.rotation.x = float(player.get("pitch"))
		camera.make_current()
		for _frame in range(8):
			await process_frame
		print("CS16 diagnostic pitch ", pitch_offset, " player pitch=", player.get("pitch"), " camera=", camera.global_rotation, " current=", camera.current)
		var frame_image := root.get_texture().get_image()
		var pitch_label := "PITCH_DOWN_20" if pitch_offset < 0.0 else "PITCH_UP_20"
		_emit_capture("CT_SPAWN_" + pitch_label, frame_image)
	player.rotation = original_player_rotation
	player.set("pitch", original_player_pitch)
	camera.rotation.x = original_player_pitch
	camera.make_current()
	for _frame in range(4):
		await process_frame
	print("CS16 CT first-person spawn capture completed.")
	app.queue_free()
	await process_frame

	# Capture the actual T spawn with its original Glock-18 starting weapon.
	var t_app := APP_SCENE.instantiate()
	if t_app == null:
		_fail("Could not instantiate a second application scene for T/Glock capture.")
		return
	root.add_child(t_app)
	for _frame in range(3):
		await process_frame
	var t_menu := t_app.get("menu") as CS16MainMenu
	if t_menu == null:
		_fail("T/Glock capture could not initialize the main menu.")
		return
	t_menu.call("_on_start_pressed")
	t_menu.call("_start_classic_match")
	for _frame in range(20):
		await process_frame
	var t_game := t_app.get("game_session") as Node3D
	if t_game == null:
		_fail("T/Glock capture could not create the classic match.")
		return
	var t_buy_menu := t_game.get("buy_menu") as CS16BuyMenu
	if t_buy_menu == null:
		_fail("T/Glock capture has no buy/team menu.")
		return
	t_buy_menu.call("_select_team", MATCH_STATE_SCRIPT.Team.TERRORISTS)
	for _frame in range(2):
		await process_frame
	t_buy_menu.call("_select_model", "terror")
	for _frame in range(30):
		await process_frame
	var t_player := t_game.get("player") as CharacterBody3D
	if t_player == null:
		_fail("T/Glock capture did not spawn a T player.")
		return
	var t_controller := t_player.get_node("WeaponController") as CS16WeaponController
	if t_controller == null or t_controller.current_weapon != "glock18":
		_fail("T spawn did not equip the original Glock-18 starting weapon.")
		return
	var t_camera := t_player.get_node_or_null("Camera3D") as Camera3D
	if t_camera == null:
		_fail("T/Glock capture has no first-person camera.")
		return
	t_camera.make_current()
	for _frame in range(8):
		await process_frame
	print("CS16 T spawn weapon capture: ", t_controller.current_weapon, " camera=", t_camera.global_rotation, " current=", t_camera.current)
	_emit_capture("T_SPAWN_GLOCK_YAW_0", root.get_texture().get_image())
	t_app.queue_free()
	await process_frame
	quit(0)


func _emit_capture(label: String, image: Image) -> void:
	var jpg := image.save_jpg_to_buffer(0.7)
	print("VISUAL_CAPTURE_" + label + "_BASE64_BEGIN")
	print(Marshalls.raw_to_base64(jpg))
	print("VISUAL_CAPTURE_" + label + "_BASE64_END")


func _fail(message: String) -> void:
	push_error("CS16 first-person spawn visual diagnostic failed: " + message)
	quit(1)
