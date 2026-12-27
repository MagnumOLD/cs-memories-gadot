extends RefCounted
class_name CS16OptionsController
## Owns settings UI, input rebinding, persistence and application of user options.

var main_menu: CS16MainMenu


func configure(owner: CS16MainMenu) -> void:
	main_menu = owner


func _build_settings_content() -> void:
	for page in main_menu._settings_pages:
		for child in page.get_children():
			page.remove_child(child)
			child.queue_free()
	main_menu._rebind_buttons.clear()

	main_menu._settings_body = main_menu._settings_pages[0]
	_add_section_title("MULTIPLAYER")
	var player_name_row := HBoxContainer.new()
	main_menu._settings_body.add_child(player_name_row)
	var player_name_label := Label.new()
	player_name_label.text = "Имя игрока"
	player_name_label.custom_minimum_size = Vector2(150.0, 0.0)
	player_name_row.add_child(player_name_label)
	var player_name_input := LineEdit.new()
	player_name_input.name = "PlayerNameInput"
	player_name_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	player_name_input.max_length = 24
	player_name_input.text = main_menu.player_name
	player_name_input.text_changed.connect(_on_player_name_changed)
	player_name_row.add_child(player_name_input)
	var multiplayer_note := Label.new()
	multiplayer_note.text = "Имя отображается в локальной таблице результатов. Сетевые параметры пока недоступны."
	multiplayer_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	main_menu._settings_body.add_child(multiplayer_note)

	_add_section_title("ПРИЦЕЛ")
	var crosshair_color_row := HBoxContainer.new()
	main_menu._settings_body.add_child(crosshair_color_row)
	var crosshair_color_label := Label.new()
	crosshair_color_label.text = "Цвет прицела"
	crosshair_color_label.custom_minimum_size = Vector2(150.0, 0.0)
	crosshair_color_row.add_child(crosshair_color_label)
	var crosshair_color_selector := OptionButton.new()
	crosshair_color_selector.name = "CrosshairColorSelector"
	crosshair_color_selector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for color_name in main_menu.CROSSHAIR_COLOR_NAMES:
		crosshair_color_selector.add_item(color_name)
	crosshair_color_selector.select(main_menu.crosshair_color_index)
	crosshair_color_selector.item_selected.connect(_on_crosshair_color_selected)
	crosshair_color_row.add_child(crosshair_color_selector)

	var crosshair_size_row := HBoxContainer.new()
	main_menu._settings_body.add_child(crosshair_size_row)
	var crosshair_size_label := Label.new()
	crosshair_size_label.text = "Размер прицела"
	crosshair_size_label.custom_minimum_size = Vector2(150.0, 0.0)
	crosshair_size_row.add_child(crosshair_size_label)
	var crosshair_size_selector := OptionButton.new()
	crosshair_size_selector.name = "CrosshairSizeSelector"
	crosshair_size_selector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for size_name in main_menu.CROSSHAIR_SIZE_NAMES:
		crosshair_size_selector.add_item(size_name)
	crosshair_size_selector.select(main_menu.crosshair_size_index)
	crosshair_size_selector.item_selected.connect(_on_crosshair_size_selected)
	crosshair_size_row.add_child(crosshair_size_selector)

	var crosshair_translucent_toggle := CheckButton.new()
	crosshair_translucent_toggle.name = "CrosshairTranslucentToggle"
	crosshair_translucent_toggle.text = "Полупрозрачный прицел"
	crosshair_translucent_toggle.button_pressed = main_menu.crosshair_translucent
	crosshair_translucent_toggle.toggled.connect(_on_crosshair_translucent_toggled)
	main_menu._settings_body.add_child(crosshair_translucent_toggle)
	var crosshair_dynamic_toggle := CheckButton.new()
	crosshair_dynamic_toggle.name = "CrosshairDynamicToggle"
	crosshair_dynamic_toggle.text = "Динамический прицел"
	crosshair_dynamic_toggle.button_pressed = main_menu.crosshair_dynamic
	crosshair_dynamic_toggle.toggled.connect(_on_crosshair_dynamic_toggled)
	main_menu._settings_body.add_child(crosshair_dynamic_toggle)

	main_menu._settings_body = main_menu._settings_pages[4]
	_add_section_title("ГРАФИКА")
	var fullscreen_toggle := CheckButton.new()
	fullscreen_toggle.text = "Полноэкранный режим"
	fullscreen_toggle.button_pressed = main_menu.fullscreen
	fullscreen_toggle.toggled.connect(_on_fullscreen_toggled)
	main_menu._settings_body.add_child(fullscreen_toggle)
	var aspect_row := HBoxContainer.new()
	main_menu._settings_body.add_child(aspect_row)
	var aspect_label := Label.new()
	aspect_label.text = "Формат экрана"
	aspect_label.custom_minimum_size = Vector2(170.0, 0.0)
	aspect_row.add_child(aspect_label)
	main_menu._aspect_ratio_selector = OptionButton.new()
	main_menu._aspect_ratio_selector.name = "AspectRatioSelector"
	main_menu._aspect_ratio_selector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main_menu._aspect_ratio_selector.add_item("16:9")
	main_menu._aspect_ratio_selector.add_item("4:3")
	main_menu._aspect_ratio_selector.select(0 if main_menu.aspect_ratio == "16:9" else 1)
	main_menu._aspect_ratio_selector.item_selected.connect(_on_aspect_ratio_selected)
	aspect_row.add_child(main_menu._aspect_ratio_selector)

	var resolution_row := HBoxContainer.new()
	main_menu._settings_body.add_child(resolution_row)
	var resolution_label := Label.new()
	resolution_label.text = "Разрешение окна"
	resolution_label.custom_minimum_size = Vector2(170.0, 0.0)
	resolution_row.add_child(resolution_label)
	main_menu._resolution_selector = OptionButton.new()
	main_menu._resolution_selector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_populate_resolution_selector()
	main_menu._resolution_selector.item_selected.connect(_on_resolution_selected)
	main_menu._resolution_selector.disabled = main_menu.fullscreen
	resolution_row.add_child(main_menu._resolution_selector)
	_add_slider_row("Яркость", main_menu.brightness, 0.6, 1.6, 0.01, _on_brightness_changed)
	_add_slider_row("Гамма", main_menu.gamma, 0.5, 2.0, 0.01, _on_gamma_changed)
	var vsync_toggle := CheckButton.new()
	vsync_toggle.text = "Вертикальная синхронизация"
	vsync_toggle.button_pressed = main_menu.vsync_enabled
	vsync_toggle.toggled.connect(_on_vsync_toggled)
	main_menu._settings_body.add_child(vsync_toggle)
	var max_fps_row := HBoxContainer.new()
	main_menu._settings_body.add_child(max_fps_row)
	var max_fps_label := Label.new()
	max_fps_label.text = "Максимальный FPS (0 — без ограничения)"
	max_fps_label.custom_minimum_size = Vector2(260.0, 0.0)
	max_fps_row.add_child(max_fps_label)
	var max_fps_spin_box := SpinBox.new()
	max_fps_spin_box.name = "MaxFpsSpinBox"
	max_fps_spin_box.min_value = 0
	max_fps_spin_box.max_value = 2147483647
	max_fps_spin_box.step = 1
	max_fps_spin_box.allow_greater = false
	max_fps_spin_box.allow_lesser = false
	max_fps_spin_box.value = main_menu.max_fps
	max_fps_spin_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_set_max_fps_control_enabled(max_fps_spin_box, not main_menu.vsync_enabled)
	max_fps_spin_box.value_changed.connect(_on_max_fps_changed)
	max_fps_row.add_child(max_fps_spin_box)
	var fps_toggle := CheckButton.new()
	fps_toggle.text = "Показывать FPS"
	fps_toggle.button_pressed = main_menu.show_fps
	fps_toggle.toggled.connect(_on_fps_toggled)
	main_menu._settings_body.add_child(fps_toggle)

	main_menu._settings_body = main_menu._settings_pages[3]
	_add_section_title("ЗВУК")
	_add_slider_row("Общая громкость", main_menu.master_volume, 0.0, 1.0, 0.01, _on_master_volume_changed)
	_add_slider_row("Игровые эффекты", main_menu.sfx_volume, 0.0, 1.0, 0.01, _on_sfx_volume_changed)

	main_menu._settings_body = main_menu._settings_pages[2]
	_add_section_title("МЫШЬ")
	_add_slider_row("Чувствительность", main_menu.mouse_sensitivity, 0.0005, 0.006, 0.0001, _on_mouse_sensitivity_changed)
	_add_slider_row("Чувствительность при увеличении", main_menu.zoom_sensitivity_ratio, 0.0, 2.0, 0.01, _on_zoom_sensitivity_changed)
	var invert_toggle := CheckButton.new()
	invert_toggle.text = "Инвертировать вертикальную ось"
	invert_toggle.button_pressed = main_menu.invert_mouse
	invert_toggle.toggled.connect(_on_invert_mouse_toggled)
	main_menu._settings_body.add_child(invert_toggle)
	var filter_toggle := CheckButton.new()
	filter_toggle.text = "Mouse Filter (сглаживание)"
	filter_toggle.button_pressed = main_menu.mouse_filter_enabled
	filter_toggle.toggled.connect(_on_mouse_filter_toggled)
	main_menu._settings_body.add_child(filter_toggle)

	main_menu._settings_body = main_menu._settings_pages[1]
	_add_section_title("УПРАВЛЕНИЕ")
	for action in main_menu.DEFAULT_KEYS:
		var row := HBoxContainer.new()
		main_menu._settings_body.add_child(row)
		var action_label := Label.new()
		action_label.text = _action_label(action)
		action_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(action_label)
		var rebind := Button.new()
		rebind.custom_minimum_size = Vector2(120.0, 32.0)
		rebind.text = _key_name(_get_key_binding(action))
		rebind.pressed.connect(_begin_rebind.bind(StringName(action)))
		row.add_child(rebind)
		main_menu._rebind_buttons[StringName(action)] = rebind

	main_menu._settings_body = main_menu._settings_pages[5]
	_add_section_title("РАСШИРЕННЫЕ НАСТРОЙКИ")
	var fast_switch_mode := OptionButton.new()
	fast_switch_mode.name = "FastWeaponSwitchMode"
	fast_switch_mode.add_item("0 — выбор с подтверждением", 0)
	fast_switch_mode.add_item("1 — мгновенное переключение", 1)
	fast_switch_mode.add_item("2 — быстро по цифрам, колесо с подтверждением", 2)
	fast_switch_mode.select(clampi(main_menu.weapon_switch_mode, 0, 2))
	fast_switch_mode.item_selected.connect(_on_weapon_switch_mode_selected)
	main_menu._settings_body.add_child(fast_switch_mode)
	var auto_switch_toggle := CheckButton.new()
	auto_switch_toggle.name = "AutoWeaponSwitchToggle"
	auto_switch_toggle.text = "Автопереключение на подобранное оружие"
	auto_switch_toggle.button_pressed = main_menu.auto_weapon_switch
	auto_switch_toggle.toggled.connect(_on_auto_weapon_switch_toggled)
	main_menu._settings_body.add_child(auto_switch_toggle)
	var radar_solid_toggle := CheckButton.new()
	radar_solid_toggle.name = "RadarSolidToggle"
	radar_solid_toggle.text = "Непрозрачный радар"
	radar_solid_toggle.button_pressed = main_menu.radar_solid
	radar_solid_toggle.toggled.connect(_on_radar_solid_toggled)
	main_menu._settings_body.add_child(radar_solid_toggle)
	var hud_toggle := CheckButton.new()
	hud_toggle.name = "HudEnabledToggle"
	hud_toggle.text = "Показывать HUD"
	hud_toggle.button_pressed = main_menu.hud_enabled
	hud_toggle.toggled.connect(_on_hud_enabled_toggled)
	main_menu._settings_body.add_child(hud_toggle)

	main_menu._settings_body = main_menu._settings_pages[6]
	_add_section_title("ГОЛОСОВАЯ СВЯЗЬ")
	_add_slider_row("Громкость радио-команд", main_menu.voice_volume, 0.0, 1.0, 0.01, _on_voice_volume_changed)
	var voice_note := Label.new()
	voice_note.text = "Регулирует громкость голосовых команд Z / X / C. Голосовой чат и микрофон пока не реализованы."
	voice_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	main_menu._settings_body.add_child(voice_note)


