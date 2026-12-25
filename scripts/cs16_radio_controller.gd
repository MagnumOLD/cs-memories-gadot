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


func configure(player: CharacterBody3D, match_state: CS16MatchState) -> void:
	_player = player
	_match_state = match_state


func _ready() -> void:
	_audio = AudioStreamPlayer3D.new()
	_audio.name = "RadioVoice"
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
	_panel.position = Vector2(18.0, 112.0)
	_panel.custom_minimum_size = Vector2(310.0, 220.0)
	layer.add_child(_panel)
	_menu_label = Label.new()
	_menu_label.add_theme_font_size_override("font_size", 16)
	_menu_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_panel.add_child(_menu_label)
	_panel.visible = false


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
