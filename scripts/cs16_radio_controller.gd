extends Node
class_name CS16RadioController
## Keyboard radio menus and original CS16 radio voice playback.

const RADIO_MENUS := {
	1: {
		"title": "Тактические команды",
		"commands": [
			{"label": "Ты ведёшь", "file": "takepoint.wav"},
			{"label": "Удерживать позицию", "file": "position.wav"},
			{"label": "Перегруппироваться", "file": "regroup.wav"},
			{"label": "Следуй за мной", "file": "followme.wav"},
			{"label": "Нужна помощь", "file": "fireassis.wav", "ct_file": "ct_imhit.wav"},
			{"label": "Доложить о готовности", "file": "com_reportin.wav"}
		]
	},
	2: {
		"title": "Команды движения",
		"commands": [
			{"label": "Вперёд! Вперёд!", "file": "letsgo.wav"},
			{"label": "Команда, отступаем", "file": "fallback.wav"},
			{"label": "Держаться вместе", "file": "sticktog.wav"},
			{"label": "Занять позицию и ждать", "file": "com_getinpos.wav"},
			{"label": "Штурмовать фронт", "file": "stormfront.wav"},
			{"label": "Выдвигаемся", "file": "moveout.wav"}
		]
	},
	3: {
		"title": "Ответы и информация",
		"commands": [
			{"label": "Так точно", "file": "roger.wav", "ct_file": "ct_affirm.wav"},
			{"label": "Противник уничтожен", "file": "enemydown.wav"},
			{"label": "Нужна поддержка", "file": "fireassis.wav", "ct_file": "ct_backup.wav"},
			{"label": "Сектор чист", "file": "clear.wav"},
			{"label": "Я на позиции", "file": "position.wav", "ct_file": "ct_inpos.wav"},
			{"label": "Докладываю", "file": "com_reportin.wav", "ct_file": "ct_reportingin.wav"},
			{"label": "Уходи оттуда", "file": "getout.wav"},
			{"label": "Никак нет", "file": "negative.wav"},
			{"label": "Граната!", "file": "blow.wav", "ct_file": "ct_fireinhole.wav"}
		]
	}
}

const RADIO_PATH := "res://sound/radio/"

var _player: CharacterBody3D
var _match_state: CS16MatchState
var _audio: AudioStreamPlayer3D
var _panel: PanelContainer
var _menu_label: Label
var _menu_open := false
var _selected_menu := 0
var _voice_busy := false
var _message_panel: PanelContainer
var _message_label: Label
var _message_timer: Timer

signal command_sent(message: String, audio_path: String)


func configure(player: CharacterBody3D, match_state: CS16MatchState) -> void:
	_player = player
	_match_state = match_state


func _ready() -> void:
	var voice_bus := AudioServer.get_bus_index("Voice")
	if voice_bus < 0:
		AudioServer.add_bus(AudioServer.bus_count)
		voice_bus = AudioServer.bus_count - 1
		AudioServer.set_bus_name(voice_bus, "Voice")
		AudioServer.set_bus_send(voice_bus, "Master")
	_audio = AudioStreamPlayer3D.new()
	_audio.name = "RadioVoice"
	_audio.bus = "Voice"
	_audio.volume_db = -2.0
	_audio.unit_size = 1.0
	_audio.max_distance = 28.0
	add_child(_audio)
	_audio.finished.connect(_on_voice_finished)
	_build_menu()


func is_menu_open() -> bool:
	return _menu_open


func toggle_menu() -> void:
	if _menu_open:
		close_menu()
	else:
		if _player == null or _match_state == null or _match_state.team == CS16MatchState.Team.NONE:
			return
		_selected_menu = 0
		_menu_open = true
		_refresh_menu()


func open_menu(menu_index: int) -> void:
	if _player == null or _match_state == null or _match_state.team == CS16MatchState.Team.NONE or not RADIO_MENUS.has(menu_index):
		return
	_selected_menu = menu_index
	_menu_open = true
	_refresh_menu()


func close_menu() -> void:
	_menu_open = false
	_selected_menu = 0
	if _panel != null:
		_panel.visible = false


func handle_menu_key(keycode: int) -> bool:
	if not _menu_open:
		return false
	if keycode == KEY_ESCAPE or keycode == KEY_Z:
		close_menu()
		return true
	if keycode == KEY_0:
		if _selected_menu == 0:
			close_menu()
		else:
			_selected_menu = 0
			_refresh_menu()
		return true
	if keycode < KEY_1 or keycode > KEY_9:
		return true
	var choice := keycode - KEY_0
	if _selected_menu == 0:
		if choice in RADIO_MENUS:
			_selected_menu = choice
			_refresh_menu()
		return true
	var commands: Array = RADIO_MENUS[_selected_menu]["commands"]
	if choice >= 1 and choice <= commands.size():
		var command: Dictionary = commands[choice - 1]
		var message := "%s: %s" % [_match_state.player_name, String(command.get("label", ""))]
		var audio_path := get_command_audio_path(_selected_menu, choice, _match_state.team)
		_show_command_message(message)
		command_sent.emit(message, audio_path)
		_play_command(_selected_menu, choice, _match_state.team)
		close_menu()
	return true


