extends Node
## Owns the application flow: menu first, gameplay scene only after Start.

const MENU_SCRIPT := preload("res://scripts/cs16_main_menu.gd")
const GAME_SCENE: PackedScene = preload("res://scenes/de_dust2_preview.tscn")

var menu: CS16MainMenu
var game_session: Node3D


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	menu = MENU_SCRIPT.new()
	menu.name = "CS16MainMenu"
	add_child(menu)
	menu.start_requested.connect(_start_game)
	menu.disconnect_requested.connect(_disconnect_game)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	print("CS Memories main menu ready; gameplay scene deferred until START.")
	if OS.get_cmdline_user_args().has("--cs16-smoke-start-match"):
		_start_game({"mode": "classic", "map": "de_dust2"})


func _start_game(rules: Dictionary) -> void:
	if game_session != null and is_instance_valid(game_session):
		return
	if str(rules.get("map", "de_dust2")) != "de_dust2":
		push_error("Only the authored de_dust2 map is currently available.")
		menu.show_main_menu()
		return
	game_session = GAME_SCENE.instantiate() as Node3D
	if game_session == null:
		push_error("Could not instantiate the de_dust2 game scene.")
		menu.show_main_menu()
		return
	game_session.name = "GameSession"
	add_child(game_session)
	if not game_session.has_method("configure_menu"):
		push_error("Game scene does not expose the menu integration point.")
		game_session.queue_free()
		game_session = null
		menu.show_main_menu()
		return
	game_session.call("configure_menu", menu)
	if game_session.has_method("_on_start_requested"):
		game_session.call("_on_start_requested", rules)
	else:
		push_error("Game scene cannot begin a match.")
		_disconnect_game()


func _disconnect_game() -> void:
	get_tree().paused = false
	if game_session != null and is_instance_valid(game_session):
		game_session.queue_free()
	game_session = null
	menu.show_main_menu()