func _add_section_title(value: String) -> void:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", 15)
	label.add_theme_color_override("font_color", Color(0.92, 0.78, 0.48))
	main_menu._settings_body.add_child(label)


func _add_slider_row(label_text: String, current: float, minimum: float, maximum: float,
		step: float, callback: Callable) -> void:
	var row := HBoxContainer.new()
	main_menu._settings_body.add_child(row)
	var label := Label.new()
	label.text = label_text
	label.custom_minimum_size = Vector2(170.0, 0.0)
	row.add_child(label)
	var slider := HSlider.new()
	slider.min_value = minimum
	slider.max_value = maximum
	slider.step = step
	slider.value = current
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.value_changed.connect(callback)
	row.add_child(slider)
	var value_label := Label.new()
	value_label.custom_minimum_size = Vector2(58.0, 0.0)
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value_label.text = _format_slider_value(current, step)
	row.add_child(value_label)
	slider.value_changed.connect(func(value: float) -> void:
		value_label.text = _format_slider_value(value, step)
	)


func _format_slider_value(value: float, step: float) -> String:
	if step >= 1.0:
		return str(int(round(value)))
	if step < 0.001:
		return "%.4f" % value
	return "%.2f" % value


func _begin_rebind(action: StringName) -> void:
	main_menu._awaiting_action = action
	main_menu._prompt_label.text = "Нажмите новую клавишу для «%s» или Esc для отмены." % _action_label(action)


