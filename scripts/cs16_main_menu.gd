extends CanvasLayer
class_name CS16MainMenu
## Main menu, pause overlay and persistent settings using native Godot Controls.

signal start_requested(rules: Dictionary)
signal disconnect_requested
signal fps_visibility_changed(enabled: bool)
signal pause_state_changed(paused: bool)
signal crosshair_settings_changed(color: Color, size_scale: float, translucent: bool, dynamic: bool)
signal gameplay_options_changed(fast_switch: bool, auto_weapon_switch: bool, radar_solid: bool, hud_enabled: bool)
signal change_team_requested
signal display_settings_changed(aspect_ratio: String, resolution: Vector2i, fullscreen: bool)
signal brightness_changed(brightness: float)
signal gamma_changed(gamma: float)
signal gameplay_input_event(event: InputEvent)

const SETTINGS_PATH := "user://cs16_settings.cfg"
const MENU_BACKDROP_SHADER := preload("res://shaders/cs16_menu_backdrop.gdshader")
const MAP_CATALOG := preload("res://scripts/cs16_map_catalog.gd")
const CROSSHAIR_COLOR_NAMES := ["Green", "Red", "Blue", "Yellow", "Ltblue"]
const CROSSHAIR_COLOR_VALUES := [
	Color(50.0 / 255.0, 250.0 / 255.0, 50.0 / 255.0),
	Color(250.0 / 255.0, 50.0 / 255.0, 50.0 / 255.0),
	Color(50.0 / 255.0, 50.0 / 255.0, 250.0 / 255.0),
	Color(250.0 / 255.0, 250.0 / 255.0, 50.0 / 255.0),
	Color(50.0 / 255.0, 250.0 / 255.0, 250.0 / 255.0),
]
const CROSSHAIR_SIZE_NAMES := ["Auto", "Small", "Medium", "Large"]
const CROSSHAIR_SIZE_BASES := [0, 1024, 800, 640]

const DEFAULT_KEYS := {
	"cs_move_forward": KEY_W,
	"cs_move_back": KEY_S,
	"cs_move_left": KEY_A,
	"cs_move_right": KEY_D,
	"cs_jump": KEY_SPACE,
	"cs_crouch": KEY_CTRL,
	"cs_walk": KEY_SHIFT,
	"cs_reload": KEY_R,
	"cs_use": KEY_E,
	"cs_drop": KEY_G,
	"cs_buy_menu": KEY_B,
	"cs_team_menu": KEY_M,
	"cs_scoreboard": KEY_TAB,
	"cs_radio_menu1": KEY_Z,
	"cs_radio_menu2": KEY_X,
	"cs_radio_menu3": KEY_C,
	"cs_cycle_grenade": KEY_V,
	"cs_lastinv": KEY_Q,
	"cs_slot1": KEY_1,
	"cs_slot2": KEY_2,
	"cs_slot3": KEY_3,
	"cs_slot4": KEY_4,
	"cs_slot5": KEY_5,
}

var crosshair_color_index := 0
var crosshair_size_index := 0
var crosshair_translucent := true
var crosshair_dynamic := true
var fast_weapon_switch := false
var weapon_switch_mode := 0
var auto_weapon_switch := true
var radar_solid := false
var hud_enabled := true
var crosshair_color := CROSSHAIR_COLOR_VALUES[0]
var crosshair_size_scale := 1.0
var player_name := "Player"
var mouse_sensitivity := 0.0025
var zoom_sensitivity_ratio := 1.2
var invert_mouse := false
var mouse_filter_enabled := false
var master_volume := 0.8
var sfx_volume := 1.0
var voice_volume := 1.0
var fullscreen := false
var vsync_enabled := true
var show_fps := true
var resolution := Vector2i(1920, 1080)
var aspect_ratio := "16:9"
var brightness := 1.15
var gamma := 1.0
var _aspect_ratio_selector: OptionButton
var _resolution_selector: OptionButton
var game_started := false
var paused := false

var _config := ConfigFile.new()
var _awaiting_action: StringName = &""
var _settings_return_to_pause := false
var _backdrop: ColorRect
var _main_panel: PanelContainer
var _mode_panel: PanelContainer
var _map_selector: OptionButton
var _new_game_tabs: TabContainer
var _custom_panel: PanelContainer
var _pause_panel: PanelContainer
var _settings_panel: PanelContainer
var _settings_body: VBoxContainer
var _settings_pages: Array[VBoxContainer] = []
var _rebind_buttons: Dictionary = {}
var _prompt_label: Label
var custom_rules := {
	"starting_money": 16000,
	"max_money": 16000,
	"round_time": 115,
	"buy_time": 15,
	"round_win_reward": 3250,
	"rounds_to_win": 16,
	"max_rounds": 30,
}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 20
	_load_settings()
	_ensure_sfx_bus()
	_ensure_voice_bus()
	_apply_display_settings()
	_apply_audio_settings()
	_build_ui()


func get_mouse_sensitivity() -> float:
	return mouse_sensitivity


func get_zoom_sensitivity_ratio() -> float:
	return zoom_sensitivity_ratio


func get_invert_mouse() -> bool:
	return invert_mouse


func get_mouse_filter_enabled() -> bool:
	return mouse_filter_enabled


func is_menu_visible() -> bool:
	return not game_started and ((_main_panel != null and _main_panel.visible) or (_mode_panel != null and _mode_panel.visible) or (_custom_panel != null and _custom_panel.visible) or (_settings_panel != null and _settings_panel.visible))


func is_game_paused() -> bool:
	return paused


func mark_game_started() -> void:
	get_tree().paused = false
	game_started = true
	paused = false
	pause_state_changed.emit(false)
	_main_panel.visible = false
	_mode_panel.visible = false
	_custom_panel.visible = false
	_pause_panel.visible = false
	_settings_panel.visible = false
	_backdrop.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func begin_match_setup() -> void:
	_main_panel.visible = false
	_mode_panel.visible = false
	_custom_panel.visible = false
	_settings_panel.visible = false
	_pause_panel.visible = false
	_backdrop.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func toggle_pause() -> void:
	if not game_started:
		return
	paused = not paused
	pause_state_changed.emit(paused)
	_pause_panel.visible = paused
	_settings_panel.visible = false
	_backdrop.visible = paused
	_awaiting_action = &""
	get_tree().paused = paused
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if paused else Input.MOUSE_MODE_CAPTURED


