extends Node3D
class_name CS16GameSession
## Shared CS16 match lifecycle. Map loading and map metadata are delegated to CS16MapManager.

const MAP_CATALOG := preload("res://scripts/cs16_map_catalog.gd")
const MAP_RUNTIME_SETUP_SCRIPT := preload("res://scripts/cs16_map_runtime_setup.gd")
const CS16_SKYBOX_SCRIPT = preload("res://scripts/cs16_skybox.gd")
const PLAYER_SCENE := preload("res://scenes/player.tscn")
const CS16_CONFIG := preload("res://scripts/cs16_movement_config.gd")
const MATCH_STATE_SCRIPT := preload("res://scripts/cs16_match_state.gd")
const BUY_SYSTEM_SCRIPT := preload("res://scripts/cs16_buy_system.gd")
const BUY_MENU_SCRIPT := preload("res://scripts/cs16_buy_menu.gd")
const GRENADE_CONTROLLER_SCRIPT := preload("res://scripts/cs16_grenade_controller.gd")
const BOMB_CONTROLLER_SCRIPT := preload("res://scripts/cs16_bomb_controller.gd")
const ROUND_CONTROLLER_SCRIPT := preload("res://scripts/cs16_round_controller.gd")
const PLAYER_TEAM_CONTROLLER_SCRIPT := preload("res://scripts/cs16_player_team_controller.gd")
const PLAYER_FACTORY_SCRIPT := preload("res://scripts/cs16_player_factory.gd")
const GAME_INPUT_ROUTER_SCRIPT := preload("res://scripts/cs16_game_input_router.gd")
const GAME_INPUT_CONTEXT_SCRIPT := preload("res://scripts/cs16_game_input_context.gd")
const PLAYER_COMMAND_PROCESSOR_SCRIPT := preload("res://scripts/cs16_player_command_processor.gd")
const LOCAL_PLAYER_INPUT_ADAPTER_SCRIPT := preload("res://scripts/cs16_local_player_input_adapter.gd")
const WEAPON_SELECTION_CONTROLLER_SCRIPT := preload("res://scripts/cs16_weapon_selection_controller.gd")
const DEBUG_CAMERA_CONTROLLER_SCRIPT := preload("res://scripts/cs16_debug_camera_controller.gd")
const WORLD_ITEM_MANAGER_SCRIPT := preload("res://scripts/cs16_world_item_manager.gd")
const RADIO_CONTROLLER_SCRIPT := preload("res://scripts/cs16_radio_controller.gd")

const MAP_VISUAL_LAYER := 2
const PLAYER_MODEL_VISUAL_LAYER := 8
const LOOK_YAW := 0.56
const LOOK_PITCH := -0.08

var player: CharacterBody3D
var player_camera: Camera3D
var weapon_controller: CS16WeaponController
var surface_query: CS16SurfaceQuery
var preview_camera: Camera3D
var debug_camera_controller: CS16DebugCameraController
var weapon_selection_controller: CS16WeaponSelectionController
var world_item_manager: CS16WorldItemManager
var debug_camera_active: bool:
	get:
		return debug_camera_controller != null and debug_camera_controller.active
	set(value):
		if debug_camera_controller != null:
			debug_camera_controller.set_active(value)
var map_instance: Node3D
var match_state: CS16MatchState
var buy_system: CS16BuySystem
var buy_menu: CS16BuyMenu
var grenade_controller: CS16GrenadeController
var bomb_controller: CS16BombController
var round_controller: CS16RoundController
var player_team_controller: CS16PlayerTeamController
var input_router: CS16GameInputRouter
var input_context: CS16GameInputContext
var player_command_processor: CS16PlayerCommandProcessor
var local_player_input_adapter: CS16LocalPlayerInputAdapter
var radio_controller: CS16RadioController
var _main_menu: CS16MainMenu
var main_menu: CS16MainMenu:
	get:
		return _main_menu
	set(value):
		_main_menu = value
		if input_context != null:
			input_context.main_menu = value
		if weapon_selection_controller != null:
			weapon_selection_controller.main_menu = value