func _set_key_binding(action: StringName, key_code: int) -> void:
	var previous_key := _get_key_binding(action)
	var conflicting_action: StringName = &""
	for action_name in main_menu.DEFAULT_KEYS.keys():
		var candidate := StringName(action_name)
		if candidate == action:
			continue
		if _get_key_binding(candidate) == key_code:
			conflicting_action = candidate
			break
	if not conflicting_action.is_empty():
		_apply_key_binding(conflicting_action, previous_key)
	_apply_key_binding(action, key_code)


func _apply_key_binding(action: StringName, key_code: int) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	InputMap.action_erase_events(action)
	var key_event := InputEventKey.new()
	key_event.physical_keycode = key_code
	InputMap.action_add_event(action, key_event)
	main_menu._config.set_value("controls", String(action), key_code)
	_save_settings()
	var button: Button = main_menu._rebind_buttons.get(action, null)
	if button != null:
		button.text = _key_name(key_code)


func _get_key_binding(action: StringName) -> int:
	if not InputMap.has_action(action):
		return int(main_menu.DEFAULT_KEYS.get(String(action), KEY_NONE))
	for event in InputMap.action_get_events(action):
		if event is InputEventKey:
			var key_event := event as InputEventKey
			return int(key_event.physical_keycode if key_event.physical_keycode != 0 else key_event.keycode)
	return int(main_menu.DEFAULT_KEYS.get(String(action), KEY_NONE))