func request_team_change() -> void:
	if not game_started:
		return
	get_tree().paused = false
	paused = false
	pause_state_changed.emit(false)
	_pause_panel.visible = false
	_settings_panel.visible = false
	_backdrop.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	change_team_requested.emit()


func return_to_main_menu() -> void:
	_save_settings()
	get_tree().paused = false
	paused = false
	pause_state_changed.emit(false)
	game_started = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	disconnect_requested.emit()


func show_main_menu() -> void:
	get_tree().paused = false
	paused = false
	pause_state_changed.emit(false)
	game_started = false
	_main_panel.visible = true
	_mode_panel.visible = false
	_custom_panel.visible = false
	_pause_panel.visible = false
	_settings_panel.visible = false
	_backdrop.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var start_button := _main_panel.find_child("StartButton", true, false) as Button
	if start_button != null:
		start_button.grab_focus()


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key_event := event as InputEventKey
	if not key_event.pressed:
		if game_started and not paused:
			# Preserve release events (notably Tab-up) for the gameplay SubViewport.
			gameplay_input_event.emit(event)
			get_viewport().set_input_as_handled()
		return
	if key_event.echo:
		return
	var key_code := int(key_event.physical_keycode if key_event.physical_keycode != 0 else key_event.keycode)
	if not _awaiting_action.is_empty():
		if key_code == KEY_ESCAPE:
			_awaiting_action = &""
			_prompt_label.text = "Нажатие клавиши отменено."
			get_viewport().set_input_as_handled()
			return
		if key_code == 0:
			return
		var action_to_bind := _awaiting_action
		_set_key_binding(action_to_bind, key_code)
		_awaiting_action = &""
		_prompt_label.text = "Настройки сохранены."
		get_viewport().set_input_as_handled()
		return
	if key_code == KEY_ESCAPE:
		# During a live match Escape is owned by the application root, which
		# can reliably receive it while the game SubViewport has keyboard focus.
		if game_started:
			return
		if _settings_panel != null and _settings_panel.visible:
			_close_settings()
			get_viewport().set_input_as_handled()
		elif _custom_panel != null and _custom_panel.visible:
			_back_to_modes()
			get_viewport().set_input_as_handled()
		elif _mode_panel != null and _mode_panel.visible:
			_back_to_main()
			get_viewport().set_input_as_handled()
		elif game_started or not gameplay_input_event.get_connections().is_empty():
			# The match also owns team/model selection before game_started becomes
			# true. Forward Escape there so the first selection can be cancelled.
			if paused or gameplay_input_event.get_connections().is_empty():
				toggle_pause()
			else:
				gameplay_input_event.emit(event)
			get_viewport().set_input_as_handled()
		return
	if game_started and not paused:
		# The match is rendered in a SubViewport. Forward keyboard input from
		# the root viewport so focused hidden/menu Controls cannot swallow slots.
		gameplay_input_event.emit(event)
		get_viewport().set_input_as_handled()


func _build_ui() -> void:
	_backdrop = ColorRect.new()
	_backdrop.name = "MenuBackdrop"
	_backdrop.color = Color.WHITE
	var backdrop_material := ShaderMaterial.new()
	backdrop_material.shader = MENU_BACKDROP_SHADER
	_backdrop.material = backdrop_material
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_backdrop)

	var center := CenterContainer.new()
	center.name = "MenuCenter"
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.add_child(center)

	_main_panel = _make_panel(Vector2(330.0, 300.0))
	_main_panel.name = "MainPanel"
	_main_panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_main_panel.offset_left = 28.0
	_main_panel.offset_top = -322.0
	_main_panel.offset_right = 358.0
	_main_panel.offset_bottom = -22.0
	_main_panel.custom_minimum_size = Vector2(330.0, 300.0)
	var menu_panel_style := StyleBoxFlat.new()
	menu_panel_style.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	menu_panel_style.set_border_width_all(0)
	menu_panel_style.set_content_margin_all(0.0)
	_main_panel.add_theme_stylebox_override("panel", menu_panel_style)
	_backdrop.add_child(_main_panel)

	var main_box := VBoxContainer.new()
	main_box.name = "MainMenuContent"
	main_box.add_theme_constant_override("separation", 5)
	_main_panel.add_child(main_box)

	var start_button := _make_button("NEW GAME", _on_start_pressed, true)
	start_button.name = "StartButton"
	_style_main_menu_button(start_button)
	main_box.add_child(start_button)
	var options_button := _make_button("OPTIONS", _open_settings_from_main)
	options_button.name = "OptionsButton"
	_style_main_menu_button(options_button)
	main_box.add_child(options_button)
	var exit_button := _make_button("QUIT", _exit_game)
	exit_button.name = "ExitButton"
	_style_main_menu_button(exit_button)
	main_box.add_child(exit_button)

	var logo_title := Label.new()
	logo_title.name = "MainMenuLogo"
	logo_title.text = "COUNTER-STRIKE"
	logo_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	logo_title.add_theme_font_size_override("font_size", 25)
	logo_title.add_theme_color_override("font_color", Color(0.92, 0.78, 0.48))
	logo_title.add_theme_constant_override("outline_size", 2)
	main_box.add_child(logo_title)
	var subtitle := Label.new()
	subtitle.text = "MEMORIES"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	subtitle.add_theme_font_size_override("font_size", 12)
	subtitle.add_theme_color_override("font_color", Color(0.82, 0.84, 0.86))
	main_box.add_child(subtitle)
	var footer := Label.new()
	footer.text = "GODOT 4.8  •  CLASSIC CS 1.6 EXPERIENCE"
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	footer.add_theme_font_size_override("font_size", 9)
	footer.add_theme_color_override("font_color", Color(0.52, 0.56, 0.60))
	main_box.add_child(footer)
	_build_mode_panels(center)

	_pause_panel = _make_panel(Vector2(400.0, 270.0))
	_pause_panel.name = "PausePanel"
	center.add_child(_pause_panel)
	var pause_box := VBoxContainer.new()
	pause_box.add_theme_constant_override("separation", 12)
	_pause_panel.add_child(pause_box)
	var pause_title := Label.new()
	pause_title.text = "GAME MENU"
	pause_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pause_title.add_theme_font_size_override("font_size", 26)
	pause_box.add_child(pause_title)
	pause_box.add_child(_make_button("RESUME GAME", toggle_pause, true))
	pause_box.add_child(_make_button("OPTIONS", _open_settings_from_pause))
	var change_team_button := _make_button("CHANGE TEAM", request_team_change)
	change_team_button.name = "ChangeTeamButton"
	pause_box.add_child(change_team_button)
	var pause_main_menu_button := _make_button("DISCONNECT", return_to_main_menu)
	pause_main_menu_button.name = "PauseMainMenuButton"
	pause_box.add_child(pause_main_menu_button)
	var pause_exit_button := _make_button("QUIT", _exit_game)
	pause_exit_button.name = "PauseExitButton"
	pause_box.add_child(pause_exit_button)
	_pause_panel.visible = false

	_settings_panel = _make_panel(Vector2(650.0, 560.0))
	_settings_panel.name = "SettingsPanel"
	center.add_child(_settings_panel)
	var settings_root := VBoxContainer.new()
	settings_root.add_theme_constant_override("separation", 10)
	_settings_panel.add_child(settings_root)
	var settings_header := HBoxContainer.new()
	settings_root.add_child(settings_header)
	var settings_title := Label.new()
	settings_title.text = "НАСТРОЙКИ"
	settings_title.add_theme_font_size_override("font_size", 24)
	settings_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	settings_header.add_child(settings_title)
	settings_header.add_child(_make_button("НАЗАД", _close_settings))
	var settings_tabs := TabContainer.new()
	settings_tabs.name = "OptionsTabs"
	settings_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	settings_root.add_child(settings_tabs)
	_settings_pages.clear()
	for tab_name in ["Multiplayer", "Keyboard", "Mouse", "Audio", "Video", "Advanced", "Voice"]:
		var page_scroll := ScrollContainer.new()
		page_scroll.name = tab_name
		page_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		settings_tabs.add_child(page_scroll)
		var page_body := VBoxContainer.new()
		page_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		page_body.add_theme_constant_override("separation", 10)
		page_scroll.add_child(page_body)
		_settings_pages.append(page_body)
	_settings_body = _settings_pages[0]
	_prompt_label = Label.new()
	_prompt_label.text = "Изменения сохраняются автоматически."
	_prompt_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	settings_root.add_child(_prompt_label)
	_build_settings_content()
	_settings_panel.visible = false
	start_button.grab_focus()