var map_definition: CS16MapDefinition
var map_manager: CS16MapManager
var _world_environment: WorldEnvironment
var map_gameplay_zones: CS16MapGameplayZones
var map_runtime_setup: CS16MapRuntimeSetup
var _filtered_mouse_motion: Vector2:
	get:
		return input_router.get_filtered_mouse_motion() if input_router != null else Vector2.ZERO
	set(value):
		if input_router != null:
			input_router.set_filtered_mouse_motion(value)
var weapon_selection_slot: int:
	get:
		return weapon_selection_controller.weapon_selection_slot if weapon_selection_controller != null else 0
	set(value):
		if weapon_selection_controller != null:
			weapon_selection_controller.weapon_selection_slot = value
var weapon_selection_candidates: Array[String]:
	get:
		if weapon_selection_controller == null:
			return []
		return weapon_selection_controller.weapon_selection_candidates
	set(value):
		if weapon_selection_controller != null:
			weapon_selection_controller.weapon_selection_candidates = value
var _weapon_selection_hide_at: float:
	get:
		return weapon_selection_controller.weapon_selection_hide_at if weapon_selection_controller != null else -1.0
	set(value):
		if weapon_selection_controller != null:
			weapon_selection_controller.weapon_selection_hide_at = value
var weapon_selection_index: int:
	get:
		return weapon_selection_controller.weapon_selection_index if weapon_selection_controller != null else 0
	set(value):
		if weapon_selection_controller != null:
			weapon_selection_controller.weapon_selection_index = value
var _gamma_layer: CanvasLayer
var _gamma_rect: ColorRect
var _gamma_material: ShaderMaterial


func configure_map(definition: CS16MapDefinition) -> void:
	map_definition = definition


func _ready() -> void:
	if map_definition == null:
		map_definition = MAP_CATALOG.load_definition(MAP_CATALOG.get_default_map_id())
	if map_definition == null or map_definition.scene == null:
		push_error("Game session has no valid map definition.")
		return
	map_manager = CS16MapManager.new()
	map_manager.name = "CS16MapManager"
	add_child(map_manager)
	if not map_manager.load_map(map_definition, self):
		return
	map_instance = map_manager.map_instance
	var visible_map_meshes := map_manager.count_visible_map_meshes()
	print(map_definition.display_name, " visible map meshes: ", visible_map_meshes)
	map_runtime_setup = MAP_RUNTIME_SETUP_SCRIPT.new() as CS16MapRuntimeSetup
	map_runtime_setup.name = "CS16MapRuntimeSetup"
	add_child(map_runtime_setup)
	var map_setup_report: Dictionary = map_runtime_setup.configure_map(map_instance, self, map_definition)
	print(map_definition.display_name, " non-solid buyzone brushes: ", int(map_setup_report.get("disabled_buyzones", 0)))
	print(map_definition.display_name, " two-sided collision enabled: ", int(map_setup_report.get("two_sided_collision_shapes", 0)), " concave shapes")
	surface_query = CS16SurfaceQuery.new()
	surface_query.name = "CS16SurfaceQuery"
	add_child(surface_query)
	var material_proxy_count := surface_query.build_from_map(map_instance)
	print(map_definition.display_name, " special bullet material surfaces: ", material_proxy_count)

	_create_world_environment()
	input_router = GAME_INPUT_ROUTER_SCRIPT.new()
	player_command_processor = PLAYER_COMMAND_PROCESSOR_SCRIPT.new() as CS16PlayerCommandProcessor
	player_command_processor.name = "CS16PlayerCommandProcessor"
	add_child(player_command_processor)
	_create_input_actions()
	_configure_audio_buses()
	_create_player()
	_create_preview_camera()
	_create_match_and_buy_ui()
	_create_map_gameplay_zones()
	_create_session_controllers()
	_configure_input_router()
	_create_gamma_overlay()

	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	print("CS Memories: ", map_definition.display_name, " ready. Select CT/T, B opens buy menu, WASD/mouse, Space jump, Ctrl crouch, Shift walk. LMB fire/throw/plant, RMB secondary, R reload, 4/V selects grenades, 5 selects C4, E defuses/picks up, G drops, F1 free-fly.")