func get_command_audio_path(menu_index: int, command_index: int, team_value: int) -> String:
	if not RADIO_MENUS.has(menu_index):
		return ""
	var commands: Array = RADIO_MENUS[menu_index]["commands"]
	if command_index < 1 or command_index > commands.size():
		return ""
	var command: Dictionary = commands[command_index - 1]
	var file_name := String(command.get("file", ""))
	if team_value == CS16MatchState.Team.COUNTER_TERRORISTS:
		file_name = String(command.get("ct_file", file_name))
	return RADIO_PATH + file_name if not file_name.is_empty() else ""


func _play_command(menu_index: int, command_index: int, team_value: int) -> bool:
	if _voice_busy or _audio == null or _audio.playing:
		return false
	var path := get_command_audio_path(menu_index, command_index, team_value)
	if path.is_empty() or not ResourceLoader.exists(path):
		push_warning("Original CS16 radio voice is unavailable: " + path)
		return false
	var stream := load(path) as AudioStream
	if stream == null:
		push_warning("Original CS16 radio voice could not be loaded: " + path)
		return false
	_audio.stream = stream
	_voice_busy = true
	_audio.play()
	return true


func _build_menu() -> void:
	var layer := CanvasLayer.new()
	layer.name = "RadioMenuLayer"
	layer.layer = 25
	add_child(layer)
	_panel = PanelContainer.new()
	_panel.position = Vector2(18.0, 216.0)
	_panel.custom_minimum_size = Vector2(310.0, 220.0)
	_panel.add_theme_stylebox_override("panel", _make_radio_panel_style(0.94))
	layer.add_child(_panel)
	_menu_label = Label.new()
	_menu_label.add_theme_font_size_override("font_size", 16)
	_menu_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_panel.add_child(_menu_label)
	_panel.visible = false

	_message_panel = PanelContainer.new()
	_message_panel.name = "RadioMessagePanel"
	_message_panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_message_panel.offset_left = 18.0
	_message_panel.offset_top = -166.0
	_message_panel.offset_right = 390.0
	_message_panel.offset_bottom = -118.0
	_message_panel.add_theme_stylebox_override("panel", _make_radio_panel_style(0.88))
	layer.add_child(_message_panel)
	_message_label = Label.new()
	_message_label.name = "RadioMessage"
	_message_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_message_label.add_theme_font_size_override("font_size", 14)
	_message_label.add_theme_color_override("font_color", Color(0.92, 0.88, 0.72))
	_message_panel.add_child(_message_label)
	_message_panel.visible = false

	_message_timer = Timer.new()
	_message_timer.name = "RadioMessageTimer"
	_message_timer.one_shot = true
	_message_timer.wait_time = 4.0
	_message_timer.timeout.connect(func() -> void:
		if _message_panel != null:
			_message_panel.visible = false
	)
	add_child(_message_timer)


func _make_radio_panel_style(background_alpha: float) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.012, 0.018, 0.025, background_alpha)
	style.border_color = Color(0.48, 0.42, 0.31, 0.78)
	style.set_border_width_all(1)
	style.set_corner_radius_all(2)
	style.content_margin_left = 12.0
	style.content_margin_right = 12.0
	style.content_margin_top = 9.0
	style.content_margin_bottom = 9.0
	return style


func _show_command_message(message: String) -> void:
	if _message_panel == null or _message_label == null or _message_timer == null:
		return
	_message_label.text = message
	_message_panel.visible = true
	_message_timer.start()


func _refresh_menu() -> void:
	if _panel == null or _menu_label == null:
		return
	if _selected_menu == 0:
		_menu_label.text = "РАДИО\n1 — Тактические команды\n2 — Команды движения\n3 — Ответы и информация\n\n0 — закрыть"
	else:
		var menu: Dictionary = RADIO_MENUS[_selected_menu]
		var lines := ["РАДИО: " + String(menu["title"])]
		var commands: Array = menu["commands"]
		for index in range(commands.size()):
			lines.append("%d — %s" % [index + 1, String(commands[index]["label"])])
		lines.append("")
		lines.append("0 — назад    Esc — закрыть")
		_menu_label.text = "\n".join(lines)
	_panel.visible = true


func _on_voice_finished() -> void:
	_voice_busy = false