func _style_main_menu_button(button: Button) -> void:
	button.custom_minimum_size = Vector2(300.0, 34.0)
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.add_theme_font_size_override("font_size", 17)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.025, 0.04, 0.06, 0.12)
	normal.set_border_width_all(0)
	normal.content_margin_left = 12.0
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.22, 0.29, 0.34, 0.58)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", hover)
	button.add_theme_stylebox_override("focus", hover)


func _build_mode_panels(center: Control) -> void:
	_mode_panel = _make_panel(Vector2(640.0, 520.0))
	_mode_panel.name = "CreateServerPanel"
	center.add_child(_mode_panel)
	var root_box := VBoxContainer.new()
	root_box.add_theme_constant_override("separation", 12)
	_mode_panel.add_child(root_box)
	var server_title := Label.new()
	server_title.text = "CREATE SERVER"
	server_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	server_title.add_theme_font_size_override("font_size", 25)
	root_box.add_child(server_title)

	_new_game_tabs = TabContainer.new()
	_new_game_tabs.name = "NewGameTabs"
	_new_game_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_box.add_child(_new_game_tabs)

	var server_scroll := ScrollContainer.new()
	server_scroll.name = "Server"
	server_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_new_game_tabs.add_child(server_scroll)
	var server_page := VBoxContainer.new()
	server_page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	server_page.add_theme_constant_override("separation", 12)
	server_scroll.add_child(server_page)
	var map_row := HBoxContainer.new()
	server_page.add_child(map_row)
	var map_label := Label.new()
	map_label.text = "Map"
	map_label.custom_minimum_size = Vector2(100.0, 0.0)
	map_row.add_child(map_label)
	_map_selector = OptionButton.new()
	_map_selector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for map_definition in MAP_CATALOG.get_available_definitions():
		var item_index := _map_selector.item_count
		_map_selector.add_item(map_definition.display_name)
		_map_selector.set_item_metadata(item_index, String(map_definition.map_id))
	if _map_selector.item_count > 0:
		_map_selector.select(0)
	else:
		_map_selector.add_item("No maps available")
		_map_selector.set_item_metadata(0, "")
		_map_selector.set_item_disabled(0, true)
	map_row.add_child(_map_selector)
	var local_note := Label.new()
	local_note.text = "Локальный матч на выбранной карте. Сетевой сервер, пароль и дополнительные игроки пока не поддерживаются."
	local_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	server_page.add_child(local_note)

	var game_scroll := ScrollContainer.new()
	game_scroll.name = "Game"
	game_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_new_game_tabs.add_child(game_scroll)
	var game_page := VBoxContainer.new()
	game_page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	game_page.add_theme_constant_override("separation", 12)
	game_scroll.add_child(game_page)
	_add_custom_rule_slider(game_page, "Стартовые деньги", "starting_money", 800, 16000, 800)
	_add_custom_rule_slider(game_page, "Максимум денег", "max_money", 16000, 65000, 1000)
	_add_custom_rule_slider(game_page, "Время раунда (сек.)", "round_time", 30, 180, 15)
	_add_custom_rule_slider(game_page, "Время покупки (сек.)", "buy_time", 5, 60, 5)
	_add_custom_rule_slider(game_page, "Награда за победу", "round_win_reward", 1000, 5000, 250)
	_add_custom_rule_slider(game_page, "Побед для матча", "rounds_to_win", 1, 16, 1)
	_add_custom_rule_slider(game_page, "Максимум раундов", "max_rounds", 1, 30, 1)

	var cpu_scroll := ScrollContainer.new()
	cpu_scroll.name = "CPU Player Options"
	cpu_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_new_game_tabs.add_child(cpu_scroll)
	var cpu_page := VBoxContainer.new()
	cpu_page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cpu_scroll.add_child(cpu_page)
	var cpu_note := Label.new()
	cpu_note.text = "Боты пока не реализованы. Эта вкладка не создаёт фиктивных игроков и не меняет состав матча."
	cpu_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cpu_page.add_child(cpu_note)

	var footer := HBoxContainer.new()
	root_box.add_child(footer)
	var start_server_button := _make_button("START", _start_custom_match, true)
	start_server_button.name = "StartServerButton"
	start_server_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(start_server_button)
	footer.add_child(_make_button("CANCEL", _back_to_main))
	_mode_panel.visible = false

	_custom_panel = _make_panel(Vector2(650.0, 560.0))
	_custom_panel.name = "CustomPanel"
	_custom_panel.visible = false
	center.add_child(_custom_panel)