func configure_menu(menu: CS16MainMenu) -> void:
	main_menu = menu
	if buy_menu != null and not buy_menu.team_selected.is_connected(_on_team_selected_start_menu):
		buy_menu.team_selected.connect(_on_team_selected_start_menu)
	if main_menu != null:
		if not main_menu.fps_visibility_changed.is_connected(_on_fps_visibility_changed):
			main_menu.fps_visibility_changed.connect(_on_fps_visibility_changed)
		if not main_menu.pause_state_changed.is_connected(_on_pause_state_changed):
			main_menu.pause_state_changed.connect(_on_pause_state_changed)
		if not main_menu.change_team_requested.is_connected(_on_change_team_requested):
			main_menu.change_team_requested.connect(_on_change_team_requested)
		_on_fps_visibility_changed(main_menu.show_fps)
		_on_pause_state_changed(main_menu.is_game_paused())
		if not main_menu.brightness_changed.is_connected(_on_brightness_changed):
			main_menu.brightness_changed.connect(_on_brightness_changed)
		if not main_menu.gamma_changed.is_connected(_on_gamma_changed):
			main_menu.gamma_changed.connect(_on_gamma_changed)
		_on_gamma_changed(main_menu.gamma)
		if not main_menu.gameplay_input_event.is_connected(_on_main_menu_gameplay_input_event):
			main_menu.gameplay_input_event.connect(_on_main_menu_gameplay_input_event)
		_on_brightness_changed(main_menu.brightness)
		if not main_menu.crosshair_settings_changed.is_connected(_on_crosshair_settings_changed):
			main_menu.crosshair_settings_changed.connect(_on_crosshair_settings_changed)
		if not main_menu.gameplay_options_changed.is_connected(_on_gameplay_options_changed):
			main_menu.gameplay_options_changed.connect(_on_gameplay_options_changed)
		var crosshair_settings: Dictionary = main_menu.get_crosshair_settings()
		_on_crosshair_settings_changed(
			crosshair_settings.get("color", Color(50.0 / 255.0, 250.0 / 255.0, 50.0 / 255.0)),
			float(crosshair_settings.get("size_scale", 1.0)),
			bool(crosshair_settings.get("translucent", true)),
			bool(crosshair_settings.get("dynamic", true)))
		_on_gameplay_options_changed(main_menu.fast_weapon_switch, main_menu.auto_weapon_switch, main_menu.radar_solid, main_menu.hud_enabled)



func _on_main_menu_gameplay_input_event(event: InputEvent) -> void:
	# Non-Escape keys are forwarded to the match's normal gameplay input path.
	_unhandled_input(event)


func handle_gameplay_escape() -> bool:
	# Escape is owned by cs16_bootstrap.gd while the match is hosted in a
	# SubViewport. This method only dismisses a match overlay; it never toggles
	# pause, so one physical key press can produce at most one pause transition.
	if not weapon_selection_candidates.is_empty():
		_hide_weapon_selection()
		return true
	if buy_menu != null and match_state != null and match_state.team == MATCH_STATE_SCRIPT.Team.NONE and (buy_menu.team_panel.visible or buy_menu.model_panel.visible):
		buy_menu.hide_team_selection_without_choice()
		if main_menu != null:
			main_menu.return_to_main_menu()
		return true
	if buy_menu != null and match_state != null and match_state.team != MATCH_STATE_SCRIPT.Team.NONE and (buy_menu.team_panel.visible or buy_menu.model_panel.visible):
		buy_menu.hide_menu()
		return true
	if buy_menu != null and buy_menu.visible_menu:
		buy_menu.hide_menu()
		return true
	if radio_controller != null and radio_controller.is_menu_open():
		radio_controller.close_menu()
		return true
	return false


func _has_gameplay_escape_overlay() -> bool:
	if not weapon_selection_candidates.is_empty():
		return true
	if radio_controller != null and radio_controller.is_menu_open():
		return true
	if buy_menu != null and (buy_menu.visible_menu or buy_menu.team_panel.visible or buy_menu.model_panel.visible):
		return true
	return false