func _key_name(key_code: int) -> String:
	return OS.get_keycode_string(key_code)


func _action_label(action: StringName) -> String:
	var labels := {
		"cs_move_forward": "Вперёд",
		"cs_move_back": "Назад",
		"cs_move_left": "Влево",
		"cs_move_right": "Вправо",
		"cs_jump": "Прыжок",
		"cs_crouch": "Присесть",
		"cs_walk": "Шаг",
		"cs_reload": "Перезарядка",
		"cs_use": "Использовать",
		"cs_drop": "Выбросить оружие",
		"cs_buy_menu": "Меню покупки",
		"cs_team_menu": "Выбор команды",
		"cs_scoreboard": "Таблица результатов",
		"cs_radio_menu1": "Радиокоманды Z",
		"cs_radio_menu2": "Радиокоманды X",
		"cs_radio_menu3": "Радиокоманды C",
		"cs_cycle_grenade": "Сменить гранату",
		"cs_lastinv": "Предыдущее оружие",
		"cs_slot1": "Основное оружие",
		"cs_slot2": "Пистолет",
		"cs_slot3": "Нож",
		"cs_slot4": "Гранаты",
		"cs_slot5": "C4",
	}
	return String(labels.get(String(action), String(action)))


func get_crosshair_settings() -> Dictionary:
	return {
		"color": main_menu.crosshair_color,
		"size_scale": main_menu.crosshair_size_scale,
		"translucent": main_menu.crosshair_translucent,
		"dynamic": main_menu.crosshair_dynamic,
	}


func _get_crosshair_size_scale(index: int) -> float:
	var viewport_size := main_menu.get_viewport().get_visible_rect().size
	var target_aspect := 4.0 / 3.0 if main_menu.aspect_ratio == "4:3" else 16.0 / 9.0
	var screen_width := minf(viewport_size.x, viewport_size.y * target_aspect)
	var scale_base := int(main_menu.CROSSHAIR_SIZE_BASES[index])
	if index == 0:
		# GoldSrc's Auto mode chooses a different scale base at 800/1024px.
		scale_base = 640 if screen_width >= 1024.0 else (800 if screen_width >= 800.0 else 1024)
	return screen_width / float(scale_base)


func _on_crosshair_color_selected(index: int) -> void:
	if index < 0 or index >= main_menu.CROSSHAIR_COLOR_VALUES.size():
		return
	main_menu.crosshair_color_index = index
	main_menu.crosshair_color = main_menu.CROSSHAIR_COLOR_VALUES[index]
	_save_settings()
	main_menu.crosshair_settings_changed.emit(main_menu.crosshair_color, main_menu.crosshair_size_scale, main_menu.crosshair_translucent, main_menu.crosshair_dynamic)