func _add_custom_rule_slider(parent: VBoxContainer, label_text: String, rule_key: String,
		minimum: int, maximum: int, step: int) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var label := Label.new()
	label.text = label_text
	label.custom_minimum_size = Vector2(190.0, 0.0)
	row.add_child(label)
	var slider := HSlider.new()
	slider.name = "RuleSlider_%s" % rule_key
	slider.min_value = minimum
	slider.max_value = maximum
	slider.step = step
	slider.value = int(custom_rules[rule_key])
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.value_changed.connect(_set_custom_rule.bind(rule_key))
	row.add_child(slider)
	var value_label := Label.new()
	value_label.custom_minimum_size = Vector2(58.0, 0.0)
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value_label.text = str(int(custom_rules[rule_key]))
	row.add_child(value_label)
	slider.value_changed.connect(func(value: float) -> void:
		value_label.text = str(int(round(value)))
	)


func _set_custom_rule(value: float, rule_key: String) -> void:
	custom_rules[rule_key] = int(round(value))
	_save_settings()


func _noop() -> void:
	pass


func _build_settings_content() -> void:
	for page in _settings_pages:
		for child in page.get_children():
			page.remove_child(child)
			child.queue_free()
	_rebind_buttons.clear()

	_settings_body = _settings_pages[0]
	_add_section_title("MULTIPLAYER")
	var player_name_row := HBoxContainer.new()
	_settings_body.add_child(player_name_row)
	var player_name_label := Label.new()
	player_name_label.text = "Имя игрока"
	player_name_label.custom_minimum_size = Vector2(150.0, 0.0)
	player_name_row.add_child(player_name_label)
	var player_name_input := LineEdit.new()
	player_name_input.name = "PlayerNameInput"
	player_name_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	player_name_input.max_length = 24
	player_name_input.text = player_name
	player_name_input.text_changed.connect(_on_player_name_changed)
	player_name_row.add_child(player_name_input)
	var multiplayer_note := Label.new()
	multiplayer_note.text = "Имя отображается в локальной таблице результатов. Сетевые параметры пока недоступны."
	multiplayer_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_settings_body.add_child(multiplayer_note)

	_add_section_title("ПРИЦЕЛ")
	var crosshair_color_row := HBoxContainer.new()
	_settings_body.add_child(crosshair_color_row)
	var crosshair_color_label := Label.new()
	crosshair_color_label.text = "Цвет прицела"
	crosshair_color_label.custom_minimum_size = Vector2(150.0, 0.0)
	crosshair_color_row.add_child(crosshair_color_label)
	var crosshair_color_selector := OptionButton.new()
	crosshair_color_selector.name = "CrosshairColorSelector"
	crosshair_color_selector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for color_name in CROSSHAIR_COLOR_NAMES:
		crosshair_color_selector.add_item(color_name)
	crosshair_color_selector.select(crosshair_color_index)
	crosshair_color_selector.item_selected.connect(_on_crosshair_color_selected)
	crosshair_color_row.add_child(crosshair_color_selector)

	var crosshair_size_row := HBoxContainer.new()
	_settings_body.add_child(crosshair_size_row)
	var crosshair_size_label := Label.new()
	crosshair_size_label.text = "Размер прицела"
	crosshair_size_label.custom_minimum_size = Vector2(150.0, 0.0)
	crosshair_size_row.add_child(crosshair_size_label)
	var crosshair_size_selector := OptionButton.new()
	crosshair_size_selector.name = "CrosshairSizeSelector"
	crosshair_size_selector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for size_name in CROSSHAIR_SIZE_NAMES:
		crosshair_size_selector.add_item(size_name)
	crosshair_size_selector.select(crosshair_size_index)
	crosshair_size_selector.item_selected.connect(_on_crosshair_size_selected)
	crosshair_size_row.add_child(crosshair_size_selector)

	var crosshair_translucent_toggle := CheckButton.new()
	crosshair_translucent_toggle.name = "CrosshairTranslucentToggle"
	crosshair_translucent_toggle.text = "Полупрозрачный прицел"
	crosshair_translucent_toggle.button_pressed = crosshair_translucent
	crosshair_translucent_toggle.toggled.connect(_on_crosshair_translucent_toggled)
	_settings_body.add_child(crosshair_translucent_toggle)
	var crosshair_dynamic_toggle := CheckButton.new()
	crosshair_dynamic_toggle.name = "CrosshairDynamicToggle"
	crosshair_dynamic_toggle.text = "Динамический прицел"
	crosshair_dynamic_toggle.button_pressed = crosshair_dynamic
	crosshair_dynamic_toggle.toggled.connect(_on_crosshair_dynamic_toggled)
	_settings_body.add_child(crosshair_dynamic_toggle)

	_settings_body = _settings_pages[4]
	_add_section_title("ГРАФИКА")
	var fullscreen_toggle := CheckButton.new()
	fullscreen_toggle.text = "Полноэкранный режим"
	fullscreen_toggle.button_pressed = fullscreen
	fullscreen_toggle.toggled.connect(_on_fullscreen_toggled)
	_settings_body.add_child(fullscreen_toggle)
	var aspect_row := HBoxContainer.new()
	_settings_body.add_child(aspect_row)
	var aspect_label := Label.new()
	aspect_label.text = "Формат экрана"
	aspect_label.custom_minimum_size = Vector2(170.0, 0.0)
	aspect_row.add_child(aspect_label)
	_aspect_ratio_selector = OptionButton.new()
	_aspect_ratio_selector.name = "AspectRatioSelector"
	_aspect_ratio_selector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_aspect_ratio_selector.add_item("16:9")
	_aspect_ratio_selector.add_item("4:3")
	_aspect_ratio_selector.select(0 if aspect_ratio == "16:9" else 1)
	_aspect_ratio_selector.item_selected.connect(_on_aspect_ratio_selected)
	aspect_row.add_child(_aspect_ratio_selector)

	var resolution_row := HBoxContainer.new()
	_settings_body.add_child(resolution_row)
	var resolution_label := Label.new()
	resolution_label.text = "Разрешение окна"
	resolution_label.custom_minimum_size = Vector2(170.0, 0.0)
	resolution_row.add_child(resolution_label)
	_resolution_selector = OptionButton.new()
	_resolution_selector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_populate_resolution_selector()
	_resolution_selector.item_selected.connect(_on_resolution_selected)
	_resolution_selector.disabled = fullscreen
	resolution_row.add_child(_resolution_selector)
	_add_slider_row("Яркость", brightness, 0.6, 1.6, 0.01, _on_brightness_changed)
	_add_slider_row("Гамма", gamma, 0.5, 2.0, 0.01, _on_gamma_changed)
	var vsync_toggle := CheckButton.new()
	vsync_toggle.text = "Вертикальная синхронизация"
	vsync_toggle.button_pressed = vsync_enabled
	vsync_toggle.toggled.connect(_on_vsync_toggled)
	_settings_body.add_child(vsync_toggle)
	var fps_toggle := CheckButton.new()
	fps_toggle.text = "Показывать FPS"
	fps_toggle.button_pressed = show_fps
	fps_toggle.toggled.connect(_on_fps_toggled)
	_settings_body.add_child(fps_toggle)

	_settings_body = _settings_pages[3]
	_add_section_title("ЗВУК")
	_add_slider_row("Общая громкость", master_volume, 0.0, 1.0, 0.01, _on_master_volume_changed)
	_add_slider_row("Игровые эффекты", sfx_volume, 0.0, 1.0, 0.01, _on_sfx_volume_changed)

	_settings_body = _settings_pages[2]
	_add_section_title("МЫШЬ")
	_add_slider_row("Чувствительность", mouse_sensitivity, 0.0005, 0.006, 0.0001, _on_mouse_sensitivity_changed)
	_add_slider_row("Чувствительность при увеличении", zoom_sensitivity_ratio, 0.0, 2.0, 0.01, _on_zoom_sensitivity_changed)
	var invert_toggle := CheckButton.new()
	invert_toggle.text = "Инвертировать вертикальную ось"
	invert_toggle.button_pressed = invert_mouse
	invert_toggle.toggled.connect(_on_invert_mouse_toggled)
	_settings_body.add_child(invert_toggle)
	var filter_toggle := CheckButton.new()
	filter_toggle.text = "Mouse Filter (сглаживание)"
	filter_toggle.button_pressed = mouse_filter_enabled
	filter_toggle.toggled.connect(_on_mouse_filter_toggled)
	_settings_body.add_child(filter_toggle)

	_settings_body = _settings_pages[1]
	_add_section_title("УПРАВЛЕНИЕ")
	for action in DEFAULT_KEYS:
		var row := HBoxContainer.new()
		_settings_body.add_child(row)
		var action_label := Label.new()
		action_label.text = _action_label(action)
		action_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(action_label)
		var rebind := Button.new()
		rebind.custom_minimum_size = Vector2(120.0, 32.0)
		rebind.text = _key_name(_get_key_binding(action))
		rebind.pressed.connect(_begin_rebind.bind(StringName(action)))
		row.add_child(rebind)
		_rebind_buttons[StringName(action)] = rebind

	_settings_body = _settings_pages[5]
	_add_section_title("РАСШИРЕННЫЕ НАСТРОЙКИ")
	var fast_switch_mode := OptionButton.new()
	fast_switch_mode.name = "FastWeaponSwitchMode"
	fast_switch_mode.add_item("0 — выбор с подтверждением", 0)
	fast_switch_mode.add_item("1 — мгновенное переключение", 1)
	fast_switch_mode.add_item("2 — быстро по цифрам, колесо с подтверждением", 2)
	fast_switch_mode.select(clampi(weapon_switch_mode, 0, 2))
	fast_switch_mode.item_selected.connect(_on_weapon_switch_mode_selected)
	_settings_body.add_child(fast_switch_mode)
	var auto_switch_toggle := CheckButton.new()
	auto_switch_toggle.name = "AutoWeaponSwitchToggle"
	auto_switch_toggle.text = "Автопереключение на подобранное оружие"
	auto_switch_toggle.button_pressed = auto_weapon_switch
	auto_switch_toggle.toggled.connect(_on_auto_weapon_switch_toggled)
	_settings_body.add_child(auto_switch_toggle)
	var radar_solid_toggle := CheckButton.new()
	radar_solid_toggle.name = "RadarSolidToggle"
	radar_solid_toggle.text = "Непрозрачный радар"
	radar_solid_toggle.button_pressed = radar_solid
	radar_solid_toggle.toggled.connect(_on_radar_solid_toggled)
	_settings_body.add_child(radar_solid_toggle)
	var hud_toggle := CheckButton.new()
	hud_toggle.name = "HudEnabledToggle"
	hud_toggle.text = "Показывать HUD"
	hud_toggle.button_pressed = hud_enabled
	hud_toggle.toggled.connect(_on_hud_enabled_toggled)
	_settings_body.add_child(hud_toggle)

	_settings_body = _settings_pages[6]
	_add_section_title("ГОЛОСОВАЯ СВЯЗЬ")
	_add_slider_row("Громкость радио-команд", voice_volume, 0.0, 1.0, 0.01, _on_voice_volume_changed)
	var voice_note := Label.new()
	voice_note.text = "Регулирует громкость голосовых команд Z / X / C. Голосовой чат и микрофон пока не реализованы."
	voice_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_settings_body.add_child(voice_note)