func _on_brightness_changed(value: float) -> void:
	if _world_environment == null or _world_environment.environment == null:
		return
	_world_environment.environment.adjustment_enabled = true
	_world_environment.environment.adjustment_brightness = clampf(value, 0.6, 1.6)
	# Keep brightness independent; the gamma slider uses its own post-process pass.
	_world_environment.environment.adjustment_contrast = 1.0


func _create_gamma_overlay() -> void:
	_gamma_layer = CanvasLayer.new()
	_gamma_layer.name = "CS16GammaLayer"
	_gamma_layer.layer = 0
	_gamma_layer.follow_viewport_enabled = true
	add_child(_gamma_layer)
	_gamma_rect = ColorRect.new()
	_gamma_rect.name = "CS16GammaCorrection"
	_gamma_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_gamma_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gamma_rect.color = Color.WHITE
	var gamma_shader := Shader.new()
	gamma_shader.code = """
shader_type canvas_item;
uniform sampler2D screen_texture : hint_screen_texture, filter_linear;
uniform float gamma_value : hint_range(0.5, 2.0) = 1.0;
uniform bool nightvision_enabled = false;
void fragment() {
	vec4 screen_sample = texture(screen_texture, SCREEN_UV);
	vec3 corrected = pow(max(screen_sample.rgb, vec3(0.0)), vec3(1.0 / max(gamma_value, 0.01)));
	if (nightvision_enabled) {
		float luminance = dot(corrected, vec3(0.299, 0.587, 0.114));
		float amplified = clamp(pow(luminance, 0.72) * 1.65, 0.0, 1.0);
		corrected = vec3(amplified * 0.48, amplified, amplified * 0.28);
	}
	COLOR = vec4(corrected, screen_sample.a);
}
"""
	_gamma_material = ShaderMaterial.new()
	_gamma_material.shader = gamma_shader
	_gamma_material.set_shader_parameter("gamma_value", 1.0)
	_gamma_material.set_shader_parameter("nightvision_enabled", false)
	_gamma_rect.material = _gamma_material
	_gamma_rect.visible = false
	_gamma_layer.add_child(_gamma_rect)


func _update_nightvision_overlay() -> void:
	if _gamma_material == null or _gamma_rect == null:
		return
	var enabled := buy_system != null and buy_system.nightvision_active
	_gamma_material.set_shader_parameter("nightvision_enabled", enabled)
	_gamma_rect.visible = enabled or not is_equal_approx(float(main_menu.gamma) if main_menu != null else 1.0, 1.0)


func _on_gamma_changed(value: float) -> void:
	var applied_gamma := clampf(value, 0.5, 2.0)
	if _gamma_material != null:
		_gamma_material.set_shader_parameter("gamma_value", applied_gamma)
	if _gamma_rect != null:
		_gamma_rect.visible = not is_equal_approx(applied_gamma, 1.0) or (buy_system != null and buy_system.nightvision_active)


func _on_fps_visibility_changed(enabled: bool) -> void:
	if buy_menu != null:
		buy_menu.set_fps_visible(enabled)

func _on_crosshair_settings_changed(color: Color, size_scale: float, translucent: bool, dynamic: bool) -> void:
	if buy_menu != null:
		buy_menu.set_crosshair_settings(color, size_scale, translucent, dynamic)


func _on_gameplay_options_changed(_fast_switch: bool, auto_weapon_switch: bool, radar_solid: bool, hud_enabled: bool) -> void:
	if player != null:
		player.set_meta("cs16_auto_weapon_switch", auto_weapon_switch)
	if buy_menu != null:
		buy_menu.set_radar_solid(radar_solid)
		buy_menu.set_hud_enabled(hud_enabled)
	if not hud_enabled:
		_hide_weapon_selection()


func _on_pause_state_changed(paused: bool) -> void:
	if paused:
		_hide_weapon_selection()
	if buy_menu != null:
		buy_menu.set_gameplay_overlay_visible(not paused)


func _on_change_team_requested() -> void:
	if buy_menu != null and match_state != null and not match_state.match_finished:
		buy_menu.show_team_selection()