func _on_crosshair_size_selected(index: int) -> void:
	if index < 0 or index >= main_menu.CROSSHAIR_SIZE_BASES.size():
		return
	main_menu.crosshair_size_index = index
	main_menu.crosshair_size_scale = _get_crosshair_size_scale(index)
	_save_settings()
	main_menu.crosshair_settings_changed.emit(main_menu.crosshair_color, main_menu.crosshair_size_scale, main_menu.crosshair_translucent, main_menu.crosshair_dynamic)


func _on_crosshair_translucent_toggled(enabled: bool) -> void:
	main_menu.crosshair_translucent = enabled
	_save_settings()
	main_menu.crosshair_settings_changed.emit(main_menu.crosshair_color, main_menu.crosshair_size_scale, main_menu.crosshair_translucent, main_menu.crosshair_dynamic)


func _on_crosshair_dynamic_toggled(enabled: bool) -> void:
	main_menu.crosshair_dynamic = enabled
	_save_settings()
	main_menu.crosshair_settings_changed.emit(main_menu.crosshair_color, main_menu.crosshair_size_scale, main_menu.crosshair_translucent, main_menu.crosshair_dynamic)


func _on_fast_weapon_switch_toggled(enabled: bool) -> void:
	_on_weapon_switch_mode_selected(1 if enabled else 0)


func _on_weapon_switch_mode_selected(mode: int) -> void:
	main_menu.weapon_switch_mode = clampi(mode, 0, 2)
	main_menu.fast_weapon_switch = main_menu.weapon_switch_mode == 1
	_save_settings()
	_emit_gameplay_options_changed()


func _on_auto_weapon_switch_toggled(enabled: bool) -> void:
	main_menu.auto_weapon_switch = enabled
	_save_settings()
	_emit_gameplay_options_changed()


func _on_radar_solid_toggled(enabled: bool) -> void:
	main_menu.radar_solid = enabled
	_save_settings()
	_emit_gameplay_options_changed()


func _on_hud_enabled_toggled(enabled: bool) -> void:
	main_menu.hud_enabled = enabled
	_save_settings()
	_emit_gameplay_options_changed()


func _emit_gameplay_options_changed() -> void:
	main_menu.gameplay_options_changed.emit(main_menu.fast_weapon_switch, main_menu.auto_weapon_switch, main_menu.radar_solid, main_menu.hud_enabled)


func _populate_resolution_selector() -> void:
	if main_menu._resolution_selector == null:
		return
	main_menu._resolution_selector.clear()
	var sizes: Array = (
		[Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(2560, 1440)]
		if main_menu.aspect_ratio == "16:9"
		else [Vector2i(800, 600), Vector2i(1024, 768), Vector2i(1280, 960), Vector2i(1600, 1200)]
	)
	var matching_index := -1
	for index in range(sizes.size()):
		var size: Vector2i = sizes[index]
		main_menu._resolution_selector.add_item("%d × %d" % [size.x, size.y])
		if size == main_menu.resolution:
			matching_index = index
	if matching_index >= 0:
		main_menu._resolution_selector.select(matching_index)
	else:
		var default_index := 2 if main_menu.aspect_ratio == "16:9" else 1
		main_menu._resolution_selector.select(default_index)
		main_menu.resolution = sizes[default_index]


func _on_aspect_ratio_selected(index: int) -> void:
	main_menu.aspect_ratio = "16:9" if index == 0 else "4:3"
	_populate_resolution_selector()
	_apply_display_settings()
	_save_settings()


func _on_resolution_selected(index: int) -> void:
	var sizes: Array = (
		[Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(2560, 1440)]
		if main_menu.aspect_ratio == "16:9"
		else [Vector2i(800, 600), Vector2i(1024, 768), Vector2i(1280, 960), Vector2i(1600, 1200)]
	)
	if index < 0 or index >= sizes.size():
		return
	main_menu.resolution = sizes[index]
	_apply_display_settings()
	_save_settings()


func _on_fullscreen_toggled(enabled: bool) -> void:
	main_menu.fullscreen = enabled
	if main_menu._resolution_selector != null:
		main_menu._resolution_selector.disabled = main_menu.fullscreen
	_apply_display_settings()
	_save_settings()


func _on_brightness_changed(value: float) -> void:
	main_menu.brightness = clampf(value, 0.6, 1.6)
	main_menu.brightness_changed.emit(main_menu.brightness)
	_save_settings()