func _add_section_title(value: String) -> void:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", 15)
	label.add_theme_color_override("font_color", Color(0.92, 0.78, 0.48))
	_settings_body.add_child(label)


func _add_slider_row(label_text: String, current: float, minimum: float, maximum: float,
		step: float, callback: Callable) -> void:
	var row := HBoxContainer.new()
	_settings_body.add_child(row)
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


func _make_panel(minimum_size: Vector2) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = minimum_size
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.055, 0.07, 0.085, 0.98)
	style.border_color = Color(0.55, 0.43, 0.25, 0.95)
	style.set_border_width_all(2)
	style.set_corner_radius_all(3)
	style.content_margin_left = 24.0
	style.content_margin_right = 24.0
	style.content_margin_top = 20.0
	style.content_margin_bottom = 20.0
	panel.add_theme_stylebox_override("panel", style)
	return panel


func _make_button(label_text: String, callback: Callable, primary: bool = false) -> Button:
	var button := Button.new()
	button.text = label_text
	button.custom_minimum_size = Vector2(0.0, 42.0)
	button.focus_mode = Control.FOCUS_ALL
	button.add_theme_font_size_override("font_size", 16)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.12, 0.15, 0.18) if not primary else Color(0.30, 0.24, 0.13)
	normal.border_color = Color(0.34, 0.38, 0.40) if not primary else Color(0.76, 0.58, 0.29)
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(2)
	normal.content_margin_top = 8.0
	normal.content_margin_bottom = 8.0
	button.add_theme_stylebox_override("normal", normal)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.20, 0.23, 0.25) if not primary else Color(0.40, 0.31, 0.16)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", hover)
	button.pressed.connect(callback)
	return button