func _configure_audio_buses() -> void:
	if AudioServer.get_bus_index("SFX") >= 0:
		return
	AudioServer.add_bus(AudioServer.bus_count)
	var sfx_bus := AudioServer.bus_count - 1
	AudioServer.set_bus_name(sfx_bus, "SFX")
	AudioServer.set_bus_send(sfx_bus, "Master")


func _create_match_and_buy_ui() -> void:
	match_state = MATCH_STATE_SCRIPT.new()
	match_state.name = "CS16MatchState"
	add_child(match_state)
	buy_system = BUY_SYSTEM_SCRIPT.new()
	buy_system.name = "CS16BuySystem"
	add_child(buy_system)
	bomb_controller = BOMB_CONTROLLER_SCRIPT.new()
	bomb_controller.name = "BombController"
	add_child(bomb_controller)
	bomb_controller.configure(match_state, buy_system, player, self)
	world_item_manager = WORLD_ITEM_MANAGER_SCRIPT.new() as CS16WorldItemManager
	world_item_manager.name = "CS16WorldItemManager"
	add_child(world_item_manager)
	world_item_manager.configure(self, player)
	if not bomb_controller.bomb_planted.is_connected(_on_bomb_planted):
		bomb_controller.bomb_planted.connect(_on_bomb_planted)
	if not bomb_controller.bomb_state_changed.is_connected(_on_bomb_state_changed):
		bomb_controller.bomb_state_changed.connect(_on_bomb_state_changed)
	round_controller = ROUND_CONTROLLER_SCRIPT.new()
	round_controller.name = "RoundController"
	add_child(round_controller)
	round_controller.configure(match_state, buy_system, bomb_controller, grenade_controller, player)
	round_controller.clear_round_drops_requested.connect(world_item_manager.clear_round_drops)
	round_controller.respawn_requested.connect(_respawn_for_round)
	buy_menu = BUY_MENU_SCRIPT.new()
	buy_menu.name = "CS16BuyMenu"
	add_child(buy_menu)
	buy_menu.configure(match_state, buy_system, weapon_controller,
		player.get_node("CS16Damageable") as CS16Damageable, player, grenade_controller, bomb_controller, round_controller)
	buy_menu.hide_menu()
	buy_menu.team_selected.connect(_on_team_selected)
	radio_controller = RADIO_CONTROLLER_SCRIPT.new()
	radio_controller.name = "CS16RadioController"
	add_child(radio_controller)
	radio_controller.configure(player, match_state)
	player_team_controller = PLAYER_TEAM_CONTROLLER_SCRIPT.new()
	player_team_controller.name = "CS16PlayerTeamController"
	add_child(player_team_controller)
	player_team_controller.configure(player, player_camera, preview_camera, weapon_controller, grenade_controller, buy_menu, bomb_controller, match_state, map_definition, map_manager)


func _create_session_controllers() -> void:
	debug_camera_controller = DEBUG_CAMERA_CONTROLLER_SCRIPT.new() as CS16DebugCameraController
	debug_camera_controller.name = "CS16DebugCameraController"
	add_child(debug_camera_controller)
	debug_camera_controller.configure(player, player_camera, preview_camera, match_state)

	weapon_selection_controller = WEAPON_SELECTION_CONTROLLER_SCRIPT.new() as CS16WeaponSelectionController
	weapon_selection_controller.name = "CS16WeaponSelectionController"
	add_child(weapon_selection_controller)
	weapon_selection_controller.configure(weapon_controller, grenade_controller, bomb_controller, match_state, buy_menu, main_menu, player, player_camera)


func _configure_input_router() -> void:
	input_context = GAME_INPUT_CONTEXT_SCRIPT.new() as CS16GameInputContext
	input_context.player = player
	input_context.player_camera = player_camera
	input_context.weapon_controller = weapon_controller
	input_context.match_state = match_state
	input_context.buy_system = buy_system
	input_context.buy_menu = buy_menu
	input_context.bomb_controller = bomb_controller
	input_context.grenade_controller = grenade_controller
	input_context.main_menu = main_menu
	input_context.radio_controller = radio_controller
	input_context.player_team_controller = player_team_controller
	input_context.inventory_controller = weapon_selection_controller
	input_context.debug_camera_controller = debug_camera_controller
	input_context.command_processor = player_command_processor
	player_command_processor.configure(input_context)
	local_player_input_adapter = LOCAL_PLAYER_INPUT_ADAPTER_SCRIPT.new() as CS16LocalPlayerInputAdapter
	local_player_input_adapter.name = "CS16LocalPlayerInputAdapter"
	add_child(local_player_input_adapter)
	local_player_input_adapter.configure(player as PmoveCharacter3D, player_command_processor)
	input_context.world_item_manager = world_item_manager
	input_context.escape_handler = Callable(self, "handle_gameplay_escape")
	input_context.nightvision_refresh = Callable(self, "_update_nightvision_overlay")
	input_router.configure(input_context)


