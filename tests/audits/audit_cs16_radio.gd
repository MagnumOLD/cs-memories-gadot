extends SceneTree
## Verifies the classic radio menu, team voice variants and imported audio resources.

const PLAYER_SCENE := preload("res://scenes/player.tscn")
const MATCH_STATE_SCRIPT := preload("res://scripts/cs16_match_state.gd")
const RADIO_SCRIPT := preload("res://scripts/cs16_radio_controller.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await process_frame
	var state := MATCH_STATE_SCRIPT.new()
	root.add_child(state)
	var player := PLAYER_SCENE.instantiate() as CharacterBody3D
	if player == null:
		_fail("Could not instantiate player for radio integration audit.")
		return
	player.add_to_group("cs16_players")
	root.add_child(player)
	var radio := RADIO_SCRIPT.new() as CS16RadioController
	if radio == null:
		_fail("Could not instantiate CS16 radio controller.")
		return
	root.add_child(radio)
	radio.configure(player, state)
	await process_frame
	var radio_menu_panel := radio.get("_panel") as PanelContainer
	var radio_menu_style := radio_menu_panel.get_theme_stylebox("panel") as StyleBoxFlat if radio_menu_panel != null else null
	if radio_menu_panel == null or radio_menu_panel.position.y < 205.0 or radio_menu_style == null or radio_menu_style.bg_color.a < 0.9:
		_fail("The radio menu must sit below the radar in a readable dark panel.")
		return

	for team in [MATCH_STATE_SCRIPT.Team.TERRORISTS, MATCH_STATE_SCRIPT.Team.COUNTER_TERRORISTS]:
		if not state.select_team(team):
			_fail("Could not select team for radio voice resource audit.")
			return
		for menu_index in range(1, 4):
			var commands: Array = RADIO_SCRIPT.RADIO_MENUS[menu_index]["commands"]
			for command_index in range(1, commands.size() + 1):
				var path := radio.get_command_audio_path(menu_index, command_index, team)
				if path.is_empty() or not ResourceLoader.exists(path):
					_fail("Radio command maps to a missing original voice file: " + path)
					return
				var stream := load(path) as AudioStream
				if stream == null:
					_fail("Original CS16 radio voice failed to load: " + path)
					return

	if not radio.get_command_audio_path(0, 1, MATCH_STATE_SCRIPT.Team.TERRORISTS).is_empty():
		_fail("Radio controller accepted an invalid menu index.")
		return
	radio.toggle_menu()
	if not radio.is_menu_open():
		_fail("Z radio menu did not open after team selection.")
		return
	radio.handle_menu_key(KEY_1)
	if not radio.is_menu_open():
		_fail("Selecting a radio category unexpectedly closed the menu.")
		return
	radio.handle_menu_key(KEY_0)
	radio.handle_menu_key(KEY_ESCAPE)
	if radio.is_menu_open():
		_fail("Radio menu did not close with Escape.")
		return
	radio.open_menu(2)
	if not radio.is_menu_open() or int(radio.get("_selected_menu")) != 2:
		_fail("X radio group did not open its original submenu.")
		return
	radio.open_menu(3)
	if not radio.is_menu_open() or int(radio.get("_selected_menu")) != 3:
		_fail("C radio group did not open its original submenu.")
		return
	radio.close_menu()

	var sent_messages: Array[String] = []
	radio.command_sent.connect(func(message: String, _audio_path: String) -> void:
		sent_messages.append(message)
	)
	radio.open_menu(2)
	radio.handle_menu_key(KEY_1)
	if sent_messages.size() != 1 or sent_messages[0] != "Player: Вперёд! Вперёд!":
		_fail("Radio command did not publish the expected local chat message.")
		return
	var radio_audio := radio.get("_audio") as AudioStreamPlayer3D
	if radio_audio == null or radio_audio.bus != "Voice" or AudioServer.get_bus_index("Voice") < 0:
		_fail("Radio voice commands must use the dedicated Voice audio bus.")
		return
	var message_panel := radio.find_child("RadioMessagePanel", true, false) as PanelContainer
	var message_label := radio.find_child("RadioMessage", true, false) as Label
	if message_panel == null or message_label == null or not message_panel.visible or message_label.text != sent_messages[0]:
		_fail("Radio command message was not shown in the HUD overlay.")
		return

	radio.queue_free()
	player.queue_free()
	state.queue_free()
	await process_frame
	print("CS16 radio audit passed: all 3 command groups resolve to loadable original CT/T voice resources; menu navigation and close controls work.")
	quit(0)


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