func _on_start_pressed() -> void:
	_main_panel.visible = false
	_mode_panel.visible = true
	_custom_panel.visible = false
	var start_button := _mode_panel.find_child("StartServerButton", true, false) as Button
	if start_button != null:
		start_button.grab_focus()


func _start_classic_match() -> void:
	_start_custom_match()


func _open_custom_rules() -> void:
	_mode_panel.visible = true
	_custom_panel.visible = false
	if _new_game_tabs != null:
		_new_game_tabs.current_tab = 1


func _start_custom_match() -> void:
	if _map_selector == null or _map_selector.selected < 0:
		return
	_mode_panel.visible = false
	_custom_panel.visible = false
	_save_settings()
	var rules := custom_rules.duplicate(true)
	rules["mode"] = "custom"
	rules["map"] = str(_map_selector.get_item_metadata(_map_selector.selected))
	rules["player_name"] = player_name
	start_requested.emit(rules)


func _back_to_main() -> void:
	_mode_panel.visible = false
	_custom_panel.visible = false
	_main_panel.visible = true


func _back_to_modes() -> void:
	_custom_panel.visible = false
	_mode_panel.visible = true


func _open_settings_from_main() -> void:
	_settings_return_to_pause = false
	_main_panel.visible = false
	_mode_panel.visible = false
	_custom_panel.visible = false
	_pause_panel.visible = false
	_settings_panel.visible = true
	_build_settings_content()


func _open_settings_from_pause() -> void:
	_settings_return_to_pause = true
	_pause_panel.visible = false
	_settings_panel.visible = true
	_build_settings_content()


func _close_settings() -> void:
	_settings_panel.visible = false
	_awaiting_action = &""
	if _settings_return_to_pause:
		_pause_panel.visible = paused
	else:
		_main_panel.visible = true


func _begin_rebind(action: StringName) -> void:
	_awaiting_action = action
	_prompt_label.text = "Нажмите новую клавишу для «%s» или Esc для отмены." % _action_label(action)


func _set_key_binding(action: StringName, key_code: int) -> void:
	var previous_key := _get_key_binding(action)
	var conflicting_action: StringName = &""
	for action_name in DEFAULT_KEYS.keys():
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
	_config.set_value("controls", String(action), key_code)
	_save_settings()
	var button: Button = _rebind_buttons.get(action, null)
	if button != null:
		button.text = _key_name(key_code)


func _get_key_binding(action: StringName) -> int:
	if not InputMap.has_action(action):
		return int(DEFAULT_KEYS.get(String(action), KEY_NONE))
	for event in InputMap.action_get_events(action):
		if event is InputEventKey:
			var key_event := event as InputEventKey
			return int(key_event.physical_keycode if key_event.physical_keycode != 0 else key_event.keycode)
	return int(DEFAULT_KEYS.get(String(action), KEY_NONE))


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
		"color": crosshair_color,
		"size_scale": crosshair_size_scale,
		"translucent": crosshair_translucent,
		"dynamic": crosshair_dynamic,
	}


func _on_crosshair_color_selected(index: int) -> void:
	if index < 0 or index >= CROSSHAIR_COLOR_VALUES.size():
		return
	crosshair_color_index = index
	crosshair_color = CROSSHAIR_COLOR_VALUES[index]
	_save_settings()
	crosshair_settings_changed.emit(crosshair_color, crosshair_size_scale, crosshair_translucent, crosshair_dynamic)


func _get_crosshair_size_scale(index: int) -> float:
	var viewport_size := get_viewport().get_visible_rect().size
	var target_aspect := 4.0 / 3.0 if aspect_ratio == "4:3" else 16.0 / 9.0
	var screen_width := minf(viewport_size.x, viewport_size.y * target_aspect)
	var scale_base := int(CROSSHAIR_SIZE_BASES[index])
	if index == 0:
		# GoldSrc's Auto mode chooses a different scale base at 800/1024px.
		scale_base = 640 if screen_width >= 1024.0 else (800 if screen_width >= 800.0 else 1024)
	return screen_width / float(scale_base)


func _on_crosshair_size_selected(index: int) -> void:
	if index < 0 or index >= CROSSHAIR_SIZE_BASES.size():
		return
	crosshair_size_index = index
	crosshair_size_scale = _get_crosshair_size_scale(index)
	_save_settings()
	crosshair_settings_changed.emit(crosshair_color, crosshair_size_scale, crosshair_translucent, crosshair_dynamic)


func _on_crosshair_translucent_toggled(enabled: bool) -> void:
	crosshair_translucent = enabled
	_save_settings()
	crosshair_settings_changed.emit(crosshair_color, crosshair_size_scale, crosshair_translucent, crosshair_dynamic)


