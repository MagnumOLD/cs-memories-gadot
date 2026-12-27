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

const OPTIONS_SCRIPT := preload("res://scripts/cs16_options_controller.gd")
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
var max_fps := 0
var show_fps := true
var resolution := Vector2i(1920, 1080)
var aspect_ratio := "16:9"
var brightness := 1.15
var gamma := 1.0
var _aspect_ratio_selector: OptionButton
var _resolution_selector: OptionButton
var game_started := false
var paused := false

var _options_controller: CS16OptionsController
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
	_options_controller = OPTIONS_SCRIPT.new() as CS16OptionsController
	_options_controller.configure(self)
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
	if _options_controller != null:
		_options_controller._build_settings_content()

func _add_section_title(value: String) -> void:
	if _options_controller != null:
		_options_controller._add_section_title(value)

func _add_slider_row(label_text: String, current: float, minimum: float, maximum: float, step: float, callback: Callable) -> void:
	if _options_controller != null:
		_options_controller._add_slider_row(label_text, current, minimum, maximum, step, callback)

func _format_slider_value(value: float, step: float) -> String:
	return _options_controller._format_slider_value(value, step) if _options_controller != null else str(value)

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
	if _options_controller != null:
		_options_controller._begin_rebind(action)

func _set_key_binding(action: StringName, key_code: int) -> void:
	if _options_controller != null:
		_options_controller._set_key_binding(action, key_code)

func _apply_key_binding(action: StringName, key_code: int) -> void:
	if _options_controller != null:
		_options_controller._apply_key_binding(action, key_code)

func _get_key_binding(action: StringName) -> int:
	return _options_controller._get_key_binding(action) if _options_controller != null else int(DEFAULT_KEYS.get(String(action), KEY_NONE))

func _key_name(key_code: int) -> String:
	return _options_controller._key_name(key_code) if _options_controller != null else OS.get_keycode_string(key_code)

func _action_label(action: StringName) -> String:
	return _options_controller._action_label(action) if _options_controller != null else String(action)

func get_crosshair_settings() -> Dictionary:
	return _options_controller.get_crosshair_settings() if _options_controller != null else {}

func _on_crosshair_color_selected(index: int) -> void:
	if _options_controller != null:
		_options_controller._on_crosshair_color_selected(index)

func _get_crosshair_size_scale(index: int) -> float:
	return _options_controller._get_crosshair_size_scale(index) if _options_controller != null else 1.0

func _on_crosshair_size_selected(index: int) -> void:
	if _options_controller != null:
		_options_controller._on_crosshair_size_selected(index)

func _on_crosshair_translucent_toggled(enabled: bool) -> void:
	if _options_controller != null:
		_options_controller._on_crosshair_translucent_toggled(enabled)

func _on_crosshair_dynamic_toggled(enabled: bool) -> void:
	if _options_controller != null:
		_options_controller._on_crosshair_dynamic_toggled(enabled)

func _on_fast_weapon_switch_toggled(enabled: bool) -> void:
	if _options_controller != null:
		_options_controller._on_fast_weapon_switch_toggled(enabled)

func _on_weapon_switch_mode_selected(mode: int) -> void:
	if _options_controller != null:
		_options_controller._on_weapon_switch_mode_selected(mode)

func _on_auto_weapon_switch_toggled(enabled: bool) -> void:
	if _options_controller != null:
		_options_controller._on_auto_weapon_switch_toggled(enabled)

func _on_radar_solid_toggled(enabled: bool) -> void:
	if _options_controller != null:
		_options_controller._on_radar_solid_toggled(enabled)

func _on_hud_enabled_toggled(enabled: bool) -> void:
	if _options_controller != null:
		_options_controller._on_hud_enabled_toggled(enabled)

func _emit_gameplay_options_changed() -> void:
	if _options_controller != null:
		_options_controller._emit_gameplay_options_changed()

func _populate_resolution_selector() -> void:
	if _options_controller != null:
		_options_controller._populate_resolution_selector()

func _on_aspect_ratio_selected(index: int) -> void:
	if _options_controller != null:
		_options_controller._on_aspect_ratio_selected(index)

func _on_resolution_selected(index: int) -> void:
	if _options_controller != null:
		_options_controller._on_resolution_selected(index)

func _on_fullscreen_toggled(enabled: bool) -> void:
	if _options_controller != null:
		_options_controller._on_fullscreen_toggled(enabled)

func _on_brightness_changed(value: float) -> void:
	if _options_controller != null:
		_options_controller._on_brightness_changed(value)

func _on_gamma_changed(value: float) -> void:
	if _options_controller != null:
		_options_controller._on_gamma_changed(value)

func _on_vsync_toggled(enabled: bool) -> void:
	if _options_controller != null:
		_options_controller._on_vsync_toggled(enabled)

func _on_fps_toggled(enabled: bool) -> void:
	if _options_controller != null:
		_options_controller._on_fps_toggled(enabled)

func _on_master_volume_changed(value: float) -> void:
	if _options_controller != null:
		_options_controller._on_master_volume_changed(value)

func _on_sfx_volume_changed(value: float) -> void:
	if _options_controller != null:
		_options_controller._on_sfx_volume_changed(value)

func _on_voice_volume_changed(value: float) -> void:
	if _options_controller != null:
		_options_controller._on_voice_volume_changed(value)

func _on_player_name_changed(value: String) -> void:
	if _options_controller != null:
		_options_controller._on_player_name_changed(value)

func _on_mouse_sensitivity_changed(value: float) -> void:
	if _options_controller != null:
		_options_controller._on_mouse_sensitivity_changed(value)

func _on_zoom_sensitivity_changed(value: float) -> void:
	if _options_controller != null:
		_options_controller._on_zoom_sensitivity_changed(value)

func _on_invert_mouse_toggled(enabled: bool) -> void:
	if _options_controller != null:
		_options_controller._on_invert_mouse_toggled(enabled)

func _on_mouse_filter_toggled(enabled: bool) -> void:
	if _options_controller != null:
		_options_controller._on_mouse_filter_toggled(enabled)

func _apply_display_settings() -> void:
	if _options_controller != null:
		_options_controller._apply_display_settings()

func _ensure_sfx_bus() -> int:
	return _options_controller._ensure_sfx_bus() if _options_controller != null else AudioServer.get_bus_index("SFX")

func _ensure_voice_bus() -> int:
	return _options_controller._ensure_voice_bus() if _options_controller != null else AudioServer.get_bus_index("Voice")

func _apply_audio_settings() -> void:
	if _options_controller != null:
		_options_controller._apply_audio_settings()

func _load_settings() -> void:
	if _options_controller != null:
		_options_controller._load_settings()

func _save_settings() -> void:
	if _options_controller != null:
		_options_controller._save_settings()

func _exit_game() -> void:
	_save_settings()
	get_tree().quit()