func _create_map_gameplay_zones() -> void:
	map_gameplay_zones = CS16MapGameplayZones.new()
	map_gameplay_zones.name = "CS16MapGameplayZones"
	add_child(map_gameplay_zones)
	map_gameplay_zones.configure(player, map_definition, buy_system, buy_menu, bomb_controller)
	map_gameplay_zones.configure_map_zones(map_instance)


func _on_team_selected(team_value: int) -> void:
	if player_team_controller == null or not player_team_controller.select_team(team_value):
		return
	if weapon_selection_controller != null:
		weapon_selection_controller.reset_inventory_history()
	debug_camera_active = player_team_controller.debug_camera_active
	if debug_camera_controller != null:
		debug_camera_controller.set_active(team_value == MATCH_STATE_SCRIPT.Team.SPECTATOR)
	if team_value != MATCH_STATE_SCRIPT.Team.SPECTATOR and map_gameplay_zones != null:
		map_gameplay_zones.call_deferred("sync_player_buy_zone_membership")


func _count_visible_map_meshes(node: Node) -> int:
	var count := 0
	if node is MeshInstance3D:
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh != null and mesh_instance.is_visible_in_tree():
			count += 1
	for child in node.get_children():
		count += _count_visible_map_meshes(child)
	return count


func _on_start_requested(rules: Dictionary) -> void:
	if map_instance == null or not is_instance_valid(map_instance) or not map_instance.is_inside_tree():
		push_error("Cannot start the classic match: the selected map is not loaded.")
		return
	if match_state == null or not match_state.configure_rules(rules):
		push_error("Could not apply the selected CS16 match rules before team selection.")
		return
	map_instance.visible = true
	if main_menu != null:
		main_menu.begin_match_setup()
	if buy_menu != null:
		# Keep team selection above the menu CanvasLayer so the transition is
		# deterministic in exported builds as well as in the editor.
		buy_menu.layer = 21
		buy_menu.show_team_selection()
	else:
		push_error("Could not open CT/T team selection after choosing a match mode.")


func _on_team_selected_start_menu(_team_value: int) -> void:
	_hide_weapon_selection()
	if main_menu != null:
		main_menu.mark_game_started()


func _respawn_for_round() -> void:
	if debug_camera_controller != null:
		debug_camera_controller.set_active(false)
	for temporary_effect in get_tree().get_nodes_in_group("cs16_round_temporary_effects"):
		temporary_effect.queue_free()
	if player_team_controller != null:
		player_team_controller.respawn_for_round()
	if weapon_selection_controller != null:
		weapon_selection_controller.reset_inventory_history()
	if player_camera != null:
		player_camera.make_current()


func _find_entity_by_class(node: Node, entity_class: String) -> Node:
	var entity: Dictionary = node.get_meta("entity", {})
	if str(entity.get("classname", "")) == entity_class:
		return node
	for child in node.get_children():
		var found := _find_entity_by_class(child, entity_class)
		if found != null:
			return found
	return null


func _get_spawn_data(team_value: int) -> Dictionary:
	var spawn_class := String(map_definition.ct_spawn_class if team_value == MATCH_STATE_SCRIPT.Team.COUNTER_TERRORISTS else map_definition.t_spawn_class)
	return map_manager.get_spawn_data(spawn_class)