func _on_gamma_changed(value: float) -> void:
	main_menu.gamma = clampf(value, 0.5, 2.0)
	main_menu.gamma_changed.emit(main_menu.gamma)
	_save_settings()


func _on_vsync_toggled(enabled: bool) -> void:
	main_menu.vsync_enabled = enabled
	var max_fps_spin_box := main_menu.find_child("MaxFpsSpinBox", true, false) as SpinBox
	if max_fps_spin_box != null:
		_set_max_fps_control_enabled(max_fps_spin_box, not enabled)
	_apply_display_settings()
	_save_settings()


func _set_max_fps_control_enabled(spin_box: SpinBox, enabled: bool) -> void:
	spin_box.editable = enabled
	spin_box.focus_mode = Control.FOCUS_ALL if enabled else Control.FOCUS_NONE
	var line_edit := spin_box.get_line_edit()
	line_edit.editable = enabled
	line_edit.focus_mode = Control.FOCUS_ALL if enabled else Control.FOCUS_NONE
	for child in spin_box.find_children("*", "Button", true, false):
		(child as Button).disabled = not enabled
	spin_box.modulate = Color.WHITE if enabled else Color(0.62, 0.62, 0.62, 1.0)


func _on_max_fps_changed(value: float) -> void:
	if main_menu.vsync_enabled:
		var max_fps_spin_box := main_menu.find_child("MaxFpsSpinBox", true, false) as SpinBox
		if max_fps_spin_box != null:
			max_fps_spin_box.set_value_no_signal(main_menu.max_fps)
		return
	main_menu.max_fps = clampi(int(round(value)), 0, 2147483647)
	Engine.max_fps = main_menu.max_fps
	_save_settings()


func _on_fps_toggled(enabled: bool) -> void:
	main_menu.show_fps = enabled
	main_menu.fps_visibility_changed.emit(main_menu.show_fps)
	_save_settings()


func _on_master_volume_changed(value: float) -> void:
	main_menu.master_volume = value
	_apply_audio_settings()
	_save_settings()


func _on_sfx_volume_changed(value: float) -> void:
	main_menu.sfx_volume = clampf(value, 0.0, 1.0)
	_apply_audio_settings()
	_save_settings()


func _on_voice_volume_changed(value: float) -> void:
	main_menu.voice_volume = clampf(value, 0.0, 1.0)
	_apply_audio_settings()
	_save_settings()


func _on_player_name_changed(value: String) -> void:
	main_menu.player_name = value.strip_edges()
	if main_menu.player_name.is_empty():
		main_menu.player_name = "Player"
	_save_settings()


func _on_mouse_sensitivity_changed(value: float) -> void:
	main_menu.mouse_sensitivity = value
	_save_settings()


func _on_zoom_sensitivity_changed(value: float) -> void:
	main_menu.zoom_sensitivity_ratio = clampf(value, 0.0, 2.0)
	_save_settings()


func _on_invert_mouse_toggled(enabled: bool) -> void:
	main_menu.invert_mouse = enabled
	_save_settings()


func _on_mouse_filter_toggled(enabled: bool) -> void:
	main_menu.mouse_filter_enabled = enabled
	_save_settings()


func _apply_display_settings() -> void:
	main_menu.crosshair_size_scale = _get_crosshair_size_scale(main_menu.crosshair_size_index)
	main_menu.crosshair_settings_changed.emit(main_menu.crosshair_color, main_menu.crosshair_size_scale, main_menu.crosshair_translucent, main_menu.crosshair_dynamic)
	if DisplayServer.get_name() != "headless":
		# Keep the desktop's native main_menu.fullscreen mode. The game SubViewport applies
		# the selected 4:3/16:9 aspect inside it without stretching the rendered view.
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if main_menu.fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if main_menu.vsync_enabled else DisplayServer.VSYNC_DISABLED)
		if not main_menu.fullscreen:
			DisplayServer.window_set_size(main_menu.resolution)
	Engine.max_fps = 0 if main_menu.vsync_enabled else main_menu.max_fps
	main_menu.display_settings_changed.emit(main_menu.aspect_ratio, main_menu.resolution, main_menu.fullscreen)


func _ensure_sfx_bus() -> int:
	var bus := AudioServer.get_bus_index("SFX")
	if bus < 0:
		AudioServer.add_bus(AudioServer.bus_count)
		bus = AudioServer.bus_count - 1
		AudioServer.set_bus_name(bus, "SFX")
		AudioServer.set_bus_send(bus, "Master")
	return bus