func _on_crosshair_dynamic_toggled(enabled: bool) -> void:
	crosshair_dynamic = enabled
	_save_settings()
	crosshair_settings_changed.emit(crosshair_color, crosshair_size_scale, crosshair_translucent, crosshair_dynamic)


func _on_fast_weapon_switch_toggled(enabled: bool) -> void:
	_on_weapon_switch_mode_selected(1 if enabled else 0)


func _on_weapon_switch_mode_selected(mode: int) -> void:
	weapon_switch_mode = clampi(mode, 0, 2)
	fast_weapon_switch = weapon_switch_mode == 1
	_save_settings()
	_emit_gameplay_options_changed()


func _on_auto_weapon_switch_toggled(enabled: bool) -> void:
	auto_weapon_switch = enabled
	_save_settings()
	_emit_gameplay_options_changed()


func _on_radar_solid_toggled(enabled: bool) -> void:
	radar_solid = enabled
	_save_settings()
	_emit_gameplay_options_changed()


func _on_hud_enabled_toggled(enabled: bool) -> void:
	hud_enabled = enabled
	_save_settings()
	_emit_gameplay_options_changed()


func _emit_gameplay_options_changed() -> void:
	gameplay_options_changed.emit(fast_weapon_switch, auto_weapon_switch, radar_solid, hud_enabled)


func _populate_resolution_selector() -> void:
	if _resolution_selector == null:
		return
	_resolution_selector.clear()
	var sizes: Array = (
		[Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(2560, 1440)]
		if aspect_ratio == "16:9"
		else [Vector2i(800, 600), Vector2i(1024, 768), Vector2i(1280, 960), Vector2i(1600, 1200)]
	)
	var matching_index := -1
	for index in range(sizes.size()):
		var size: Vector2i = sizes[index]
		_resolution_selector.add_item("%d × %d" % [size.x, size.y])
		if size == resolution:
			matching_index = index
	if matching_index >= 0:
		_resolution_selector.select(matching_index)
	else:
		var default_index := 2 if aspect_ratio == "16:9" else 1
		_resolution_selector.select(default_index)
		resolution = sizes[default_index]


func _on_aspect_ratio_selected(index: int) -> void:
	aspect_ratio = "16:9" if index == 0 else "4:3"
	_populate_resolution_selector()
	_apply_display_settings()
	_save_settings()


func _on_resolution_selected(index: int) -> void:
	var sizes: Array = (
		[Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(2560, 1440)]
		if aspect_ratio == "16:9"
		else [Vector2i(800, 600), Vector2i(1024, 768), Vector2i(1280, 960), Vector2i(1600, 1200)]
	)
	if index < 0 or index >= sizes.size():
		return
	resolution = sizes[index]
	_apply_display_settings()
	_save_settings()


func _on_fullscreen_toggled(enabled: bool) -> void:
	fullscreen = enabled
	if _resolution_selector != null:
		_resolution_selector.disabled = fullscreen
	_apply_display_settings()
	_save_settings()



func _on_brightness_changed(value: float) -> void:
	brightness = clampf(value, 0.6, 1.6)
	brightness_changed.emit(brightness)
	_save_settings()

func _on_gamma_changed(value: float) -> void:
	gamma = clampf(value, 0.5, 2.0)
	gamma_changed.emit(gamma)
	_save_settings()


func _on_vsync_toggled(enabled: bool) -> void:
	vsync_enabled = enabled
	_apply_display_settings()
	_save_settings()


func _on_fps_toggled(enabled: bool) -> void:
	show_fps = enabled
	fps_visibility_changed.emit(show_fps)
	_save_settings()


func _on_master_volume_changed(value: float) -> void:
	master_volume = value
	_apply_audio_settings()
	_save_settings()


func _on_sfx_volume_changed(value: float) -> void:
	sfx_volume = clampf(value, 0.0, 1.0)
	_apply_audio_settings()
	_save_settings()


func _on_voice_volume_changed(value: float) -> void:
	voice_volume = clampf(value, 0.0, 1.0)
	_apply_audio_settings()
	_save_settings()


func _on_player_name_changed(value: String) -> void:
	player_name = value.strip_edges()
	if player_name.is_empty():
		player_name = "Player"
	_save_settings()


func _on_mouse_sensitivity_changed(value: float) -> void:
	mouse_sensitivity = value
	_save_settings()


func _on_zoom_sensitivity_changed(value: float) -> void:
	zoom_sensitivity_ratio = clampf(value, 0.0, 2.0)
	_save_settings()


func _on_invert_mouse_toggled(enabled: bool) -> void:
	invert_mouse = enabled
	_save_settings()


func _on_mouse_filter_toggled(enabled: bool) -> void:
	mouse_filter_enabled = enabled
	_save_settings()


func _apply_display_settings() -> void:
	crosshair_size_scale = _get_crosshair_size_scale(crosshair_size_index)
	crosshair_settings_changed.emit(crosshair_color, crosshair_size_scale, crosshair_translucent, crosshair_dynamic)
	if DisplayServer.get_name() != "headless":
		# Keep the desktop's native fullscreen mode. The game SubViewport applies
		# the selected 4:3/16:9 aspect inside it without stretching the rendered view.
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync_enabled else DisplayServer.VSYNC_DISABLED)
		if not fullscreen:
			DisplayServer.window_set_size(resolution)
	display_settings_changed.emit(aspect_ratio, resolution, fullscreen)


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
		AudioServer.set_bus_volume_db(master_bus, linear_to_db(maxf(master_volume, 0.0001)))
	var sfx_bus := _ensure_sfx_bus()
	AudioServer.set_bus_volume_db(sfx_bus, linear_to_db(maxf(sfx_volume, 0.0001)))
	var voice_bus := _ensure_voice_bus()
	AudioServer.set_bus_volume_db(voice_bus, linear_to_db(maxf(voice_volume, 0.0001)))


