extends SceneTree
## Verifies the standalone CS 1.6-style menu, options, pause and disconnect flow.

const MENU_SCRIPT := preload("res://scripts/cs16_main_menu.gd")
const PREVIEW_INPUT_SCRIPT := preload("res://scripts/map_preview.gd")
const RADIO_CONTROLLER_SCRIPT := preload("res://scripts/cs16_radio_controller.gd")
const BOOTSTRAP_SCRIPT := preload("res://scripts/cs16_bootstrap.gd")


func _initialize() -> void:
	call_deferred("_run_audit")


func _run_audit() -> void:
	await process_frame
	var menu := MENU_SCRIPT.new() as CS16MainMenu
	root.add_child(menu)
	await process_frame
	var original_settings := {
		"crosshair_color_index": menu.crosshair_color_index,
		"crosshair_size_index": menu.crosshair_size_index,
		"crosshair_translucent": menu.crosshair_translucent,
		"crosshair_dynamic": menu.crosshair_dynamic,
		"fast_weapon_switch": menu.fast_weapon_switch,
		"auto_weapon_switch": menu.auto_weapon_switch,
		"radar_solid": menu.radar_solid,
		"hud_enabled": menu.hud_enabled,
		"show_fps": menu.show_fps,
		"sfx_volume": menu.sfx_volume,
		"voice_volume": menu.voice_volume,
		"master_volume": menu.master_volume,
		"invert_mouse": menu.invert_mouse,
		"mouse_filter_enabled": menu.mouse_filter_enabled,
		"fullscreen": menu.fullscreen,
		"vsync_enabled": menu.vsync_enabled,
		"max_fps": menu.max_fps,
		"resolution": menu.resolution,
		"aspect_ratio": menu.aspect_ratio,
		"brightness": menu.brightness,
		"gamma": menu.gamma,
		"mouse_sensitivity": menu.mouse_sensitivity,
	# Seed the persisted baseline explicitly so the disabled-control check also
	# works on a clean CI profile with no pre-existing graphics config file.
	menu._config.set_value("graphics", "max_fps", int(original_settings["max_fps"]))
		"zoom_sensitivity_ratio": menu.zoom_sensitivity_ratio,
		"player_name": menu.player_name,
		"forward_key": int(menu.call("_get_key_binding", &"cs_move_forward")),
		"jump_key": int(menu.call("_get_key_binding", &"cs_jump")),
	}
	if not menu.is_menu_visible():
		_fail("Dedicated main menu is not visible at startup.")
		return
	if menu.find_child("StartButton", true, false) == null:
		_fail("Main menu is missing NEW GAME.")
		return
	var backdrop := menu.get("_backdrop") as ColorRect
	if backdrop == null or not (backdrop.material is ShaderMaterial) or (backdrop.material as ShaderMaterial).shader == null:
		_fail("Main menu is missing its lightweight procedural background composition.")
		return
	var main_panel := menu.find_child("MainPanel", true, false) as PanelContainer
	var main_content := menu.find_child("MainMenuContent", true, false) as VBoxContainer
	if main_panel == null or main_content == null or main_panel.anchor_left != 0.0 or main_panel.anchor_bottom != 1.0:
		_fail("Main menu entries are not anchored to the original lower-left layout.")
		return
	var original_viewport_size := root.size
	for viewport_size in [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1440)]:
		root.size = viewport_size
		await process_frame
		var menu_rect := main_panel.get_global_rect()
		if absf(menu_rect.position.x - 28.0) > 1.0 or absf(menu_rect.position.y - (float(viewport_size.y) - 322.0)) > 1.0 or menu_rect.end.x > float(viewport_size.x) or menu_rect.end.y > float(viewport_size.y):
			_fail("Main menu lower-left anchoring or safe bounds failed at %d × %d." % [viewport_size.x, viewport_size.y])
			return
	root.size = original_viewport_size
	await process_frame
	if main_content.get_child_count() < 6:
		_fail("Main menu is missing its three entries or Counter-Strike logo.")
		return
	var expected_main_entries := ["NEW GAME", "OPTIONS", "QUIT"]
	for entry_index in range(expected_main_entries.size()):
		var entry := main_content.get_child(entry_index) as Button
		if entry == null or entry.text != expected_main_entries[entry_index] or entry.alignment != HORIZONTAL_ALIGNMENT_LEFT:
			_fail("Main menu entry order or left alignment differs from the approved CS16 layout.")
			return
	var first_menu_button := main_content.get_child(0) as Button
	var normal_style := first_menu_button.get_theme_stylebox("normal") as StyleBoxFlat
	var hover_style := first_menu_button.get_theme_stylebox("hover") as StyleBoxFlat
	var pressed_style := first_menu_button.get_theme_stylebox("pressed") as StyleBoxFlat
	var focus_style := first_menu_button.get_theme_stylebox("focus") as StyleBoxFlat
	if normal_style == null or hover_style == null or pressed_style == null or focus_style == null:
		_fail("Main menu buttons must define normal, hover, pressed and focus visual states.")
		return
	if normal_style.bg_color == hover_style.bg_color:
		_fail("Main menu hover state must visibly differ from its normal state.")
		return
	for child in main_content.get_children():
		if child is Button and (child as Button).text.to_lower().contains("find"):
			_fail("Find Servers must remain absent until server browsing is implemented.")
			return
	if main_content.get_child(3).name != "MainMenuLogo":
		_fail("Counter-Strike logo text must follow the main menu entries.")
		return
	var options_tabs := menu.find_child("OptionsTabs", true, false) as TabContainer
	if options_tabs == null or options_tabs.get_tab_count() != 7:
		_fail("Options must expose the original CS16 settings tabs plus Advanced.")
		return
	var graphics_page := options_tabs.get_child(4).get_child(0) as VBoxContainer
	var brightness_slider: HSlider
	for row in graphics_page.get_children():
		if row is HBoxContainer and row.get_child_count() >= 2:
			var row_label := row.get_child(0) as Label
			var row_slider := row.get_child(1) as HSlider
			if row_label != null and row_label.text == "Яркость":
				brightness_slider = row_slider
				break
	if brightness_slider == null or absf(brightness_slider.min_value - 0.6) > 0.001 or absf(brightness_slider.max_value - 1.6) > 0.001:
		_fail("Video Options must expose the persistent CS-style brightness slider.")
		return
	var max_fps_spin_box := menu.find_child("MaxFpsSpinBox", true, false) as SpinBox
	if max_fps_spin_box == null or max_fps_spin_box.min_value != 0.0 or max_fps_spin_box.max_value != 2147483647.0 or max_fps_spin_box.value != float(original_settings["max_fps"]) or max_fps_spin_box.editable:
		_fail("Manual FPS limit must allow an arbitrary non-negative integer and stay disabled while V-Sync is enabled.")
		return
	menu._options_controller._on_max_fps_changed(165.0)
	if menu.max_fps != int(original_settings["max_fps"]) or Engine.max_fps != 0 or int(menu.get("_config").get_value("graphics", "max_fps", -1)) != int(original_settings["max_fps"]):
		_fail("The disabled manual FPS control accepted a change while V-Sync was enabled.")
		return
	menu._on_vsync_toggled(false)
	if not max_fps_spin_box.editable or Engine.max_fps != int(original_settings["max_fps"]):
		_fail("Disabling V-Sync did not activate the previously saved manual FPS limit.")
		return
	menu._options_controller._on_max_fps_changed(165.0)
	if menu.max_fps != 165 or Engine.max_fps != 165 or int(menu.get("_config").get_value("graphics", "max_fps", -1)) != 165:
		_fail("Manual FPS limit did not apply and persist while V-Sync was disabled.")
		return
	menu._options_controller._on_max_fps_changed(0.0)
	if Engine.max_fps != 0:
		_fail("A zero manual FPS limit must mean unlimited FPS.")
		return
	menu._options_controller._on_max_fps_changed(165.0)
	menu._on_vsync_toggled(true)
	if max_fps_spin_box.editable or Engine.max_fps != 0 or menu.max_fps != 165:
		_fail("Enabling V-Sync did not disable manual limiting while preserving its selected value.")
		return
	menu._on_vsync_toggled(false)
	if not max_fps_spin_box.editable or Engine.max_fps != 165:
		_fail("Disabling V-Sync again did not restore the previously selected manual FPS limit.")
		return
	var expected_tabs := ["Multiplayer", "Keyboard", "Mouse", "Audio", "Video", "Advanced", "Voice"]
	for tab_index in range(expected_tabs.size()):
		if options_tabs.get_child(tab_index).name != expected_tabs[tab_index]:
			_fail("Options tab order differs from the expected CS16 settings layout.")
			return
	if menu.get("_mode_panel") == null:
		_fail("Create Server panel was not built.")
		return
	var new_game_tabs := menu.find_child("NewGameTabs", true, false) as TabContainer
	if new_game_tabs == null or new_game_tabs.get_tab_count() != 3:
		_fail("New Game must expose Server, Game and CPU Player Options tabs.")
		return
	var expected_new_game_tabs := ["Server", "Game", "CPU Player Options"]
	for tab_index in range(expected_new_game_tabs.size()):
		if new_game_tabs.get_child(tab_index).name != expected_new_game_tabs[tab_index]:
			_fail("New Game tab order differs from the original CS16 Create Server layout.")
			return
	if new_game_tabs.get_child(1).find_child("RuleSlider_starting_money", true, false) == null:
		_fail("Game tab is missing its functional match-rule sliders.")
		return
	var expected_rule_ranges := {
		"starting_money": Vector3(800, 16000, 800),
		"max_money": Vector3(16000, 65000, 1000),
		"round_time": Vector3(30, 180, 15),
		"buy_time": Vector3(5, 60, 5),
		"round_win_reward": Vector3(1000, 5000, 250),
		"rounds_to_win": Vector3(1, 16, 1),
		"max_rounds": Vector3(1, 30, 1),
	}
	for rule_key in expected_rule_ranges:
		var rule_slider := new_game_tabs.get_child(1).find_child("RuleSlider_%s" % rule_key, true, false) as HSlider
		var expected_range: Vector3 = expected_rule_ranges[rule_key]
		if rule_slider == null or rule_slider.min_value != expected_range.x or rule_slider.max_value != expected_range.y or rule_slider.step != expected_range.z:
			_fail("Game tab is missing a correctly configured slider for " + rule_key + ".")
			return
	var map_selector := menu.get("_map_selector") as OptionButton
	if map_selector == null or map_selector.item_count < 1:
		_fail("New Game must expose at least one available map.")
		return
	var has_dust2 := false
	var has_test_arena := false
	for map_index in range(map_selector.item_count):
		has_dust2 = has_dust2 or map_selector.get_item_metadata(map_index) == "de_dust2"
		has_test_arena = has_test_arena or map_selector.get_item_metadata(map_index) == "test_arena"
	if not has_test_arena or (ResourceLoader.exists("res://data/maps/de_dust2.tres") and not has_dust2):
		_fail("New Game must list each available map and include the independent test arena.")
		return
	var cpu_page := new_game_tabs.get_child(2)
	var cpu_text := ""
	for child in cpu_page.find_children("*", "Label", true, false):
		cpu_text += (child as Label).text + " "
	if cpu_text.is_empty() or not cpu_text.contains("Боты пока не реализованы"):
		_fail("CPU Player Options must clearly disclose that bot setup is not implemented rather than imply fake bot support.")
		return
	menu._open_settings_from_main()
	if not menu.get("_settings_panel").visible:
		_fail("Options did not open.")
		return
	var crosshair_color_selector := menu.find_child("CrosshairColorSelector", true, false) as OptionButton
	var crosshair_size_selector := menu.find_child("CrosshairSizeSelector", true, false) as OptionButton
	var crosshair_translucent_toggle := menu.find_child("CrosshairTranslucentToggle", true, false) as CheckButton
	var crosshair_dynamic_toggle := menu.find_child("CrosshairDynamicToggle", true, false) as CheckButton
	if crosshair_color_selector == null or crosshair_color_selector.item_count != 5 or crosshair_size_selector == null or crosshair_size_selector.item_count != 4 or crosshair_translucent_toggle == null or crosshair_dynamic_toggle == null:
		_fail("Multiplayer Options is missing the original CS16 crosshair color, size, translucency and dynamic controls.")
		return
	var crosshair_changes: Array[Dictionary] = []
	menu.crosshair_settings_changed.connect(func(color: Color, size_scale: float, translucent: bool, dynamic: bool) -> void:
		crosshair_changes.append({"color": color, "size_scale": size_scale, "translucent": translucent, "dynamic": dynamic})
	)
	menu._on_crosshair_color_selected(1)
	menu._on_crosshair_size_selected(3)
	menu._on_crosshair_translucent_toggled(false)
	menu._on_crosshair_dynamic_toggled(false)
	var crosshair_settings: Dictionary = menu.get_crosshair_settings()
	var audit_viewport_size := menu.get_viewport().get_visible_rect().size
	var audit_aspect := 4.0 / 3.0 if menu.aspect_ratio == "4:3" else 16.0 / 9.0
	var expected_large_crosshair_scale := minf(audit_viewport_size.x, audit_viewport_size.y * audit_aspect) / 640.0
	if crosshair_settings.get("color") != Color(250.0 / 255.0, 50.0 / 255.0, 50.0 / 255.0) or absf(float(crosshair_settings.get("size_scale", 0.0)) - expected_large_crosshair_scale) > 0.001 or bool(crosshair_settings.get("translucent", true)) or bool(crosshair_settings.get("dynamic", true)):
		_fail("Multiplayer crosshair options did not apply their original CS16 appearance.")
		return
	if crosshair_changes.size() != 4 or int(menu.get("_config").get_value("multiplayer", "crosshair_color_index", -1)) != 1 or int(menu.get("_config").get_value("multiplayer", "crosshair_size_index", -1)) != 3 or bool(menu.get("_config").get_value("multiplayer", "crosshair_translucent", true)) or bool(menu.get("_config").get_value("multiplayer", "crosshair_dynamic", true)):
		_fail("Crosshair appearance changes did not emit and persist all four settings.")
		return
	menu._on_crosshair_color_selected(0)
	menu._on_crosshair_size_selected(2)
	menu._on_crosshair_translucent_toggled(true)
	menu._on_crosshair_dynamic_toggled(true)
	menu._on_crosshair_size_selected(0)
	var auto_viewport_size := menu.get_viewport().get_visible_rect().size
	var auto_aspect := 4.0 / 3.0 if menu.aspect_ratio == "4:3" else 16.0 / 9.0
	var auto_width := minf(auto_viewport_size.x, auto_viewport_size.y * auto_aspect)
	var auto_base := 640.0 if auto_width >= 1024.0 else (800.0 if auto_width >= 800.0 else 1024.0)
	var auto_crosshair_settings: Dictionary = menu.get_crosshair_settings()
	if absf(float(auto_crosshair_settings.get("size_scale", 0.0)) - auto_width / auto_base) > 0.001:
		_fail("Auto crosshair size did not follow the original GoldSrc resolution thresholds.")
		return
	menu._on_crosshair_size_selected(2)
	var advanced_tab := options_tabs.get_child(5).get_child(0) as VBoxContainer
	var fast_switch_selector := menu.find_child("FastWeaponSwitchMode", true, false) as OptionButton
	var auto_switch_toggle := menu.find_child("AutoWeaponSwitchToggle", true, false) as CheckButton
	var radar_solid_toggle := menu.find_child("RadarSolidToggle", true, false) as CheckButton
	var hud_enabled_toggle := menu.find_child("HudEnabledToggle", true, false) as CheckButton
	if advanced_tab == null or fast_switch_selector == null or fast_switch_selector.item_count != 3 or auto_switch_toggle == null or radar_solid_toggle == null or hud_enabled_toggle == null:
		_fail("Advanced Options is missing the three GoldSrc hud_fastswitch modes or another functional gameplay setting.")
		return
	var original_weapon_switch_mode := int(menu.weapon_switch_mode)
	menu._on_weapon_switch_mode_selected(2)
	if menu.weapon_switch_mode != 2 or menu.fast_weapon_switch or int(menu.get("_config").get_value("advanced", "weapon_switch_mode", -1)) != 2:
		_fail("hud_fastswitch 2 must save wheel confirmation while retaining fast numeric-key switching.")
		return
	menu._on_weapon_switch_mode_selected(1)
	if menu.weapon_switch_mode != 1 or not menu.fast_weapon_switch or int(menu.get("_config").get_value("advanced", "weapon_switch_mode", -1)) != 1:
		_fail("hud_fastswitch 1 must save immediate switching for the wheel.")
		return
	var gameplay_option_changes: Array[Array] = []
	menu.gameplay_options_changed.connect(func(fast_switch: bool, auto_switch: bool, radar_solid: bool, hud_enabled: bool) -> void:
		gameplay_option_changes.append([fast_switch, auto_switch, radar_solid, hud_enabled])
	)
	var gamma_changes: Array[float] = []
	menu.gamma_changed.connect(func(value: float) -> void:
		gamma_changes.append(value)
	)
	menu._on_gamma_changed(1.35)
	if not is_equal_approx(menu.gamma, 1.35) or not is_equal_approx(float(menu.get("_config").get_value("graphics", "gamma", 0.0)), 1.35) or gamma_changes != [1.35]:
		_fail("Video gamma did not update, emit and persist its selected value.")
		return
	menu._on_gamma_changed(float(original_settings["gamma"]))
	gameplay_option_changes.clear()
	menu._on_weapon_switch_mode_selected(0)
	menu._on_auto_weapon_switch_toggled(not bool(original_settings["auto_weapon_switch"]))
	menu._on_radar_solid_toggled(not bool(original_settings["radar_solid"]))
	menu._on_hud_enabled_toggled(not bool(original_settings["hud_enabled"]))
	if gameplay_option_changes.size() != 4 or menu.weapon_switch_mode != 0 or menu.fast_weapon_switch or menu.auto_weapon_switch == bool(original_settings["auto_weapon_switch"]) or menu.radar_solid == bool(original_settings["radar_solid"]) or menu.hud_enabled == bool(original_settings["hud_enabled"]):
		_fail("Advanced gameplay settings did not emit and update their live values.")
		return
	menu._on_weapon_switch_mode_selected(original_weapon_switch_mode)
	menu._on_auto_weapon_switch_toggled(bool(original_settings["auto_weapon_switch"]))
	menu._on_radar_solid_toggled(bool(original_settings["radar_solid"]))
	menu._on_hud_enabled_toggled(bool(original_settings["hud_enabled"]))
	var fps_changes: Array[bool] = []
	menu.fps_visibility_changed.connect(func(enabled: bool) -> void:
		fps_changes.append(enabled)
	)
	menu._on_fps_toggled(false)
	if menu.show_fps or fps_changes != [false] or bool(menu.get("_config").get_value("graphics", "show_fps", true)):
		_fail("FPS visibility did not disable and persist through Options.")
		return
	menu._on_fps_toggled(true)
	if not menu.show_fps or fps_changes != [false, true] or not bool(menu.get("_config").get_value("graphics", "show_fps", false)):
		_fail("FPS visibility did not enable and persist through Options.")
		return
	menu._on_sfx_volume_changed(0.42)
	var sfx_bus := AudioServer.get_bus_index("SFX")
	if sfx_bus < 0 or absf(db_to_linear(AudioServer.get_bus_volume_db(sfx_bus)) - 0.42) > 0.001:
		_fail("SFX volume did not reach the Godot audio bus.")
		return
	var voice_page := options_tabs.get_child(6).get_child(0) as VBoxContainer
	var voice_slider: HSlider
	for child in voice_page.get_children():
		if child is HBoxContainer:
			for control in child.get_children():
				if control is HSlider and absf((control as HSlider).min_value) < 0.000001 and absf((control as HSlider).max_value - 1.0) < 0.000001:
					voice_slider = control as HSlider
					break
	if voice_slider == null:
		_fail("Voice tab is missing its radio command volume slider.")
		return
	voice_slider.value = 0.35
	var voice_bus := AudioServer.get_bus_index("Voice")
	if voice_bus < 0 or absf(db_to_linear(AudioServer.get_bus_volume_db(voice_bus)) - 0.35) > 0.001 or absf(float(menu.get("_config").get_value("audio", "voice_volume", 1.0)) - 0.35) > 0.001:
		_fail("Radio voice volume did not reach its dedicated audio bus and persist.")
		return
	menu._on_master_volume_changed(0.63)
	var master_bus := AudioServer.get_bus_index("Master")
	if master_bus < 0 or absf(db_to_linear(AudioServer.get_bus_volume_db(master_bus)) - 0.63) > 0.001:
		_fail("Master volume did not reach the Master audio bus.")
		return
	menu._on_invert_mouse_toggled(true)
	menu._on_mouse_filter_toggled(true)
	if not menu.invert_mouse or not menu.mouse_filter_enabled:
		_fail("Mouse inversion and filtering options did not update their live settings.")
		return
	var brightness_changes: Array[float] = []
	menu.brightness_changed.connect(func(value: float) -> void:
		brightness_changes.append(value)
	)
	menu._on_brightness_changed(1.35)
	if absf(menu.brightness - 1.35) > 0.001 or brightness_changes != [1.35] or absf(float(menu.get("_config").get_value("graphics", "brightness", 1.0)) - 1.35) > 0.001:
		_fail("Brightness did not update, emit and persist through Video Options.")
		return
	menu._on_brightness_changed(float(original_settings["brightness"]))
	menu._on_fullscreen_toggled(true)
	var resolution_control := menu.get("_resolution_selector") as OptionButton
	if resolution_control == null or not resolution_control.disabled:
		_fail("Windowed resolution selection must be disabled while fullscreen is active.")
		return
	menu._on_fullscreen_toggled(false)
	if resolution_control.disabled:
		_fail("Windowed resolution selection must be available again in windowed mode.")
		return
	menu._on_fullscreen_toggled(true)
	menu._on_vsync_toggled(false)
	menu._on_resolution_selected(0)
	if not menu.fullscreen or menu.vsync_enabled or menu.resolution != Vector2i(1280, 720):
		_fail("Fullscreen, VSync and resolution options did not update their selected settings.")
		return
	if not bool(menu.get("_config").get_value("graphics", "fullscreen", false)) or bool(menu.get("_config").get_value("graphics", "vsync", true)) or menu.get("_config").get_value("graphics", "resolution", Vector2i.ZERO) != Vector2i(1280, 720):
		_fail("Video settings were not persisted to the settings file.")
		return
	var aspect_selector := menu.find_child("AspectRatioSelector", true, false) as OptionButton
	if aspect_selector == null or aspect_selector.item_count != 2 or aspect_selector.get_item_text(0) != "16:9" or aspect_selector.get_item_text(1) != "4:3":
		_fail("Video Options must expose both 16:9 and classic 4:3 display formats.")
		return
	menu._on_aspect_ratio_selected(1)
	if menu.aspect_ratio != "4:3" or menu.resolution != Vector2i(1024, 768):
		_fail("Selecting 4:3 did not choose a matching classic resolution.")
		return
	menu._on_resolution_selected(2)
	if menu.resolution != Vector2i(1280, 960) or menu.get("_config").get_value("graphics", "aspect_ratio", "") != "4:3":
		_fail("The 4:3 resolution and format were not applied and persisted together.")
		return
	menu._on_aspect_ratio_selected(0)
	menu._on_resolution_selected(0)
	if menu.aspect_ratio != "16:9" or menu.resolution != Vector2i(1280, 720):
		_fail("Returning to 16:9 did not restore a matching widescreen mode.")
		return
	var mouse_page := options_tabs.get_child(2).get_child(0) as VBoxContainer
	var sensitivity_slider: HSlider
	for child in mouse_page.get_children():
		if child is HBoxContainer:
			for control in child.get_children():
				if control is HSlider and absf((control as HSlider).min_value - 0.0005) < 0.000001:
					sensitivity_slider = control as HSlider
					break
	if sensitivity_slider == null:
		_fail("Mouse sensitivity slider is missing from the Mouse tab.")
		return
	sensitivity_slider.value = 0.0031
	var sensitivity_value_label := sensitivity_slider.get_parent().get_child(2) as Label
	if sensitivity_value_label == null or sensitivity_value_label.text != "0.0031":
		_fail("Mouse sensitivity value label must preserve four decimal places.")
		return
	if absf(menu.get_mouse_sensitivity() - 0.0031) > 0.00001:
		_fail("Mouse sensitivity did not update.")
		return
	menu._on_zoom_sensitivity_changed(0.65)
	if absf(menu.get_zoom_sensitivity_ratio() - 0.65) > 0.00001 or absf(float(menu.get("_config").get_value("mouse", "zoom_sensitivity_ratio", 1.0)) - 0.65) > 0.00001:
		_fail("Zoom sensitivity ratio did not update and persist.")
		return
	menu._close_settings()
	var new_game_button := menu.find_child("StartButton", true, false) as Button
	if new_game_button == null:
		_fail("NEW GAME button disappeared before interaction.")
		return
	new_game_button.pressed.emit()
	if not menu.get("_mode_panel").visible:
		_fail("Activating NEW GAME did not open Create Server.")
		return
	var start_count := [0]
	var rules := [{}]
	menu.start_requested.connect(func(value: Dictionary) -> void:
		start_count[0] += 1
		rules[0] = value.duplicate(true)
	)
	menu._on_player_name_changed("CSPlayer")
	menu._start_classic_match()
	if start_count[0] != 1 or rules[0].get("map") != "de_dust2" or rules[0].get("mode") != "custom" or rules[0].get("player_name") != "CSPlayer":
		_fail("Create Server did not emit the selected map, custom rules and player name.")
		return
	for rule_key in menu.custom_rules:
		if rules[0].get(rule_key) != menu.custom_rules[rule_key]:
			_fail("Create Server did not pass the configured " + rule_key + " setting into the match.")
			return
	menu.begin_match_setup()
	menu.mark_game_started()
	var forwarded_keys: Array[int] = []
	menu.gameplay_input_event.connect(func(event: InputEvent) -> void:
		if event is InputEventKey:
			forwarded_keys.append(int((event as InputEventKey).physical_keycode))
	)
	# Exercise the real root-menu -> match-input callback rather than a spy that
	# merely records ESC. The probe stays outside the tree so it does not load a
	# second de_dust2 world during this lightweight UI audit.
	var escape_probe := PREVIEW_INPUT_SCRIPT.new()
	escape_probe.set("main_menu", menu)
	var radio_probe := RADIO_CONTROLLER_SCRIPT.new() as CS16RadioController
	radio_probe.set("_menu_open", true)
	escape_probe.set("radio_controller", radio_probe)
	var bootstrap_probe := BOOTSTRAP_SCRIPT.new() as Node
	bootstrap_probe.set("menu", menu)
	bootstrap_probe.set("game_session", escape_probe)
	var slot_key := InputEventKey.new()
	slot_key.pressed = true
	slot_key.physical_keycode = KEY_1
	menu._input(slot_key)
	if forwarded_keys != [KEY_1]:
		_fail("Root viewport did not forward gameplay slot input to the active SubViewport match.")
		return
	var slot_key_release := InputEventKey.new()
	slot_key_release.pressed = false
	slot_key_release.physical_keycode = KEY_1
	menu._input(slot_key_release)
	if forwarded_keys != [KEY_1, KEY_1]:
		_fail("Root viewport did not forward gameplay key-release events to the active SubViewport match.")
		return
	var escape_key := InputEventKey.new()
	escape_key.pressed = true
	escape_key.physical_keycode = KEY_ESCAPE
	bootstrap_probe.call("_input", escape_key)
	if forwarded_keys != [KEY_1, KEY_1] or radio_probe.is_menu_open() or menu.is_game_paused() or paused:
		_fail("ESC did not close the active radio overlay before opening the pause menu.")
		return
	bootstrap_probe.call("_input", escape_key)
	if not menu.is_game_paused() or not paused:
		_fail("ESC reached the match handler but failed to open the pause menu when no overlay remained.")
		return
	bootstrap_probe.call("_input", escape_key)
	if menu.is_game_paused() or paused:
		_fail("A second ESC did not close the pause menu and resume the match.")
		return
	menu.toggle_pause()
	if not menu.is_game_paused() or not paused:
		_fail("Pause menu could not enter the paused state for its options-path test.")
		return
	var disconnect_button := menu.find_child("PauseMainMenuButton", true, false) as Button
	if disconnect_button == null or disconnect_button.text != "DISCONNECT":
		_fail("Pause menu is missing DISCONNECT.")
		return
	menu._open_settings_from_pause()
	menu._close_settings()
	if not menu.get("_pause_panel").visible or not paused:
		_fail("Closing pause options did not preserve the paused state.")
		return
	var resume_escape := InputEventKey.new()
	resume_escape.pressed = true
	resume_escape.physical_keycode = KEY_ESCAPE
	bootstrap_probe.call("_input", resume_escape)
	if paused or menu.is_game_paused():
		_fail("ESC did not close the pause menu and resume the SceneTree.")
		return
	# Repeated open/close cycles catch duplicate ESC ownership and focus regressions.
	for cycle in range(5):
		bootstrap_probe.call("_input", resume_escape)
		if not menu.is_game_paused() or not paused:
			_fail("ESC failed to reopen pause menu on cycle %d." % cycle)
			return
		bootstrap_probe.call("_input", resume_escape)
		if menu.is_game_paused() or paused:
			_fail("ESC failed to close pause menu on cycle %d." % cycle)
			return
	var disconnect_count := [0]
	menu.disconnect_requested.connect(func() -> void:
		disconnect_count[0] += 1
		menu.show_main_menu()
	)
	menu.return_to_main_menu()
	if disconnect_count[0] != 1 or menu.game_started or not menu.is_menu_visible():
		_fail("DISCONNECT did not request a return to the standalone main menu.")
		return
	var old_forward_key := int(menu.call("_get_key_binding", &"cs_move_forward"))
	var old_jump_key := int(menu.call("_get_key_binding", &"cs_jump"))
	menu.call("_set_key_binding", &"cs_jump", old_forward_key)
	if int(menu.call("_get_key_binding", &"cs_jump")) != old_forward_key or int(menu.call("_get_key_binding", &"cs_move_forward")) != old_jump_key:
		_fail("Rebinding a key already in use must swap the conflicting action to the previous key.")
		return

	# Gameplay initialization must preserve an existing user binding instead of
	# silently adding the default key back as a second active binding.
	var input_probe := PREVIEW_INPUT_SCRIPT.new()
	var custom_action: StringName = &"cs16_audit_custom_binding"
	InputMap.add_action(custom_action)
	var custom_key := InputEventKey.new()
	custom_key.physical_keycode = KEY_Q
	InputMap.action_add_event(custom_action, custom_key)
	input_probe.call("_ensure_key_action", custom_action, KEY_W)
	var custom_events := InputMap.action_get_events(custom_action)
	if custom_events.size() != 1 or not (custom_events[0] is InputEventKey) or (custom_events[0] as InputEventKey).physical_keycode != KEY_Q:
		_fail("Gameplay initialization re-added the default key and broke the user's custom binding.")
		return
	InputMap.erase_action(custom_action)

	var default_action: StringName = &"cs16_audit_default_binding"
	input_probe.call("_ensure_key_action", default_action, KEY_W)
	var default_events := InputMap.action_get_events(default_action)
	if default_events.size() != 1 or not (default_events[0] is InputEventKey) or (default_events[0] as InputEventKey).physical_keycode != KEY_W:
		_fail("Gameplay initialization did not create the default key for a new input action.")
		return
	InputMap.erase_action(default_action)

	var empty_action: StringName = &"cs16_audit_empty_binding"
	InputMap.add_action(empty_action)
	input_probe.call("_ensure_key_action", empty_action, KEY_E)
	var empty_events := InputMap.action_get_events(empty_action)
	if empty_events.size() != 1 or not (empty_events[0] is InputEventKey) or (empty_events[0] as InputEventKey).physical_keycode != KEY_E:
		_fail("Gameplay initialization did not populate an existing but empty input action.")
		return
	InputMap.erase_action(empty_action)

	var gameplay_slot_bindings := [
		[&"cs_slot1", KEY_1], [&"cs_slot2", KEY_2], [&"cs_slot3", KEY_3],
		[&"cs_slot4", KEY_4], [&"cs_slot5", KEY_5], [&"cs_lastinv", KEY_Q],
	]
	for slot_binding in gameplay_slot_bindings:
		var slot_event := InputEventKey.new()
		slot_event.pressed = true
		slot_event.physical_keycode = int(slot_binding[1])
		if not bool(input_probe.call("_is_action_pressed", slot_event, slot_binding[0], int(slot_binding[1]))):
			_fail("Gameplay inventory key %s did not resolve through its saved InputMap binding." % OS.get_keycode_string(int(slot_binding[1])))
			return
	input_probe.free()

	# The audit runs before visual capture in CI; restore the user's settings so
	# the test does not leave a modified profile for later tools or game runs.
	menu._on_crosshair_color_selected(int(original_settings["crosshair_color_index"]))
	menu._on_crosshair_size_selected(int(original_settings["crosshair_size_index"]))
	menu._on_crosshair_translucent_toggled(bool(original_settings["crosshair_translucent"]))
	menu._on_crosshair_dynamic_toggled(bool(original_settings["crosshair_dynamic"]))
	menu._on_weapon_switch_mode_selected(original_weapon_switch_mode)
	menu._on_auto_weapon_switch_toggled(bool(original_settings["auto_weapon_switch"]))
	menu._on_radar_solid_toggled(bool(original_settings["radar_solid"]))
	menu._on_hud_enabled_toggled(bool(original_settings["hud_enabled"]))
	menu._on_fps_toggled(bool(original_settings["show_fps"]))
	menu._on_sfx_volume_changed(float(original_settings["sfx_volume"]))
	menu._on_voice_volume_changed(float(original_settings["voice_volume"]))
	menu._on_master_volume_changed(float(original_settings["master_volume"]))
	menu._on_invert_mouse_toggled(bool(original_settings["invert_mouse"]))
	menu._on_mouse_filter_toggled(bool(original_settings["mouse_filter_enabled"]))
	menu._on_fullscreen_toggled(bool(original_settings["fullscreen"]))
	menu._on_vsync_toggled(false)
	menu._options_controller._on_max_fps_changed(int(original_settings["max_fps"]))
	menu._on_vsync_toggled(bool(original_settings["vsync_enabled"]))
	var original_aspect_ratio := str(original_settings["aspect_ratio"])
	menu._on_aspect_ratio_selected(0 if original_aspect_ratio == "16:9" else 1)
	var original_resolution: Vector2i = original_settings["resolution"]
	var original_sizes: Array = (
		[Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(2560, 1440)]
		if original_aspect_ratio == "16:9"
		else [Vector2i(800, 600), Vector2i(1024, 768), Vector2i(1280, 960), Vector2i(1600, 1200)]
	)
	menu._on_resolution_selected(original_sizes.find(original_resolution))
	menu._on_mouse_sensitivity_changed(float(original_settings["mouse_sensitivity"]))
	menu._on_zoom_sensitivity_changed(float(original_settings["zoom_sensitivity_ratio"]))
	menu._on_player_name_changed(str(original_settings["player_name"]))
	menu.call("_set_key_binding", &"cs_move_forward", int(original_settings["forward_key"]))
	menu.call("_set_key_binding", &"cs_jump", int(original_settings["jump_key"]))
	menu.call("_save_settings")
	var reloaded_menu := MENU_SCRIPT.new() as CS16MainMenu
	root.add_child(reloaded_menu)
	await process_frame
	if reloaded_menu.master_volume != float(original_settings["master_volume"]) or reloaded_menu.sfx_volume != float(original_settings["sfx_volume"]) or reloaded_menu.voice_volume != float(original_settings["voice_volume"]):
		_fail("Audio settings did not survive reloading the menu from the saved profile.")
		return
	if reloaded_menu.mouse_sensitivity != float(original_settings["mouse_sensitivity"]) or reloaded_menu.zoom_sensitivity_ratio != float(original_settings["zoom_sensitivity_ratio"]) or reloaded_menu.invert_mouse != bool(original_settings["invert_mouse"]) or reloaded_menu.mouse_filter_enabled != bool(original_settings["mouse_filter_enabled"]):
		_fail("Mouse settings did not survive reloading the menu from the saved profile.")
		return
	if reloaded_menu.fullscreen != bool(original_settings["fullscreen"]) or reloaded_menu.vsync_enabled != bool(original_settings["vsync_enabled"]) or reloaded_menu.max_fps != int(original_settings["max_fps"]) or reloaded_menu.resolution != original_resolution or reloaded_menu.aspect_ratio != original_aspect_ratio or absf(reloaded_menu.brightness - float(original_settings["brightness"])) > 0.001:
		_fail("Video settings did not survive reloading the menu from the saved profile.")
		return
	if reloaded_menu.crosshair_color_index != int(original_settings["crosshair_color_index"]) or reloaded_menu.crosshair_size_index != int(original_settings["crosshair_size_index"]) or reloaded_menu.crosshair_translucent != bool(original_settings["crosshair_translucent"]) or reloaded_menu.crosshair_dynamic != bool(original_settings["crosshair_dynamic"]) or reloaded_menu.show_fps != bool(original_settings["show_fps"]):
		_fail("Crosshair and FPS settings did not survive reloading the menu from the saved profile.")
		return
	if not is_equal_approx(reloaded_menu.gamma, float(original_settings["gamma"])) or reloaded_menu.weapon_switch_mode != original_weapon_switch_mode or reloaded_menu.fast_weapon_switch != bool(original_settings["fast_weapon_switch"]) or reloaded_menu.auto_weapon_switch != bool(original_settings["auto_weapon_switch"]) or reloaded_menu.radar_solid != bool(original_settings["radar_solid"]) or reloaded_menu.hud_enabled != bool(original_settings["hud_enabled"]):
		_fail("Advanced gameplay settings did not survive reloading the menu from the saved profile.")
		return
	if reloaded_menu.player_name != str(original_settings["player_name"]) or int(reloaded_menu.call("_get_key_binding", &"cs_move_forward")) != int(original_settings["forward_key"]) or int(reloaded_menu.call("_get_key_binding", &"cs_jump")) != int(original_settings["jump_key"]):
		_fail("Player identity and keyboard bindings did not survive reloading the menu from the saved profile.")
		return
	reloaded_menu.queue_free()
	menu.queue_free()
	await process_frame
	print("CS16 main menu audit passed: startup, Create Server, options, pause/resume, keyboard binding swaps, saved-profile reload and disconnect signal.")
	quit(0)


func _fail(message: String) -> void:
	push_error(message)
	paused = false
	quit(1)