func _ensure_voice_bus() -> int:
	var bus := AudioServer.get_bus_index("Voice")
	if bus < 0:
		AudioServer.add_bus(AudioServer.bus_count)
		bus = AudioServer.bus_count - 1
		AudioServer.set_bus_name(bus, "Voice")
		AudioServer.set_bus_send(bus, "Master")
	return bus


func _apply_audio_settings() -> void:
	var master_bus := AudioServer.get_bus_index("Master")
	if master_bus >= 0:
		AudioServer.set_bus_volume_db(master_bus, linear_to_db(maxf(main_menu.master_volume, 0.0001)))
	var sfx_bus := _ensure_sfx_bus()
	AudioServer.set_bus_volume_db(sfx_bus, linear_to_db(maxf(main_menu.sfx_volume, 0.0001)))
	var voice_bus := _ensure_voice_bus()
	AudioServer.set_bus_volume_db(voice_bus, linear_to_db(maxf(main_menu.voice_volume, 0.0001)))


func _load_settings() -> void:
	main_menu._config.load(main_menu.SETTINGS_PATH)
	main_menu.player_name = String(main_menu._config.get_value("multiplayer", "player_name", "Player")).strip_edges()
	if main_menu.player_name.is_empty():
		main_menu.player_name = "Player"
	main_menu.crosshair_color_index = clampi(int(main_menu._config.get_value("multiplayer", "crosshair_color_index", 0)), 0, main_menu.CROSSHAIR_COLOR_VALUES.size() - 1)
	if main_menu._config.has_section_key("multiplayer", "crosshair_size_index"):
		var saved_size_index := int(main_menu._config.get_value("multiplayer", "crosshair_size_index", 0))
		var size_version := int(main_menu._config.get_value("multiplayer", "crosshair_size_mode_version", 0))
		main_menu.crosshair_size_index = clampi(saved_size_index + 1, 1, 3) if size_version < 1 else clampi(saved_size_index, 0, main_menu.CROSSHAIR_SIZE_BASES.size() - 1)
	else:
		main_menu.crosshair_size_index = 0
	main_menu.crosshair_translucent = bool(main_menu._config.get_value("multiplayer", "crosshair_translucent", true))
	main_menu.crosshair_dynamic = bool(main_menu._config.get_value("multiplayer", "crosshair_dynamic", true))
	main_menu.weapon_switch_mode = clampi(int(main_menu._config.get_value("advanced", "weapon_switch_mode", 1 if bool(main_menu._config.get_value("advanced", "fast_weapon_switch", false)) else 0)), 0, 2)
	main_menu.fast_weapon_switch = main_menu.weapon_switch_mode == 1
	main_menu.auto_weapon_switch = bool(main_menu._config.get_value("advanced", "auto_weapon_switch", true))
	main_menu.radar_solid = bool(main_menu._config.get_value("advanced", "radar_solid", false))
	main_menu.hud_enabled = bool(main_menu._config.get_value("advanced", "hud_enabled", true))
	main_menu.crosshair_color = main_menu.CROSSHAIR_COLOR_VALUES[main_menu.crosshair_color_index]
	main_menu.crosshair_size_scale = _get_crosshair_size_scale(main_menu.crosshair_size_index)
	main_menu.mouse_sensitivity = clampf(float(main_menu._config.get_value("mouse", "sensitivity", 0.0025)), 0.0005, 0.006)
	main_menu.zoom_sensitivity_ratio = clampf(float(main_menu._config.get_value("mouse", "zoom_sensitivity_ratio", 1.2)), 0.0, 2.0)
	main_menu.invert_mouse = bool(main_menu._config.get_value("mouse", "invert", false))
	main_menu.mouse_filter_enabled = bool(main_menu._config.get_value("mouse", "filter", false))
	main_menu.master_volume = clampf(float(main_menu._config.get_value("audio", "master_volume", 0.8)), 0.0, 1.0)
	main_menu.sfx_volume = clampf(float(main_menu._config.get_value("audio", "sfx_volume", 1.0)), 0.0, 1.0)
	main_menu.voice_volume = clampf(float(main_menu._config.get_value("audio", "voice_volume", 1.0)), 0.0, 1.0)
	main_menu.fullscreen = bool(main_menu._config.get_value("graphics", "fullscreen", false))
	main_menu.vsync_enabled = bool(main_menu._config.get_value("graphics", "vsync", true))
	main_menu.max_fps = clampi(int(main_menu._config.get_value("graphics", "max_fps", 0)), 0, 2147483647)
	main_menu.brightness = clampf(float(main_menu._config.get_value("graphics", "brightness", 1.15)), 0.6, 1.6)
	main_menu.gamma = clampf(float(main_menu._config.get_value("graphics", "gamma", 1.0)), 0.5, 2.0)
	main_menu.show_fps = bool(main_menu._config.get_value("graphics", "show_fps", true))
	main_menu.aspect_ratio = String(main_menu._config.get_value("graphics", "aspect_ratio", "16:9"))
	if main_menu.aspect_ratio not in ["16:9", "4:3"]:
		main_menu.aspect_ratio = "16:9"
	main_menu.resolution = main_menu._config.get_value("graphics", "resolution", Vector2i(1920, 1080))
	var expected_wide := main_menu.resolution.x * 9 == main_menu.resolution.y * 16
	var expected_classic := main_menu.resolution.x * 3 == main_menu.resolution.y * 4
	if (main_menu.aspect_ratio == "16:9" and not expected_wide) or (main_menu.aspect_ratio == "4:3" and not expected_classic):
		main_menu.resolution = Vector2i(1920, 1080) if main_menu.aspect_ratio == "16:9" else Vector2i(1024, 768)
	for rule_key in main_menu.custom_rules:
		main_menu.custom_rules[rule_key] = int(main_menu._config.get_value("match", rule_key, main_menu.custom_rules[rule_key]))
	for action in main_menu.DEFAULT_KEYS:
		var action_name := StringName(action)
		if not InputMap.has_action(action_name):
			InputMap.add_action(action_name)
		var key_code := int(main_menu._config.get_value("controls", action, main_menu.DEFAULT_KEYS[action]))
		InputMap.action_erase_events(action_name)
		var key_event := InputEventKey.new()
		key_event.physical_keycode = key_code
		InputMap.action_add_event(action_name, key_event)


