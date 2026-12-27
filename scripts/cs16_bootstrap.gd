extends Node
## Owns application flow and presents the 3D match through an aspect-correct SubViewport.

const MENU_SCRIPT := preload("res://scripts/cs16_main_menu.gd")
const MAP_CATALOG := preload("res://scripts/cs16_map_catalog.gd")
const GAME_SESSION_SCENE: PackedScene = preload("res://scenes/game_session.tscn")

var menu: CS16MainMenu
var game_session: Node3D
var _game_viewport_frame: Control
var _game_viewport_container: SubViewportContainer
var _game_subviewport: SubViewport


func _input(event: InputEvent) -> void:
	if menu == null or not (event is InputEventKey):
		return
	var key_event := event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return
	var key_code := int(key_event.physical_keycode if key_event.physical_keycode != 0 else key_event.keycode)
	if key_code != KEY_ESCAPE:
		return
	# Initial CT/T and player-model selection happens before game_started. The
	# root still owns Escape there, but it only dismisses the selection overlay
	# and returns to the standalone menu; it must not open the pause panel.
	if not menu.game_started:
		if game_session != null and is_instance_valid(game_session) and bool(game_session.call("handle_gameplay_escape")):
			var initial_viewport := get_viewport()
			if initial_viewport != null:
				initial_viewport.set_input_as_handled()
		return
	# The game runs in a SubViewport. Capture Escape at the application root so
	# focus changes in SubViewportContainer cannot swallow the pause command.
	var settings_panel := menu.get("_settings_panel") as Control
	if settings_panel != null and settings_panel.visible:
		return
	if not StringName(menu.get("_awaiting_action")).is_empty():
		return
	if menu.is_game_paused():
		menu.toggle_pause()
	else:
		var overlay_open := false
		if game_session != null and is_instance_valid(game_session):
			overlay_open = bool(game_session.call("handle_gameplay_escape"))
		if not overlay_open:
			menu.toggle_pause()
	var viewport := get_viewport()
	if viewport != null:
		viewport.set_input_as_handled()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	menu = MENU_SCRIPT.new()
	menu.name = "CS16MainMenu"
	add_child(menu)
	menu.start_requested.connect(_start_game)
	menu.disconnect_requested.connect(_disconnect_game)
	menu.display_settings_changed.connect(_on_display_settings_changed)
	menu.pause_state_changed.connect(_on_pause_state_changed)
	get_window().size_changed.connect(_on_window_size_changed)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	print("CS Memories main menu ready; gameplay scene deferred until START.")
	if OS.get_cmdline_user_args().has("--cs16-smoke-start-match"):
		_start_game({"mode": "classic", "map": MAP_CATALOG.get_default_map_id()})


func _start_game(rules: Dictionary) -> void:
	if game_session != null and is_instance_valid(game_session):
		return
	var map_id := str(rules.get("map", MAP_CATALOG.get_default_map_id()))
	var map_definition: CS16MapDefinition = MAP_CATALOG.load_definition(map_id)
	if map_definition == null or map_definition.scene == null:
		push_error("Unknown or invalid map selected: " + map_id)
		menu.show_main_menu()
		return
	_create_game_viewport()
	game_session = GAME_SESSION_SCENE.instantiate() as Node3D
	if game_session == null:
		push_error("Could not instantiate the generic game-session scene.")
		_destroy_game_viewport()
		menu.show_main_menu()
		return
	game_session.name = "GameSession"
	if not game_session.has_method("configure_map"):
		push_error("Game session does not expose the map configuration interface.")
		game_session.queue_free()
		game_session = null
		_destroy_game_viewport()
		menu.show_main_menu()
		return
	game_session.call("configure_map", map_definition)
	_game_subviewport.add_child(game_session)
	if not game_session.has_method("configure_menu"):
		push_error("Game session does not expose the menu integration point.")
		game_session.queue_free()
		game_session = null
		_destroy_game_viewport()
		menu.show_main_menu()
		return
	game_session.call("configure_menu", menu)
	if game_session.has_method("_on_start_requested"):
		game_session.call("_on_start_requested", rules)
		_game_viewport_container.grab_focus()
	else:
		push_error("Game session cannot begin a match.")
		_disconnect_game()


func _create_game_viewport() -> void:
	_game_viewport_frame = Control.new()
	_game_viewport_frame.name = "GameViewportFrame"
	_game_viewport_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_game_viewport_frame)

	var background := ColorRect.new()
	background.name = "AspectRatioBackground"
	background.color = Color.BLACK
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_game_viewport_frame.add_child(background)

	_game_viewport_container = SubViewportContainer.new()
	_game_viewport_container.name = "GameViewportContainer"
	_game_viewport_container.stretch = true
	_game_viewport_container.focus_mode = Control.FOCUS_ALL
	_game_viewport_container.mouse_filter = Control.MOUSE_FILTER_STOP
	_game_viewport_frame.add_child(_game_viewport_container)

	_game_subviewport = SubViewport.new()
	_game_subviewport.name = "GameSubViewport"
	_game_subviewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_game_subviewport.own_world_3d = true
	_game_subviewport.gui_disable_input = false
	_game_viewport_container.add_child(_game_subviewport)
	_apply_game_viewport_settings()


func _apply_game_viewport_settings() -> void:
	if _game_viewport_container == null or menu == null:
		return
	var screen_size := get_viewport().get_visible_rect().size
	if screen_size.x <= 0.0 or screen_size.y <= 0.0:
		return
	var target_aspect := 4.0 / 3.0 if menu.aspect_ratio == "4:3" else 16.0 / 9.0
	var screen_aspect := screen_size.x / screen_size.y
	var container_size := screen_size
	if screen_aspect > target_aspect:
		container_size.x = screen_size.y * target_aspect
	else:
		container_size.y = screen_size.x / target_aspect
	_game_viewport_container.size = container_size
	_game_viewport_container.position = (screen_size - container_size) * 0.5
	# With stretch enabled, Godot sizes the SubViewport to this container.


func _on_display_settings_changed(_aspect_ratio: String, _resolution: Vector2i, _fullscreen: bool) -> void:
	_apply_game_viewport_settings()


func _on_window_size_changed() -> void:
	_apply_game_viewport_settings()


func _on_pause_state_changed(paused: bool) -> void:
	if _game_viewport_container == null:
		return
	if paused:
		_game_viewport_container.release_focus()
	else:
		_game_viewport_container.grab_focus()


func _destroy_game_viewport() -> void:
	if _game_viewport_frame != null and is_instance_valid(_game_viewport_frame):
		_game_viewport_frame.queue_free()
	_game_viewport_frame = null
	_game_viewport_container = null
	_game_subviewport = null


func _disconnect_game() -> void:
	get_tree().paused = false
	if game_session != null and is_instance_valid(game_session):
		game_session.queue_free()
	game_session = null
	_destroy_game_viewport()
	menu.show_main_menu()
