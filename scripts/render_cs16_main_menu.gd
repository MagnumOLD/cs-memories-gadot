extends SceneTree
## Captures the real native-Control menu pages at desktop resolutions for visual review.

const MENU_SCRIPT := preload("res://scripts/cs16_main_menu.gd")
const OUTPUT_DIR := "res://cs16-main-menu-captures"
const CAPTURE_SIZE := Vector2i(1280, 720)


func _initialize() -> void:
	call_deferred("_render")


func _render() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT_DIR))
	root.size = CAPTURE_SIZE
	var menu := MENU_SCRIPT.new() as CS16MainMenu
	root.add_child(menu)
	for _frame in range(4):
		await process_frame
	_capture("main-1280x720")

	root.size = Vector2i(1920, 1080)
	for _frame in range(2):
		await process_frame
	_capture("main-1920x1080")

	root.size = CAPTURE_SIZE
	for _frame in range(2):
		await process_frame
	menu.call("_on_start_pressed")
	for _frame in range(2):
		await process_frame
	_capture("new-game-server")
	var new_game_tabs := menu.get("_new_game_tabs") as TabContainer
	for tab_index in [1, 2]:
		new_game_tabs.current_tab = tab_index
		for _frame in range(2):
			await process_frame
		_capture("new-game-" + str(tab_index))

	menu.call("_back_to_main")
	menu.call("_open_settings_from_main")
	for _frame in range(2):
		await process_frame
	var options_tabs := menu.find_child("OptionsTabs", true, false) as TabContainer
	if options_tabs == null:
		_fail("Options tabs were not created for visual capture.")
		return
	var option_names := ["multiplayer", "keyboard", "mouse", "audio", "video", "voice"]
	for tab_index in range(options_tabs.get_tab_count()):
		options_tabs.current_tab = tab_index
		for _frame in range(2):
			await process_frame
		_capture("options-" + option_names[tab_index])

	print("CS16 main menu visual captures completed.")
	menu.queue_free()
	await process_frame
	quit(0)


func _capture(label: String) -> void:
	var image := root.get_texture().get_image()
	if image == null or image.is_empty():
		_fail("Main menu visual capture is empty: " + label)
		return
	var path := "%s/%s.png" % [OUTPUT_DIR, label]
	var error := image.save_png(ProjectSettings.globalize_path(path))
	if error != OK:
		_fail("Could not save main menu visual capture: " + path)
		return
	print("CS16_MENU_CAPTURE ", path)


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