func _save_settings() -> void:
	main_menu._config.set_value("multiplayer", "player_name", main_menu.player_name)
	main_menu._config.set_value("multiplayer", "crosshair_color_index", main_menu.crosshair_color_index)
	main_menu._config.set_value("multiplayer", "crosshair_size_index", main_menu.crosshair_size_index)
	main_menu._config.set_value("multiplayer", "crosshair_size_mode_version", 1)
	main_menu._config.set_value("multiplayer", "crosshair_translucent", main_menu.crosshair_translucent)
	main_menu._config.set_value("multiplayer", "crosshair_dynamic", main_menu.crosshair_dynamic)
	main_menu._config.set_value("advanced", "fast_weapon_switch", main_menu.fast_weapon_switch)
	main_menu._config.set_value("advanced", "weapon_switch_mode", main_menu.weapon_switch_mode)
	main_menu._config.set_value("advanced", "auto_weapon_switch", main_menu.auto_weapon_switch)
	main_menu._config.set_value("advanced", "radar_solid", main_menu.radar_solid)
	main_menu._config.set_value("advanced", "hud_enabled", main_menu.hud_enabled)
	main_menu._config.set_value("mouse", "sensitivity", main_menu.mouse_sensitivity)
	main_menu._config.set_value("mouse", "zoom_sensitivity_ratio", main_menu.zoom_sensitivity_ratio)
	main_menu._config.set_value("mouse", "invert", main_menu.invert_mouse)
	main_menu._config.set_value("mouse", "filter", main_menu.mouse_filter_enabled)
	main_menu._config.set_value("audio", "master_volume", main_menu.master_volume)
	main_menu._config.set_value("audio", "sfx_volume", main_menu.sfx_volume)
	main_menu._config.set_value("audio", "voice_volume", main_menu.voice_volume)
	main_menu._config.set_value("graphics", "fullscreen", main_menu.fullscreen)
	main_menu._config.set_value("graphics", "vsync", main_menu.vsync_enabled)
	main_menu._config.set_value("graphics", "max_fps", main_menu.max_fps)
	main_menu._config.set_value("graphics", "brightness", main_menu.brightness)
	main_menu._config.set_value("graphics", "gamma", main_menu.gamma)
	main_menu._config.set_value("graphics", "show_fps", main_menu.show_fps)
	main_menu._config.set_value("graphics", "resolution", main_menu.resolution)
	main_menu._config.set_value("graphics", "aspect_ratio", main_menu.aspect_ratio)
	for rule_key in main_menu.custom_rules:
		main_menu._config.set_value("match", rule_key, main_menu.custom_rules[rule_key])
	for action in main_menu.DEFAULT_KEYS:
		main_menu._config.set_value("controls", action, _get_key_binding(StringName(action)))
	main_menu._config.save(main_menu.SETTINGS_PATH)