func _load_settings() -> void:
	_config.load(SETTINGS_PATH)
	player_name = String(_config.get_value("multiplayer", "player_name", "Player")).strip_edges()
	if player_name.is_empty():
		player_name = "Player"
	crosshair_color_index = clampi(int(_config.get_value("multiplayer", "crosshair_color_index", 0)), 0, CROSSHAIR_COLOR_VALUES.size() - 1)
	if _config.has_section_key("multiplayer", "crosshair_size_index"):
		var saved_size_index := int(_config.get_value("multiplayer", "crosshair_size_index", 0))
		var size_version := int(_config.get_value("multiplayer", "crosshair_size_mode_version", 0))
		crosshair_size_index = clampi(saved_size_index + 1, 1, 3) if size_version < 1 else clampi(saved_size_index, 0, CROSSHAIR_SIZE_BASES.size() - 1)
	else:
		crosshair_size_index = 0
	crosshair_translucent = bool(_config.get_value("multiplayer", "crosshair_translucent", true))
	crosshair_dynamic = bool(_config.get_value("multiplayer", "crosshair_dynamic", true))
	weapon_switch_mode = clampi(int(_config.get_value("advanced", "weapon_switch_mode", 1 if bool(_config.get_value("advanced", "fast_weapon_switch", false)) else 0)), 0, 2)
	fast_weapon_switch = weapon_switch_mode == 1
	auto_weapon_switch = bool(_config.get_value("advanced", "auto_weapon_switch", true))
	radar_solid = bool(_config.get_value("advanced", "radar_solid", false))
	hud_enabled = bool(_config.get_value("advanced", "hud_enabled", true))
	crosshair_color = CROSSHAIR_COLOR_VALUES[crosshair_color_index]
	crosshair_size_scale = _get_crosshair_size_scale(crosshair_size_index)
	mouse_sensitivity = clampf(float(_config.get_value("mouse", "sensitivity", 0.0025)), 0.0005, 0.006)
	zoom_sensitivity_ratio = clampf(float(_config.get_value("mouse", "zoom_sensitivity_ratio", 1.2)), 0.0, 2.0)
	invert_mouse = bool(_config.get_value("mouse", "invert", false))
	mouse_filter_enabled = bool(_config.get_value("mouse", "filter", false))
	master_volume = clampf(float(_config.get_value("audio", "master_volume", 0.8)), 0.0, 1.0)
	sfx_volume = clampf(float(_config.get_value("audio", "sfx_volume", 1.0)), 0.0, 1.0)
	voice_volume = clampf(float(_config.get_value("audio", "voice_volume", 1.0)), 0.0, 1.0)
	fullscreen = bool(_config.get_value("graphics", "fullscreen", false))
	vsync_enabled = bool(_config.get_value("graphics", "vsync", true))
	brightness = clampf(float(_config.get_value("graphics", "brightness", 1.15)), 0.6, 1.6)
	gamma = clampf(float(_config.get_value("graphics", "gamma", 1.0)), 0.5, 2.0)
	show_fps = bool(_config.get_value("graphics", "show_fps", true))
	aspect_ratio = String(_config.get_value("graphics", "aspect_ratio", "16:9"))
	if aspect_ratio not in ["16:9", "4:3"]:
		aspect_ratio = "16:9"
	resolution = _config.get_value("graphics", "resolution", Vector2i(1920, 1080))
	var expected_wide := resolution.x * 9 == resolution.y * 16
	var expected_classic := resolution.x * 3 == resolution.y * 4
	if (aspect_ratio == "16:9" and not expected_wide) or (aspect_ratio == "4:3" and not expected_classic):
		resolution = Vector2i(1920, 1080) if aspect_ratio == "16:9" else Vector2i(1024, 768)
	for rule_key in custom_rules:
		custom_rules[rule_key] = int(_config.get_value("match", rule_key, custom_rules[rule_key]))
	for action in DEFAULT_KEYS:
		var action_name := StringName(action)
		if not InputMap.has_action(action_name):
			InputMap.add_action(action_name)
		var key_code := int(_config.get_value("controls", action, DEFAULT_KEYS[action]))
		InputMap.action_erase_events(action_name)
		var key_event := InputEventKey.new()
		key_event.physical_keycode = key_code
		InputMap.action_add_event(action_name, key_event)


func _save_settings() -> void:
	_config.set_value("multiplayer", "player_name", player_name)
	_config.set_value("multiplayer", "crosshair_color_index", crosshair_color_index)
	_config.set_value("multiplayer", "crosshair_size_index", crosshair_size_index)
	_config.set_value("multiplayer", "crosshair_size_mode_version", 1)
	_config.set_value("multiplayer", "crosshair_translucent", crosshair_translucent)
	_config.set_value("multiplayer", "crosshair_dynamic", crosshair_dynamic)
	_config.set_value("advanced", "fast_weapon_switch", fast_weapon_switch)
	_config.set_value("advanced", "weapon_switch_mode", weapon_switch_mode)
	_config.set_value("advanced", "auto_weapon_switch", auto_weapon_switch)
	_config.set_value("advanced", "radar_solid", radar_solid)
	_config.set_value("advanced", "hud_enabled", hud_enabled)
	_config.set_value("mouse", "sensitivity", mouse_sensitivity)
	_config.set_value("mouse", "zoom_sensitivity_ratio", zoom_sensitivity_ratio)
	_config.set_value("mouse", "invert", invert_mouse)
	_config.set_value("mouse", "filter", mouse_filter_enabled)
	_config.set_value("audio", "master_volume", master_volume)
	_config.set_value("audio", "sfx_volume", sfx_volume)
	_config.set_value("audio", "voice_volume", voice_volume)
	_config.set_value("graphics", "fullscreen", fullscreen)
	_config.set_value("graphics", "vsync", vsync_enabled)
	_config.set_value("graphics", "brightness", brightness)
	_config.set_value("graphics", "gamma", gamma)
	_config.set_value("graphics", "show_fps", show_fps)
	_config.set_value("graphics", "resolution", resolution)
	_config.set_value("graphics", "aspect_ratio", aspect_ratio)
	for rule_key in custom_rules:
		_config.set_value("match", rule_key, custom_rules[rule_key])
	for action in DEFAULT_KEYS:
		_config.set_value("controls", action, _get_key_binding(StringName(action)))
	_config.save(SETTINGS_PATH)


func _exit_game() -> void:
	_save_settings()
	get_tree().quit()