func _create_player() -> void:
	var initial_spawn := _get_spawn_data(MATCH_STATE_SCRIPT.Team.COUNTER_TERRORISTS)
	var created_player: Dictionary = PLAYER_FACTORY_SCRIPT.new().create_player(
		self,
		initial_spawn,
		surface_query,
		_on_player_died,
		_on_equipment_throw_released
	)
	player = created_player.get("player") as CharacterBody3D
	grenade_controller = created_player.get("grenade_controller") as CS16GrenadeController
	weapon_controller = created_player.get("weapon_controller") as CS16WeaponController
	player_camera = created_player.get("player_camera") as Camera3D


func _on_player_died(_source: Node) -> void:
	if player_team_controller != null:
		player_team_controller.handle_player_died()
	if weapon_selection_controller != null:
		weapon_selection_controller.reset_inventory_history()
	var death_delay := 3.0
	if player != null:
		var player_visual := player.get_node_or_null("CharacterVisual") as CS16PlayerVisual
		if player_visual != null:
			death_delay += player_visual.get_death_animation_duration()
	get_tree().create_timer(death_delay).timeout.connect(_enter_death_spectator)


func _enter_death_spectator() -> void:
	if player_team_controller == null or player_team_controller.is_player_alive():
		return
	if debug_camera_controller != null:
		debug_camera_controller.enter_death_spectator()


func _is_player_alive() -> bool:
	return player_team_controller.is_player_alive() if player_team_controller != null else false


func _try_pickup_world_items() -> bool:
	return world_item_manager.try_pickup_world_items() if world_item_manager != null else false


func _clear_round_drops() -> void:
	if world_item_manager != null:
		world_item_manager.clear_round_drops()


func _create_preview_camera() -> void:
	preview_camera = Camera3D.new()
	preview_camera.name = "FreeFlyInspectionCamera"
	preview_camera.position = _get_spawn_data(MATCH_STATE_SCRIPT.Team.COUNTER_TERRORISTS).position + Vector3.UP * (53.0 * CS16_CONFIG.UNIT_SCALE)
	preview_camera.rotation = Vector3(LOOK_PITCH, LOOK_YAW, 0.0)
	preview_camera.fov = 90.0
	preview_camera.cull_mask = 1 | MAP_VISUAL_LAYER | PLAYER_MODEL_VISUAL_LAYER
	add_child(preview_camera)
	preview_camera.make_current()


func _create_input_actions() -> void:
	if input_router != null:
		input_router.create_input_actions()

func _get_viewmodel() -> CS16ViewModel:
	if player_camera == null:
		return null
	return player_camera.get_node_or_null("ViewModel") as CS16ViewModel


func _on_equipment_throw_released() -> void:
	if grenade_controller == null or not grenade_controller.throw_selected():
		return
	var viewmodel := _get_viewmodel()
	if viewmodel != null:
		if grenade_controller.has_selected_grenade():
			viewmodel.set_equipment(grenade_controller.selected_grenade)
		elif weapon_controller != null:
			viewmodel.set_weapon(weapon_controller.current_weapon)
	if weapon_selection_controller != null:
		weapon_selection_controller.sync_automatic_inventory_fallback()


func _on_bomb_planted(_site: String) -> void:
	var viewmodel := _get_viewmodel()
	if viewmodel != null and weapon_controller != null:
		viewmodel.set_weapon(weapon_controller.current_weapon)
	if weapon_selection_controller != null:
		weapon_selection_controller.sync_automatic_inventory_fallback()


func _on_bomb_state_changed(state: int) -> void:
	var viewmodel := _get_viewmodel()
	if viewmodel != null:
		if state == CS16BombController.BombState.CARRIED:
			viewmodel.cancel_equipment_plant()
		elif state in [CS16BombController.BombState.DROPPED, CS16BombController.BombState.PLANTED]:
			if weapon_controller != null and viewmodel.equipment_name == "c4":
				viewmodel.set_weapon(weapon_controller.current_weapon)
	if weapon_selection_controller != null:
		weapon_selection_controller.sync_automatic_inventory_fallback()


func _clear_special_item_selection() -> void:
	if grenade_controller != null:
		grenade_controller.clear_selection()
	if bomb_controller != null:
		bomb_controller.clear_selection()



func _get_inventory_selection_candidates() -> Array[String]:
	return weapon_selection_controller.get_inventory_selection_candidates() if weapon_selection_controller != null else []

