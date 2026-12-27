extends SceneTree
## Captures native menu pages at deterministic viewport sizes for visual review.

const MENU_SCRIPT := preload("res://scripts/cs16_main_menu.gd")
const OUTPUT_DIR := "res://cs16-main-menu-captures"
const CAPTURE_SIZE := Vector2i(1280, 720)

var _capture_viewport: SubViewport


func _initialize() -> void:
	call_deferred("_render")


func _render() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT_DIR))
	_capture_viewport = SubViewport.new()
	_capture_viewport.name = "MenuCaptureViewport"
	_capture_viewport.size = CAPTURE_SIZE
	_capture_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_capture_viewport.transparent_bg = false
	root.add_child(_capture_viewport)

	var menu := MENU_SCRIPT.new() as CS16MainMenu
	_capture_viewport.add_child(menu)
	for _frame in range(4):
		await process_frame
	_capture("main-1280x720", CAPTURE_SIZE)

	_capture_viewport.size = Vector2i(1920, 1080)
	for _frame in range(3):
		await process_frame
	_capture("main-1920x1080", Vector2i(1920, 1080))

	_capture_viewport.size = CAPTURE_SIZE
	for _frame in range(3):
		await process_frame
	menu.call("_on_start_pressed")
	for _frame in range(2):
		await process_frame
	_capture("new-game-server", CAPTURE_SIZE)
	var new_game_tabs := menu.get("_new_game_tabs") as TabContainer
	for tab_index in [1, 2]:
		new_game_tabs.current_tab = tab_index
		for _frame in range(2):
			await process_frame
		_capture("new-game-" + str(tab_index), CAPTURE_SIZE)

	menu.call("_back_to_main")
	menu.call("_open_settings_from_main")
	for _frame in range(2):
		await process_frame
	var options_tabs := menu.find_child("OptionsTabs", true, false) as TabContainer
	if options_tabs == null:
		_fail("Options tabs were not created for visual capture.")
		return
	var option_names := ["multiplayer", "keyboard", "mouse", "audio", "video", "advanced", "voice"]
	if options_tabs.get_tab_count() != option_names.size():
		_fail("Options tab capture labels do not match the actual tab count.")
		return
	for tab_index in range(options_tabs.get_tab_count()):
		options_tabs.current_tab = tab_index
		for _frame in range(2):
			await process_frame
		_capture("options-" + option_names[tab_index], CAPTURE_SIZE)

	print("CS16 main menu visual captures completed.")
	menu.queue_free()
	_capture_viewport.queue_free()
	await process_frame
	quit(0)


func _capture(label: String, expected_size: Vector2i) -> void:
	var image := _capture_viewport.get_texture().get_image()
	if image == null or image.is_empty():
		_fail("Main menu visual capture is empty: " + label)
		return
	if image.get_width() != expected_size.x or image.get_height() != expected_size.y:
		_fail("Main menu visual capture has wrong dimensions for %s: %d × %d." % [label, image.get_width(), image.get_height()])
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
