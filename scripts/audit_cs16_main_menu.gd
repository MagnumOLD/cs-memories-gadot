extends SceneTree
## Verifies the native main menu, pause flow, settings and key rebinding.

const MENU_SCRIPT := preload("res://scripts/cs16_main_menu.gd")


func _initialize() -> void:
	call_deferred("_run_audit")


func _run_audit() -> void:
	await process_frame
	var menu := MENU_SCRIPT.new() as CS16MainMenu
	if menu == null:
		_fail("Could not instantiate the CS16 main menu.")
		return
	root.add_child(menu)
	await process_frame
	if not menu.is_menu_visible():
		_fail("Main menu is not visible on startup.")
		return
	if menu.get_mouse_sensitivity() <= 0.0:
		_fail("Main menu did not load a positive mouse sensitivity.")
		return

	menu._open_settings_from_main()
	if not menu._settings_panel.visible:
		_fail("Settings screen did not open from the main menu.")
		return
	menu._on_sfx_volume_changed(0.42)
	var sfx_bus := AudioServer.get_bus_index("SFX")
	if sfx_bus < 0 or absf(db_to_linear(AudioServer.get_bus_volume_db(sfx_bus)) - 0.42) > 0.001:
		_fail("Separate SFX volume did not reach the native Godot audio bus.")
		return
	var audio_settings := ConfigFile.new()
	if audio_settings.load(menu.SETTINGS_PATH) != OK or absf(float(audio_settings.get_value("audio", "sfx_volume", -1.0)) - 0.42) > 0.001:
		_fail("Separate SFX volume was not persisted.")
		return
	menu._on_mouse_sensitivity_changed(0.0031)
	if absf(menu.get_mouse_sensitivity() - 0.0031) > 0.00001:
		_fail("Mouse sensitivity setting did not update.")
		return
	menu._close_settings()
	if not menu.is_menu_visible():
		_fail("Returning from main-menu settings did not restore the main menu.")
		return

	var original_key := menu._get_key_binding(&"cs_move_forward")
	menu._begin_rebind(&"cs_move_forward")
	var key_event := InputEventKey.new()
	key_event.pressed = true
	key_event.physical_keycode = KEY_I
	menu._input(key_event)
	if menu._get_key_binding(&"cs_move_forward") != KEY_I:
		_fail("Control rebinding did not apply the new physical key.")
		return
	var persisted_settings := ConfigFile.new()
	if persisted_settings.load(menu.SETTINGS_PATH) != OK or int(persisted_settings.get_value("controls", "cs_move_forward", -1)) != KEY_I:
		_fail("Rebound key was not persisted to the settings file.")
		return
	menu._set_key_binding(&"cs_move_forward", original_key)

	var start_request_count := [0]
	var emitted_rules := [{}]
	menu.start_requested.connect(func(rules: Dictionary) -> void:
		start_request_count[0] += 1
		emitted_rules[0] = rules.duplicate(true)
	)
	menu._on_start_pressed()
	if not menu._mode_panel.visible or not menu.is_menu_visible():
		_fail("Start Game did not open the match-mode selector.")
		return
	menu._open_custom_rules()
	if not menu._custom_panel.visible:
		_fail("Custom match rules screen did not open.")
		return
	menu._set_custom_rule(3200.0, "starting_money")
	menu._set_custom_rule(18000.0, "max_money")
	menu._set_custom_rule(90.0, "round_time")
	menu._start_custom_match()
	if start_request_count[0] != 1 or emitted_rules[0].get("mode") != "custom" or int(emitted_rules[0].get("starting_money", 0)) != 3200:
		_fail("Custom match did not emit its selected rule set.")
		return
	menu._back_to_main()
	menu._on_start_pressed()
	menu._start_classic_match()
	if start_request_count[0] != 2 or emitted_rules[0].get("mode") != "classic" or menu.is_menu_visible():
		_fail("Classic match selection did not close the selector and emit classic rules.")
		return
	menu.begin_match_setup()
	if menu._backdrop.visible or menu.is_menu_visible():
		_fail("Match setup did not dismiss the main-menu backdrop and panels.")
		return
	menu.mark_game_started()
	if menu.is_menu_visible():
		_fail("Main menu remained visible after starting the game.")
		return
	menu.toggle_pause()
	if not menu.is_game_paused() or not paused:
		_fail("Pause menu did not pause the Godot scene tree.")
		return
	if not menu._backdrop.visible or not menu._pause_panel.visible:
		_fail("Pause overlay is hidden behind the gameplay because its backdrop is not visible.")
		return
	var pause_main_menu_button := menu._pause_panel.find_child("PauseMainMenuButton", true, false) as Button
	var pause_exit_button := menu._pause_panel.find_child("PauseExitButton", true, false) as Button
	if pause_main_menu_button == null or pause_main_menu_button.text != "В ГЛАВНОЕ МЕНЮ":
		_fail("Pause menu has no working return-to-main-menu action.")
		return
	if pause_exit_button == null or pause_exit_button.text != "ВЫХОД ИЗ ИГРЫ":
		_fail("Pause menu has no exit-game action.")
		return
	menu._open_settings_from_pause()
	if not menu._settings_panel.visible:
		_fail("Settings screen did not open from pause.")
		return
	menu._close_settings()
	if not menu._pause_panel.visible or not paused:
		_fail("Returning from pause settings did not preserve paused state.")
		return
	var escape_event := InputEventKey.new()
	escape_event.pressed = true
	escape_event.physical_keycode = KEY_ESCAPE
	menu._input(escape_event)
	if menu.is_game_paused() or paused:
		_fail("Escape did not resume the paused scene tree.")
		return
	if menu._backdrop.visible:
		_fail("Pause backdrop remained visible after resuming gameplay.")
		return

	# Restore the project defaults after this isolated user:// settings audit.
	menu._on_mouse_sensitivity_changed(0.0025)
	menu._on_master_volume_changed(0.8)
	menu._on_sfx_volume_changed(1.0)
	menu._on_fullscreen_toggled(false)
	menu._on_vsync_toggled(true)
	menu.custom_rules = {
		"starting_money": 16000, "max_money": 16000, "round_time": 115,
		"buy_time": 15, "round_win_reward": 3250, "rounds_to_win": 16, "max_rounds": 30,
	}
	menu._save_settings()
	for action in menu.DEFAULT_KEYS:
		menu._set_key_binding(StringName(action), int(menu.DEFAULT_KEYS[action]))
	menu.queue_free()
	await process_frame
	print("CS16 main menu audit passed: startup, settings, persistent key rebinding, pause/resume and settings return flow.")
	quit(0)


func _fail(message: String) -> void:
	push_error(message)
	paused = false
	quit(1)