func _current_inventory_selection() -> String:
	return weapon_selection_controller.current_inventory_selection() if weapon_selection_controller != null else ""

func _show_weapon_selection(slot: int, candidates: Array[String], selected_index: int) -> void:
	if weapon_selection_controller != null:
		weapon_selection_controller.show_weapon_selection(slot, candidates, selected_index)

func _hide_weapon_selection() -> void:
	if weapon_selection_controller != null:
		weapon_selection_controller.hide_weapon_selection()

func _open_weapon_slot(slot: int) -> bool:
	return weapon_selection_controller.open_weapon_slot(slot) if weapon_selection_controller != null else false

func _select_inventory_item(item_name: String) -> bool:
	return weapon_selection_controller.select_inventory_item(item_name) if weapon_selection_controller != null else false

func _confirm_weapon_selection() -> bool:
	return weapon_selection_controller.confirm_weapon_selection() if weapon_selection_controller != null else false

func _cycle_weapon_selection(direction: int) -> bool:
	return weapon_selection_controller.cycle_weapon_selection(direction) if weapon_selection_controller != null else false

func _ensure_key_action(action: StringName, keycode: int) -> void:
	var router = input_router if input_router != null else GAME_INPUT_ROUTER_SCRIPT.new()
	router.ensure_key_action(action, keycode)


func _event_keycode(event: InputEvent) -> int:
	var router = input_router if input_router != null else GAME_INPUT_ROUTER_SCRIPT.new()
	return router.event_keycode(event)


func _is_action_pressed(event: InputEvent, action_name: StringName, default_keycode: int) -> bool:
	var router = input_router if input_router != null else GAME_INPUT_ROUTER_SCRIPT.new()
	return router.is_action_pressed(event, action_name, default_keycode)


func _handle_weapon_selection_key(event: InputEventKey) -> bool:
	return weapon_selection_controller.handle_weapon_selection_key(event) if weapon_selection_controller != null else false

func _cycle_inventory_selection(direction: int) -> bool:
	return weapon_selection_controller.cycle_inventory_selection(direction) if weapon_selection_controller != null else false

func _unhandled_input(event: InputEvent) -> void:
	if input_router != null:
		input_router.handle_unhandled_input(event)

func _handle_primary_attack() -> void:
	if weapon_selection_controller != null:
		weapon_selection_controller.handle_primary_attack()

func _process_mouse_motion(mouse_delta: Vector2) -> void:
	if input_router != null:
		input_router.process_mouse_motion(mouse_delta)

func _rotate_debug_camera(mouse_delta: Vector2, invert_y: float = 1.0) -> void:
	if debug_camera_controller != null:
		debug_camera_controller.rotate_camera(mouse_delta, invert_y)

func _toggle_debug_camera() -> void:
	if debug_camera_controller != null:
		debug_camera_controller.toggle()

func _process(delta: float) -> void:
	if debug_camera_controller != null:
		debug_camera_controller.update(delta)
	_update_nightvision_overlay()

func _now_seconds() -> float:
	return float(Time.get_ticks_msec()) / 1000.0


func _goldsrc_spawn_to_godot_feet(origin: Vector3) -> Vector3:
	return map_manager.goldsrc_spawn_to_godot_feet(origin)


func _create_world_environment() -> void:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = CS16_SKYBOX_SCRIPT.create_sky(1.0)
	environment.background_energy_multiplier = 1.0
	if environment.sky == null:
		push_error("CS16 native procedural desert sky could not be created.")
		environment.background_mode = Environment.BG_COLOR
		environment.background_color = Color(0.18, 0.22, 0.27, 1.0)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.5355, 0.5355, 0.5355)
	environment.ambient_light_energy = 0.50

	var world_environment := WorldEnvironment.new()
	world_environment.name = "WorldEnvironment"
	world_environment.environment = environment
	_world_environment = world_environment
	_world_environment.environment.adjustment_enabled = true
	_world_environment.environment.adjustment_brightness = main_menu.brightness if main_menu != null else 1.15
	_world_environment.environment.adjustment_contrast = 0.90
	add_child(world_environment)
