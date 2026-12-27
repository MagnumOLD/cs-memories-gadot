extends Node3D
## First-person de_dust2 prototype with an optional free-fly inspection camera.

const MAP_PATH := "res://maps/imported/de_dust2.scn"
const CS16_BAKED_SKY_LIGHT := Vector3(0.16, 0.16, 0.16)
# Fitted from de_dust2's original BSP lightmaps by GoldSrc sun_fraction.
const CS16_DYNAMIC_SUN_ENERGY := 0.2692
# Static dependency ensures the canonical BSP scene is included in exported PCK files.
const MAP_SCENE: PackedScene = preload("res://maps/imported/de_dust2.scn")
const ROOF_RUNTIME_SCRIPT = preload("res://scripts/cs16_roof_runtime.gd")
const CS16_SKYBOX_SCRIPT = preload("res://scripts/cs16_skybox.gd")
const PLAYER_SCENE := preload("res://scenes/player.tscn")
const CS16_CONFIG := preload("res://scripts/cs16_movement_config.gd")
const MATCH_STATE_SCRIPT := preload("res://scripts/cs16_match_state.gd")
const BUY_SYSTEM_SCRIPT := preload("res://scripts/cs16_buy_system.gd")
const BUY_MENU_SCRIPT := preload("res://scripts/cs16_buy_menu.gd")
const GRENADE_CONTROLLER_SCRIPT := preload("res://scripts/cs16_grenade_controller.gd")
const BOMB_CONTROLLER_SCRIPT := preload("res://scripts/cs16_bomb_controller.gd")
const ROUND_CONTROLLER_SCRIPT := preload("res://scripts/cs16_round_controller.gd")
const RADIO_CONTROLLER_SCRIPT := preload("res://scripts/cs16_radio_controller.gd")

# First original CT spawn: info_player_start at (448, 2464, -88), angles 255.
# GoldSrc BSP axes map to Godot as (-X, Z, Y); the player origin is feet-based.
const PLAYER_START_ORIGIN_GOLDSRC := Vector3(448.0, 2464.0, -88.0)
const PLAYER_HULL_MIN_Z_GOLDSRC := -36.0
const PLAYER_START_YAW_GOLDSRC := 255.0
const BSP_IMPORTER_YAW_OFFSET_DEGREES := 90.0
const MAP_VISUAL_LAYER := 2
const PLAYER_MODEL_VISUAL_LAYER := 8
const LOOK_YAW := 0.56
const LOOK_PITCH := -0.08

var player
var player_camera: Camera3D
var weapon_controller: CS16WeaponController
var surface_query: CS16SurfaceQuery
var preview_camera: Camera3D
var debug_camera_active := false
var map_instance: Node3D
var match_state: CS16MatchState
var buy_system: CS16BuySystem
var buy_menu: CS16BuyMenu
var grenade_controller
var bomb_controller
var round_controller
var radio_controller: CS16RadioController
var main_menu: CS16MainMenu
var _world_environment: WorldEnvironment
var buy_zone_areas: Array[Area3D] = []
var _filtered_mouse_motion := Vector2.ZERO
var weapon_selection_slot := 0
var weapon_selection_candidates: Array[String] = []
var _weapon_selection_hide_at := -1.0
var weapon_selection_index := 0
var _gamma_layer: CanvasLayer
var _gamma_rect: ColorRect
var _gamma_material: ShaderMaterial


func _ready() -> void:
	var packed_map := MAP_SCENE
	if packed_map == null:
		push_error("The canonical de_dust2 scene could not be loaded: " + MAP_PATH)
		return

	map_instance = packed_map.instantiate()
	if map_instance == null:
		push_error("The canonical de_dust2 PackedScene could not be instantiated.")
		return
	map_instance.name = "de_dust2"
	map_instance.visible = true
	var roof_shadow_materials := ROOF_RUNTIME_SCRIPT.apply_shadow_material_overrides(map_instance)
	print("de_dust2 runtime shadow materials assigned to authored roofs: ", roof_shadow_materials)
	add_child(map_instance)
	var visible_map_meshes := _count_visible_map_meshes(map_instance)
	print("de_dust2 visible map meshes: ", visible_map_meshes)
	if visible_map_meshes == 0:
		push_error("The canonical de_dust2 scene contains no visible MeshInstance3D geometry. Refusing to start an empty map.")
	_configure_sun_light()
	var disabled_buyzones := _disable_buyzone_collision(map_instance)
	print("de_dust2 non-solid buyzone brushes: ", disabled_buyzones)
	var two_sided_collision_shapes := _enable_concave_backface_collision(map_instance)
	print("de_dust2 two-sided collision enabled: ", two_sided_collision_shapes, " concave shapes")
	surface_query = CS16SurfaceQuery.new()
	surface_query.name = "CS16SurfaceQuery"
	add_child(surface_query)
	var material_proxy_count := surface_query.build_from_map(map_instance)
	print("de_dust2 special bullet material surfaces: ", material_proxy_count)

	_create_world_environment()
	_create_input_actions()
	_configure_audio_buses()
	_create_player()
	_create_preview_camera()
	_setup_buy_zones(map_instance)
	_create_match_and_buy_ui()
	_create_gamma_overlay()
	_setup_bomb_zones(map_instance)

	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	print("CS Memories: de_dust2 buy prototype ready. Select CT/T, B opens buy menu, WASD/mouse, Space jump, Ctrl crouch, Shift walk. LMB fire/throw/plant, RMB secondary, R reload, 4/V selects grenades, 5 selects C4, E defuses/picks up, G drops, F1 free-fly.")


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
	var is_escape: bool = event is InputEventKey and event.pressed and not event.echo and _event_keycode(event) == KEY_ESCAPE
	var escape_overlay_was_open: bool = is_escape and _has_gameplay_escape_overlay()
	var was_paused: bool = main_menu != null and main_menu.is_game_paused()
	_unhandled_input(event)
	# The root menu owns physical keyboard input while the match lives in a
	# SubViewport. Keep the match handler responsible for closing overlays, but
	# guarantee that an unconsumed Escape reaches the pause transition.
	if is_escape and not escape_overlay_was_open and not was_paused and main_menu != null and main_menu.game_started and not main_menu.is_game_paused():
		main_menu.toggle_pause()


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
	bomb_controller.configure(match_state, buy_system, player)
	if not bomb_controller.bomb_planted.is_connected(_on_bomb_planted):
		bomb_controller.bomb_planted.connect(_on_bomb_planted)
	if not bomb_controller.bomb_state_changed.is_connected(_on_bomb_state_changed):
		bomb_controller.bomb_state_changed.connect(_on_bomb_state_changed)
	round_controller = ROUND_CONTROLLER_SCRIPT.new()
	round_controller.name = "RoundController"
	add_child(round_controller)
	round_controller.configure(match_state, buy_system, bomb_controller, grenade_controller, player, self)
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


func _on_team_selected(team_value: int) -> void:
	if weapon_controller != null:
		weapon_controller.set_primary_attack_held(false)
	if team_value == MATCH_STATE_SCRIPT.Team.SPECTATOR:
		if player_camera != null and preview_camera != null:
			preview_camera.global_transform = player_camera.global_transform
		player.velocity = Vector3.ZERO
		player.set_physics_process(false)
		player.visible = false
		if player_camera != null:
			player_camera.current = false
		_register_player_team(team_value)
		debug_camera_active = true
		if preview_camera != null:
			preview_camera.make_current()
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		return
	player.visible = true
	debug_camera_active = false
	var spawn_class := "info_player_start" if team_value == MATCH_STATE_SCRIPT.Team.COUNTER_TERRORISTS else "info_player_deathmatch"
	var spawn := _find_entity_by_class(map_instance, spawn_class)
	if spawn == null:
		push_error("Could not find original de_dust2 spawn for selected team: " + spawn_class)
		return
	var entity: Dictionary = spawn.get_meta("entity", {})
	var origin_values := str(entity.get("origin", "")).split(" ", false)
	if origin_values.size() < 3:
		push_error("Selected team spawn has no valid GoldSrc origin.")
		return
	var origin := Vector3(float(origin_values[0]), float(origin_values[1]), float(origin_values[2]))
	player.global_position = _goldsrc_spawn_to_godot_feet(origin)
	var angles := str(entity.get("angles", "0 0 0")).split(" ", false)
	if angles.size() >= 2:
		player.rotation.y = deg_to_rad(float(angles[1]) + BSP_IMPORTER_YAW_OFFSET_DEGREES)
	player.velocity = Vector3.ZERO
	var starting_weapon := "usp" if team_value == MATCH_STATE_SCRIPT.Team.COUNTER_TERRORISTS else "glock18"
	if weapon_controller != null and not weapon_controller.set_starting_weapon(starting_weapon):
		push_error("Could not initialize the selected team's CS 1.6 starting weapon: " + starting_weapon)
		return
	var player_visual := player.get_node_or_null("CharacterVisual") as CS16PlayerVisual
	var starting_model := buy_menu.selected_model if buy_menu != null else ""
	if starting_model.is_empty():
		starting_model = "urban" if team_value == MATCH_STATE_SCRIPT.Team.COUNTER_TERRORISTS else "leet"
	if player_visual != null and not player_visual.set_model(starting_model):
		push_error("Could not initialize the selected team's classic player model: " + starting_model)
		return
	player.set_physics_process(true)
	_register_player_team(team_value)
	if player_camera != null:
		player_camera.make_current()
	call_deferred("_sync_player_buy_zone_membership")
	if bomb_controller != null:
		if team_value == MATCH_STATE_SCRIPT.Team.TERRORISTS:
			bomb_controller.assign_bomb(player)
		else:
			bomb_controller.clear_carried_bomb()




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
		push_error("Cannot start the classic match: the authored de_dust2 map is not loaded.")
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


func _register_player_team(team_value: int) -> void:
	player.remove_from_group("cs16_team_t")
	player.remove_from_group("cs16_team_ct")
	if team_value == MATCH_STATE_SCRIPT.Team.TERRORISTS:
		player.add_to_group("cs16_team_t")
	elif team_value == MATCH_STATE_SCRIPT.Team.COUNTER_TERRORISTS:
		player.add_to_group("cs16_team_ct")


func _respawn_for_round() -> void:
	if match_state == null or player == null:
		return
	var team_value := match_state.team
	var spawn_class := "info_player_start" if team_value == MATCH_STATE_SCRIPT.Team.COUNTER_TERRORISTS else "info_player_deathmatch"
	var spawn := _find_entity_by_class(map_instance, spawn_class)
	if spawn != null:
		var entity: Dictionary = spawn.get_meta("entity", {})
		var origin_values := str(entity.get("origin", "")).split(" ", false)
		if origin_values.size() >= 3:
			var origin := Vector3(float(origin_values[0]), float(origin_values[1]), float(origin_values[2]))
			player.global_position = _goldsrc_spawn_to_godot_feet(origin)
		var angles := str(entity.get("angles", "0 0 0")).split(" ", false)
		if angles.size() >= 2:
			player.rotation.y = deg_to_rad(float(angles[1]) + BSP_IMPORTER_YAW_OFFSET_DEGREES)
	player.velocity = Vector3.ZERO
	player.set_physics_process(true)
	var damageable := player.get_node("CS16Damageable") as CS16Damageable
	damageable.health = 100.0
	damageable.is_alive = true
	damageable.armor = 0.0
	damageable.has_helmet = false
	var starting_weapon := "usp" if team_value == MATCH_STATE_SCRIPT.Team.COUNTER_TERRORISTS else "glock18"
	weapon_controller.set_starting_weapon(starting_weapon)
	_register_player_team(team_value)
	if team_value == MATCH_STATE_SCRIPT.Team.TERRORISTS and bomb_controller != null:
		bomb_controller.assign_bomb(player)
	if buy_menu != null and buy_menu.visible_menu:
		buy_menu.hide_menu()


func _find_entity_by_class(node: Node, entity_class: String) -> Node:
	var entity: Dictionary = node.get_meta("entity", {})
	if str(entity.get("classname", "")) == entity_class:
		return node
	for child in node.get_children():
		var found := _find_entity_by_class(child, entity_class)
		if found != null:
			return found
	return null


func _setup_buy_zones(node: Node) -> void:
	if node.name.begins_with("func_buyzone"):
		var entity: Dictionary = node.get_meta("entity", {})
		var team_value := int(entity.get("team", "0"))
		var volume := node.get_node_or_null("Volume") as Area3D
		if volume != null and team_value in [MATCH_STATE_SCRIPT.Team.TERRORISTS, MATCH_STATE_SCRIPT.Team.COUNTER_TERRORISTS]:
			volume.collision_layer = 0
			volume.collision_mask = player.collision_layer if player != null else 0
			volume.monitoring = true
			volume.monitorable = true
			volume.body_entered.connect(_on_buy_zone_entered.bind(team_value))
			volume.body_exited.connect(_on_buy_zone_exited.bind(team_value))
			buy_zone_areas.append(volume)
			print("Enabled original buy zone: ", node.name, " team=", team_value, " player_layer=", player.collision_layer if player != null else 0)
	for child in node.get_children():
		_setup_buy_zones(child)


func _sync_player_buy_zone_membership() -> void:
	if player == null or buy_system == null:
		return
	await get_tree().physics_frame
	for volume in buy_zone_areas:
		if not is_instance_valid(volume) or not volume.monitoring:
			continue
		if volume.get_overlapping_bodies().has(player):
			var entity: Dictionary = volume.get_parent().get_meta("entity", {})
			var team_value := int(entity.get("team", "0"))
			if team_value in [MATCH_STATE_SCRIPT.Team.TERRORISTS, MATCH_STATE_SCRIPT.Team.COUNTER_TERRORISTS]:
				buy_system.set_buy_zone(team_value, true)
				if buy_menu != null and buy_menu.visible_menu:
					buy_menu.call("_refresh_items")
				return
	buy_system.set_buy_zone(0, false)
	if buy_menu != null and buy_menu.visible_menu:
		buy_menu.call("_refresh_items")


func _on_buy_zone_entered(body: Node3D, team_value: int) -> void:
	if body == player and buy_system != null:
		buy_system.set_buy_zone(team_value, true)
		if buy_menu != null and buy_menu.visible_menu:
			buy_menu.call("_refresh_items")


func _on_buy_zone_exited(body: Node3D, team_value: int) -> void:
	if body == player and buy_system != null and buy_system.buy_zone_team == team_value:
		buy_system.set_buy_zone(team_value, false)
		if buy_menu != null and buy_menu.visible_menu:
			buy_menu.call("_refresh_items")



func _setup_bomb_zones(node: Node) -> void:
	var entity: Dictionary = node.get_meta("entity", {})
	if String(entity.get("classname", "")) == "func_illusionary":
		# GoldSrc func_illusionary brushes are explicitly non-solid; imported AnimatableBody3D nodes otherwise default to collision layer 1.
		var illusionary_brush := node as CollisionObject3D
		if illusionary_brush != null:
			illusionary_brush.collision_layer = 0
			illusionary_brush.collision_mask = 0
	if node.name.begins_with("func_bomb_target"):
		var target_name := str(entity.get("target", ""))
		var site := "A" if target_name == "tgt_a" else "B" if target_name == "tgt_b" else ""
		# GoldSrc func_bomb_target brushes are triggers, not solid world geometry.
		# The imported BSP scene contains a solid AnimatableBody3D collision shape
		# as well as the separate Area3D volume; leaving its default layer enabled
		# blocks the player from entering the bombsite.
		var bomb_brush := node as CollisionObject3D
		if bomb_brush != null:
			bomb_brush.collision_layer = 0
			bomb_brush.collision_mask = 0
		var volume := node.get_node_or_null("Volume") as Area3D
		if volume != null and not site.is_empty():
			volume.collision_layer = 0
			volume.collision_mask = 2
			volume.monitoring = true
			volume.monitorable = true
			volume.body_entered.connect(_on_bomb_zone_entered.bind(site))
			volume.body_exited.connect(_on_bomb_zone_exited.bind(site))
			print("Enabled original C4 bombsite ", site, ": ", node.name)
	for child in node.get_children():
		_setup_bomb_zones(child)


func _on_bomb_zone_entered(body: Node3D, site: String) -> void:
	if body == player and bomb_controller != null:
		bomb_controller.set_bomb_zone(site, true)


func _on_bomb_zone_exited(body: Node3D, site: String) -> void:
	if body == player and bomb_controller != null:
		bomb_controller.set_bomb_zone(site, false)


static func goldsrc_sun_ray_direction(yaw_degrees: float, pitch_degrees: float) -> Vector3:
	# GoldSrc light_environment angles use the standard yaw/pitch direction vector.
	# Convert its ray direction from BSP axes to Godot axes.
	var yaw := deg_to_rad(yaw_degrees)
	var pitch := deg_to_rad(pitch_degrees)
	var goldsrc_direction := Vector3(
		cos(pitch) * cos(yaw),
		cos(pitch) * sin(yaw),
		sin(pitch)
	)
	return Vector3(-goldsrc_direction.x, goldsrc_direction.z, goldsrc_direction.y).normalized()


func _configure_goldsrc_sun_materials(root: Node) -> int:
	if root == null:
		return 0
	var configured_surfaces := 0
	# GoldSrc's shader performs its texture/lightmap multiplication in gamma
	# space. Forward+/Mobile render in linear space and encode on output, so
	# the final GoldSrc sRGB value must be converted back to linear first.
	var linear_output := RenderingServer.get_current_rendering_method() != &"gl_compatibility"
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		if mesh_instance == null or mesh_instance.mesh == null:
			continue
		for surface_index in range(mesh_instance.mesh.get_surface_count()):
			var material := mesh_instance.mesh.surface_get_material(surface_index) as ShaderMaterial
			if material == null or material.shader == null:
				continue
			if not material.shader.code.contains("cs16_sun_hook.gdshaderinc"):
				continue
			var sun_texture := material.get_shader_parameter("lm_sun") as Texture2D
			if sun_texture == null:
				continue
			material.set_shader_parameter("cs16_baked_sky_light", CS16_BAKED_SKY_LIGHT)
			material.set_shader_parameter("linear_output", linear_output)
			configured_surfaces += 1
	return configured_surfaces


func _configure_sun_light() -> void:
	var directional_lights: Array[DirectionalLight3D] = []
	_collect_directional_lights(self, directional_lights)

	var sun: DirectionalLight3D
	if directional_lights.is_empty():
		sun = DirectionalLight3D.new()
		sun.name = "SunLight"
		add_child(sun)
	else:
		# Prefer the explicitly named map light; otherwise reuse the first
		# existing directional light instead of creating a duplicate.
		sun = directional_lights[0]
		for light in directional_lights:
			if light.name == "SunLight":
				sun = light
				break
		for light in directional_lights:
			if light != sun:
				light.visible = false

	sun.name = "SunLight"
	sun.visible = true
	sun.light_color = Color(1.0, 1.0, 128.0 / 255.0)
	sun.light_energy = CS16_DYNAMIC_SUN_ENERGY
	sun.shadow_enabled = true
	# Keep the directional light on the map but let the native procedural sky stay clear and evenly blue.
	sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY

	# GoldSrc de_dust2 light_environment: angle 43, pitch -60,
	# _light 255 255 128 70. Convert the entity's yaw/pitch direction to Godot
	# axes (-X, Z, Y). DirectionalLight3D emits along -Z.
	var sun_ray_direction := goldsrc_sun_ray_direction(43.0, -60.0)
	sun.global_basis = Basis.looking_at(sun_ray_direction, Vector3.UP)
	var configured_surfaces := _configure_goldsrc_sun_materials(map_instance)
	print("CS16 dynamic sun separation: ", configured_surfaces, " world surfaces retain the retained ambient-sky share (15%); fitted direct sun energy 0.2692 is supplied dynamically with shadows; renderer=", RenderingServer.get_current_rendering_method())
	if configured_surfaces == 0:
		push_error("Sun-aware de_dust2 scene is missing its baked-sky hook or sun-share textures.")


func _collect_directional_lights(node: Node, lights: Array[DirectionalLight3D]) -> void:
	if node is DirectionalLight3D:
		lights.append(node as DirectionalLight3D)
	for child in node.get_children():
		_collect_directional_lights(child, lights)


func _disable_buyzone_collision(node: Node) -> int:
	var disabled := 0
	if node is CollisionObject3D and node.name.begins_with("func_buyzone"):
		node.collision_layer = 0
		node.collision_mask = 0
		disabled += 1
	for child in node.get_children():
		disabled += _disable_buyzone_collision(child)
	return disabled


func _enable_concave_backface_collision(node: Node) -> int:
	var updated := 0
	if node is CollisionShape3D and node.shape is ConcavePolygonShape3D:
		var original_shape: ConcavePolygonShape3D = node.shape
		var two_sided_shape := ConcavePolygonShape3D.new()
		two_sided_shape.margin = original_shape.margin
		two_sided_shape.set_faces(original_shape.get_faces())
		two_sided_shape.backface_collision = true
		node.shape = two_sided_shape
		updated += 1
	for child in node.get_children():
		updated += _enable_concave_backface_collision(child)
	return updated



func _create_player() -> void:
	player = PLAYER_SCENE.instantiate()
	player.name = "Player"
	player.add_to_group("cs16_players")
	player.position = _goldsrc_spawn_to_godot_feet(PLAYER_START_ORIGIN_GOLDSRC)
	player.rotation.y = deg_to_rad(PLAYER_START_YAW_GOLDSRC + BSP_IMPORTER_YAW_OFFSET_DEGREES)
	player.config = CS16_CONFIG.create()
	player.action_left = &"cs_move_left"
	player.action_right = &"cs_move_right"
	player.action_forward = &"cs_move_forward"
	player.action_back = &"cs_move_back"
	player.action_jump = &"cs_jump"
	player.action_crouch = &"cs_crouch"
	player.action_walk = &"cs_walk"
	add_child(player)
	grenade_controller = GRENADE_CONTROLLER_SCRIPT.new()
	grenade_controller.name = "GrenadeController"
	player.add_child(grenade_controller)
	var damageable := player.get_node_or_null("CS16Damageable") as CS16Damageable
	if damageable != null and not damageable.died.is_connected(_on_player_died):
		damageable.died.connect(_on_player_died)
	player.set_physics_process(false)
	player.visible = false
	weapon_controller = player.get_node("WeaponController") as CS16WeaponController
	if weapon_controller != null:
		weapon_controller.set_surface_query(surface_query)

	# The initial USP uses the original 250 Units/s pistol movement speed.
	player.contacts.unit = CS16_CONFIG.UNIT_SCALE
	player.game_speed_scale = 250.0 / 320.0
	player_camera = player.get_node("Camera3D") as Camera3D
	var viewmodel := _get_viewmodel()
	if viewmodel != null and not viewmodel.equipment_throw_released.is_connected(_on_equipment_throw_released):
		viewmodel.equipment_throw_released.connect(_on_equipment_throw_released)
	# Keep the player camera inactive until team and player model selection finish.
	player_camera.current = false


func _on_player_died(_source: Node) -> void:
	if player == null:
		return
	if weapon_controller != null:
		weapon_controller.set_primary_attack_held(false)
	player.velocity = Vector3.ZERO
	player.set_physics_process(false)
	if weapon_controller != null:
		weapon_controller.drop_primary_on_death()
	if grenade_controller != null:
		grenade_controller.drop_all()
	if bomb_controller != null:
		bomb_controller.drop_carried_bomb()


func _is_player_alive() -> bool:
	if player == null:
		return false
	var damageable := player.get_node_or_null("CS16Damageable") as CS16Damageable
	return damageable != null and damageable.is_alive


func _try_pickup_world_items() -> bool:
	if not _is_player_alive():
		return false
	for candidate in get_tree().get_nodes_in_group("cs16_world_items"):
		if is_instance_valid(candidate) and candidate.has_method("try_pickup"):
			if bool(candidate.call("try_pickup", player)):
				return true
	return false


func _clear_round_drops() -> void:
	for group_name in ["cs16_world_weapons", "cs16_world_items"]:
		for item in get_tree().get_nodes_in_group(group_name):
			if is_instance_valid(item):
				item.queue_free()


func _create_preview_camera() -> void:
	preview_camera = Camera3D.new()
	preview_camera.name = "FreeFlyInspectionCamera"
	preview_camera.position = _goldsrc_spawn_to_godot_feet(PLAYER_START_ORIGIN_GOLDSRC) + Vector3.UP * (53.0 * CS16_CONFIG.UNIT_SCALE)
	preview_camera.rotation = Vector3(LOOK_PITCH, LOOK_YAW, 0.0)
	preview_camera.fov = 90.0
	preview_camera.cull_mask = 1 | MAP_VISUAL_LAYER | PLAYER_MODEL_VISUAL_LAYER
	add_child(preview_camera)
	preview_camera.make_current()


func _create_input_actions() -> void:
	_ensure_key_action(&"cs_move_forward", KEY_W)
	_ensure_key_action(&"cs_move_back", KEY_S)
	_ensure_key_action(&"cs_move_left", KEY_A)
	_ensure_key_action(&"cs_move_right", KEY_D)
	_ensure_key_action(&"cs_jump", KEY_SPACE)
	_ensure_key_action(&"cs_crouch", KEY_CTRL)
	_ensure_key_action(&"cs_walk", KEY_SHIFT)


func _ensure_key_action(action: StringName, keycode: int) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	elif not InputMap.action_get_events(action).is_empty():
		return
	var event := InputEventKey.new()
	event.physical_keycode = keycode
	InputMap.action_add_event(action, event)


func _event_keycode(event: InputEvent) -> int:
	if not (event is InputEventKey):
		return KEY_NONE
	var key_event := event as InputEventKey
	return int(key_event.physical_keycode if key_event.physical_keycode != 0 else key_event.keycode)


func _is_action_pressed(event: InputEvent, action_name: StringName, default_keycode: int) -> bool:
	if not (event is InputEventKey):
		return false
	var key_event := event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return false
	if InputMap.has_action(action_name):
		if key_event.is_action_pressed(action_name):
			return true
		return _matches_bound_key(key_event, action_name)
	return _event_keycode(key_event) == default_keycode


func _is_action_released(event: InputEvent, action_name: StringName, default_keycode: int) -> bool:
	if not (event is InputEventKey):
		return false
	var key_event := event as InputEventKey
	if key_event.pressed:
		return false
	if InputMap.has_action(action_name):
		if key_event.is_action_released(action_name):
			return true
		return _matches_bound_key(key_event, action_name)
	return _event_keycode(key_event) == default_keycode


func _matches_bound_key(event: InputEventKey, action_name: StringName) -> bool:
	for binding in InputMap.action_get_events(action_name):
		if not (binding is InputEventKey):
			continue
		var bound_key := binding as InputEventKey
		if bound_key.physical_keycode != 0 and event.physical_keycode == bound_key.physical_keycode:
			return true
		if bound_key.keycode != 0 and event.keycode == bound_key.keycode:
			return true
	return false



func _get_viewmodel() -> CS16ViewModel:
	if player_camera == null:
		return null
	return player_camera.get_node_or_null("ViewModel") as CS16ViewModel


func _on_equipment_throw_released() -> void:
	if grenade_controller == null or not grenade_controller.throw_selected():
		return
	var viewmodel := _get_viewmodel()
	if viewmodel == null:
		return
	if grenade_controller.has_selected_grenade():
		viewmodel.set_equipment(grenade_controller.selected_grenade)
	elif weapon_controller != null:
		viewmodel.set_weapon(weapon_controller.current_weapon)


func _on_bomb_planted(_site: String) -> void:
	var viewmodel := _get_viewmodel()
	if viewmodel != null and weapon_controller != null:
		viewmodel.set_weapon(weapon_controller.current_weapon)


func _on_bomb_state_changed(state: int) -> void:
	var viewmodel := _get_viewmodel()
	if viewmodel == null:
		return
	if state == CS16BombController.BombState.CARRIED:
		viewmodel.cancel_equipment_plant()
	elif state in [CS16BombController.BombState.DROPPED, CS16BombController.BombState.PLANTED]:
		if weapon_controller != null and viewmodel.equipment_name == "c4":
			viewmodel.set_weapon(weapon_controller.current_weapon)


func _clear_special_item_selection() -> void:
	if grenade_controller != null:
		grenade_controller.clear_selection()
	if bomb_controller != null:
		bomb_controller.clear_selection()



func _get_inventory_selection_candidates() -> Array[String]:
	var candidates: Array[String] = []
	if weapon_controller != null:
		for weapon_name in CS16WeaponController.PRIMARY_WEAPONS:
			if weapon_controller.owned_weapons.has(weapon_name):
				candidates.append(weapon_name)
		for weapon_name in CS16WeaponController.PISTOL_WEAPONS:
			if weapon_controller.owned_weapons.has(weapon_name):
				candidates.append(weapon_name)
		candidates.append("knife")
	if grenade_controller != null:
		for grenade_name in CS16GrenadeController.GRENADE_ORDER:
			if grenade_controller.get_grenade_count(grenade_name) > 0:
				candidates.append("grenade:" + grenade_name)
	if bomb_controller != null and bomb_controller.has_bomb:
		candidates.append("c4")
	return candidates


func _current_inventory_selection() -> String:
	if bomb_controller != null and bomb_controller.has_selected_bomb():
		return "c4"
	if grenade_controller != null and grenade_controller.has_selected_grenade():
		return "grenade:" + grenade_controller.selected_grenade
	return weapon_controller.current_weapon if weapon_controller != null else ""


func _show_weapon_selection(slot: int, candidates: Array[String], selected_index: int) -> void:
	weapon_selection_slot = slot
	weapon_selection_candidates = candidates.duplicate()
	weapon_selection_index = clampi(selected_index, 0, maxi(candidates.size() - 1, 0))
	if buy_menu != null:
		buy_menu.show_weapon_selection(slot, weapon_selection_candidates, weapon_selection_index)


func _hide_weapon_selection() -> void:
	_weapon_selection_hide_at = -1.0
	weapon_selection_slot = 0
	weapon_selection_candidates.clear()
	weapon_selection_index = 0
	if buy_menu != null:
		buy_menu.hide_weapon_selection()


func _open_weapon_slot(slot: int) -> bool:
	var candidates: Array[String] = []
	if slot == 1 and weapon_controller != null:
		for weapon_name in CS16WeaponController.PRIMARY_WEAPONS:
			if weapon_controller.owned_weapons.has(weapon_name):
				candidates.append(weapon_name)
	elif slot == 2 and weapon_controller != null:
		for weapon_name in CS16WeaponController.PISTOL_WEAPONS:
			if weapon_controller.owned_weapons.has(weapon_name):
				candidates.append(weapon_name)
	elif slot == 3:
		candidates.append("knife")
	elif slot == 4 and grenade_controller != null:
		for grenade_name in CS16GrenadeController.GRENADE_ORDER:
			if grenade_controller.get_grenade_count(grenade_name) > 0:
				candidates.append("grenade:" + grenade_name)
	elif slot == 5 and bomb_controller != null and bomb_controller.has_bomb:
		candidates.append("c4")
	if candidates.is_empty():
		_hide_weapon_selection()
		return true
	var current_index := candidates.find(_current_inventory_selection())
	if current_index < 0:
		current_index = 0
	if main_menu != null and main_menu.weapon_switch_mode > 0 and candidates.size() == 1:
		_select_inventory_item(candidates[current_index])
		_hide_weapon_selection()
	else:
		_show_weapon_selection(slot, candidates, current_index)
	return true


func _select_inventory_item(item_name: String) -> bool:
	var viewmodel := _get_viewmodel()
	if item_name == "c4":
		if grenade_controller != null:
			grenade_controller.clear_selection()
		var selected_bomb := false
		if bomb_controller != null:
			selected_bomb = bomb_controller.select_bomb()
		if selected_bomb and viewmodel != null:
			viewmodel.set_equipment("c4")
		return selected_bomb
	if item_name.begins_with("grenade:"):
		if bomb_controller != null:
			bomb_controller.clear_selection()
		var grenade_type := item_name.trim_prefix("grenade:")
		var selected_grenade := false
		if grenade_controller != null:
			selected_grenade = grenade_controller.select_grenade(grenade_type)
		if selected_grenade and viewmodel != null:
			viewmodel.set_equipment(grenade_type)
		return selected_grenade
	if weapon_controller == null:
		return false
	_clear_special_item_selection()
	if item_name == "knife" and weapon_controller.current_weapon == "knife":
		if viewmodel != null and not viewmodel.equipment_name.is_empty():
			viewmodel.set_weapon("knife")
		return true
	var switched := weapon_controller.switch_weapon(item_name)
	if switched and viewmodel != null and not viewmodel.equipment_name.is_empty():
		viewmodel.set_weapon(weapon_controller.current_weapon)
	return switched


func _confirm_weapon_selection() -> bool:
	if weapon_selection_candidates.is_empty():
		_hide_weapon_selection()
		return false
	var selected := weapon_selection_candidates[weapon_selection_index]
	var changed := _select_inventory_item(selected)
	_hide_weapon_selection()
	return changed


func _cycle_weapon_selection(direction: int) -> bool:
	if direction == 0:
		return false
	if weapon_selection_candidates.is_empty():
		var candidates := _get_inventory_selection_candidates()
		if candidates.size() < 2:
			return false
		var current_index := candidates.find(_current_inventory_selection())
		if current_index < 0:
			current_index = 0
		weapon_selection_index = posmod(current_index + signi(direction), candidates.size())
		_show_weapon_selection(0, candidates, weapon_selection_index)
		return true
	weapon_selection_index = posmod(weapon_selection_index + signi(direction), weapon_selection_candidates.size())
	if buy_menu != null:
		buy_menu.show_weapon_selection(weapon_selection_slot, weapon_selection_candidates, weapon_selection_index)
	return true


func _handle_weapon_selection_key(event: InputEventKey) -> bool:
	if match_state == null or match_state.team not in [MATCH_STATE_SCRIPT.Team.TERRORISTS, MATCH_STATE_SCRIPT.Team.COUNTER_TERRORISTS] or not _is_player_alive():
		return false
	if buy_menu != null and (buy_menu.visible_menu or buy_menu.team_panel.visible or buy_menu.model_panel.visible):
		return false
	var key_code := _event_keycode(event)
	var slot := 0
	if _is_action_pressed(event, "cs_slot1", KEY_1):
		slot = 1
	elif _is_action_pressed(event, "cs_slot2", KEY_2):
		slot = 2
	elif _is_action_pressed(event, "cs_slot3", KEY_3):
		slot = 3
	elif _is_action_pressed(event, "cs_slot4", KEY_4):
		slot = 4
	elif _is_action_pressed(event, "cs_slot5", KEY_5):
		slot = 5
	if slot != 0:
		if weapon_selection_slot == slot and not weapon_selection_candidates.is_empty():
			# GoldSrc SelectSlot advances to the next active position when the
			# same numeric slot is pressed again; it does not confirm the item.
			_cycle_weapon_selection(1)
		else:
			_open_weapon_slot(slot)
		return true
	if not weapon_selection_candidates.is_empty():
		if key_code in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
			_confirm_weapon_selection()
			return true
		if key_code == KEY_UP:
			_cycle_weapon_selection(-1)
			return true
		if key_code == KEY_DOWN:
			_cycle_weapon_selection(1)
			return true
		if key_code >= KEY_1 and key_code <= KEY_9:
			var index := key_code - KEY_1
			if index < weapon_selection_candidates.size():
				weapon_selection_index = index
				_confirm_weapon_selection()
			return true
	if _is_action_pressed(event, "cs_lastinv", KEY_Q):
		_hide_weapon_selection()
		if weapon_controller != null and weapon_controller.switch_to_last_weapon():
			_clear_special_item_selection()
		return true
	return false


func _cycle_inventory_selection(direction: int) -> bool:
	var candidates := _get_inventory_selection_candidates()
	if candidates.size() < 2:
		return false
	var current_index := candidates.find(_current_inventory_selection())
	if current_index < 0:
		current_index = 0
	var next_index := posmod(current_index + signi(direction), candidates.size())
	_show_weapon_selection(0, candidates, next_index)
	var selected := _select_inventory_item(candidates[next_index])
	_weapon_selection_hide_at = _now_seconds() + 0.65
	return selected


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and _is_action_pressed(event, "cs_scoreboard", KEY_TAB):
		if radio_controller == null or not radio_controller.is_menu_open():
			if buy_menu != null:
				buy_menu.set_scoreboard_visible(true)
		var input_viewport := get_viewport()
		if input_viewport != null:
			input_viewport.set_input_as_handled()
		return
	if event is InputEventKey and _is_action_released(event, "cs_scoreboard", KEY_TAB):
		if buy_menu != null:
			buy_menu.set_scoreboard_visible(false)
		var input_viewport := get_viewport()
		if input_viewport != null:
			input_viewport.set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if radio_controller != null and radio_controller.is_menu_open():
			if _is_action_pressed(event, "cs_radio_menu1", KEY_Z):
				radio_controller.close_menu()
			elif _is_action_pressed(event, "cs_radio_menu2", KEY_X):
				radio_controller.open_menu(2)
			elif _is_action_pressed(event, "cs_radio_menu3", KEY_C):
				radio_controller.open_menu(3)
			else:
				radio_controller.handle_menu_key(_event_keycode(event))
			return
		if buy_menu != null and buy_menu.handle_selection_key(_event_keycode(event)):
			return
		if _handle_weapon_selection_key(event):
			return
		if _event_keycode(event) == KEY_N and not debug_camera_active and _is_player_alive() and buy_system != null and buy_system.nightvision_owned and (buy_menu == null or not buy_menu.visible_menu):
			buy_system.toggle_night_vision()
			_update_nightvision_overlay()
			return
		if not debug_camera_active and _is_player_alive() and match_state != null and match_state.team in [MATCH_STATE_SCRIPT.Team.TERRORISTS, MATCH_STATE_SCRIPT.Team.COUNTER_TERRORISTS] and (buy_menu == null or not buy_menu.visible_menu) and radio_controller != null:
			if _is_action_pressed(event, "cs_radio_menu1", KEY_Z):
				radio_controller.toggle_menu()
				return
			if _is_action_pressed(event, "cs_radio_menu2", KEY_X):
				radio_controller.open_menu(2)
				return
			if _is_action_pressed(event, "cs_radio_menu3", KEY_C):
				radio_controller.open_menu(3)
				return
		if _event_keycode(event) == KEY_ESCAPE:
			if not weapon_selection_candidates.is_empty():
				_hide_weapon_selection()
				return
			if buy_menu != null and match_state != null and match_state.team == MATCH_STATE_SCRIPT.Team.NONE and (buy_menu.team_panel.visible or buy_menu.model_panel.visible):
				buy_menu.hide_team_selection_without_choice()
				# Cancelling the first team selection must return to the standalone
				# main menu; otherwise the player is left in an unassigned dead end.
				if main_menu != null:
					main_menu.return_to_main_menu()
			elif buy_menu != null and match_state != null and match_state.team != MATCH_STATE_SCRIPT.Team.NONE and (buy_menu.team_panel.visible or buy_menu.model_panel.visible):
				buy_menu.hide_menu()
			elif buy_menu != null and buy_menu.visible_menu:
				buy_menu.hide_menu()
			elif main_menu != null and main_menu.game_started:
				main_menu.toggle_pause()
			elif main_menu != null and not main_menu.game_started and main_menu.is_menu_visible():
				return
			elif match_state == null or match_state.team != MATCH_STATE_SCRIPT.Team.NONE:
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else Input.MOUSE_MODE_CAPTURED
			return
		if _is_action_pressed(event, "cs_team_menu", KEY_M) and buy_menu != null and match_state != null:
			_hide_weapon_selection()
			if match_state.team != MATCH_STATE_SCRIPT.Team.NONE:
				if weapon_controller != null:
					weapon_controller.set_primary_attack_held(false)
				buy_menu.show_team_selection()
				return
			elif match_state.team == MATCH_STATE_SCRIPT.Team.NONE:
				buy_menu.show_team_selection()
				return
		if _is_action_pressed(event, "cs_buy_menu", KEY_B) and not debug_camera_active and buy_menu != null:
			_hide_weapon_selection()
			if weapon_controller != null:
				weapon_controller.set_primary_attack_held(false)
			buy_menu.toggle_buy_menu()
			return
		if match_state != null and match_state.team == MATCH_STATE_SCRIPT.Team.NONE and buy_menu != null:
			if _event_keycode(event) == KEY_1:
				buy_menu.call("_select_team", MATCH_STATE_SCRIPT.Team.COUNTER_TERRORISTS)
				return
			if _event_keycode(event) == KEY_2:
				buy_menu.call("_select_team", MATCH_STATE_SCRIPT.Team.TERRORISTS)
				return
		if _event_keycode(event) == KEY_F1:
			_toggle_debug_camera()
			return
		if not debug_camera_active and _is_player_alive() and weapon_controller != null and match_state != null and match_state.team in [MATCH_STATE_SCRIPT.Team.TERRORISTS, MATCH_STATE_SCRIPT.Team.COUNTER_TERRORISTS] and (buy_menu == null or not buy_menu.visible_menu):
			if _is_action_pressed(event, "cs_use", KEY_E):
				if bomb_controller != null and bomb_controller.try_interact():
					return
				if weapon_controller.try_pickup_nearby():
					return
				_try_pickup_world_items()
				return
			if _is_action_pressed(event, "cs_drop", KEY_G):
				weapon_controller.drop_current_weapon()
				return
			if _is_action_pressed(event, "cs_cycle_grenade", KEY_V) and grenade_controller != null:
				if bomb_controller != null:
					bomb_controller.clear_selection()
				if grenade_controller.cycle_grenade():
					var viewmodel := _get_viewmodel()
					if viewmodel != null:
						viewmodel.set_equipment(grenade_controller.selected_grenade)
				else:
					print("No grenades in inventory.")
				return
			if _is_action_pressed(event, "cs_reload", KEY_R):
				weapon_controller.try_reload()
				return

	if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and not debug_camera_active and _is_player_alive() and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and weapon_controller != null:
		var wheel_direction := 1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1
		if main_menu != null and main_menu.weapon_switch_mode == 1:
			_cycle_inventory_selection(wheel_direction)
		else:
			_cycle_weapon_selection(wheel_direction)
		return

	if event is InputEventMouseButton and not event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if weapon_controller != null:
			weapon_controller.set_primary_attack_held(false)
		if bomb_controller != null:
			bomb_controller.release_plant_input()

	if event is InputEventMouseButton and event.pressed and not debug_camera_active and _is_player_alive() and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and weapon_controller != null and match_state != null and match_state.team in [MATCH_STATE_SCRIPT.Team.TERRORISTS, MATCH_STATE_SCRIPT.Team.COUNTER_TERRORISTS]:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_handle_primary_attack()
			return
		if event.button_index == MOUSE_BUTTON_RIGHT:
			weapon_controller.try_secondary()
			return

	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var mouse_motion := event as InputEventMouseMotion
		_process_mouse_motion(mouse_motion.relative)


func _handle_primary_attack() -> void:
	# GoldSrc confirms the active weapon-bucket selection with IN_ATTACK.
	# Do not fire/throw/plant while the weapon selection HUD is active.
	if not weapon_selection_candidates.is_empty():
		_confirm_weapon_selection()
		return
	if bomb_controller != null and bomb_controller.has_selected_bomb():
		if not bomb_controller.begin_plant():
			print("C4 can only be planted at bombsite A or B.")
		else:
			var viewmodel := _get_viewmodel()
			if viewmodel != null:
				viewmodel.play_equipment_plant()
	elif grenade_controller != null and grenade_controller.has_selected_grenade():
		var viewmodel := _get_viewmodel()
		if viewmodel == null or not viewmodel.play_equipment_throw():
			grenade_controller.throw_selected()
	elif weapon_controller != null:
		weapon_controller.set_primary_attack_held(true)
		weapon_controller.try_fire()



func _process_mouse_motion(mouse_delta: Vector2) -> void:
	if main_menu != null and main_menu.get_mouse_filter_enabled():
		_filtered_mouse_motion = _filtered_mouse_motion.lerp(mouse_delta, 0.5)
		mouse_delta = _filtered_mouse_motion
	else:
		_filtered_mouse_motion = mouse_delta
	var invert_y := -1.0 if main_menu != null and main_menu.get_invert_mouse() else 1.0
	if debug_camera_active:
		_rotate_debug_camera(mouse_delta, invert_y)
		return
	var mouse_sensitivity := main_menu.get_mouse_sensitivity() if main_menu != null else 0.0025
	if weapon_controller != null and weapon_controller.is_scope_enabled() and main_menu != null:
		mouse_sensitivity *= main_menu.get_zoom_sensitivity_ratio()
	player.rotation.y -= mouse_delta.x * mouse_sensitivity
	player.pitch = clampf(player.pitch - mouse_delta.y * mouse_sensitivity * invert_y,
			deg_to_rad(-89.0), deg_to_rad(89.0))
	player_camera.rotation.x = player.pitch + (weapon_controller.get_recoil_pitch() if weapon_controller != null else 0.0)


func _rotate_debug_camera(mouse_delta: Vector2, invert_y: float = 1.0) -> void:
	if preview_camera == null:
		return
	preview_camera.rotate_y(-mouse_delta.x * 0.0025)
	preview_camera.rotate_object_local(Vector3.RIGHT, -mouse_delta.y * 0.0025 * invert_y)
	var debug_rotation := preview_camera.rotation
	debug_rotation.x = clampf(debug_rotation.x, deg_to_rad(-89.0), deg_to_rad(89.0))
	preview_camera.rotation = debug_rotation


func _toggle_debug_camera() -> void:
	if match_state != null and match_state.team == MATCH_STATE_SCRIPT.Team.SPECTATOR:
		return
	debug_camera_active = not debug_camera_active
	if debug_camera_active:
		preview_camera.global_transform = player_camera.global_transform
		preview_camera.make_current()
		player.set_physics_process(false)
	else:
		player.set_physics_process(true)
		player_camera.make_current()


func _process(delta: float) -> void:
	_update_nightvision_overlay()
	if _weapon_selection_hide_at >= 0.0 and _now_seconds() >= _weapon_selection_hide_at:
		_hide_weapon_selection()
	if debug_camera_active:
		var direction := Vector3.ZERO
		if Input.is_action_pressed("cs_move_forward"):
			direction -= preview_camera.global_basis.z
		if Input.is_action_pressed("cs_move_back"):
			direction += preview_camera.global_basis.z
		if Input.is_action_pressed("cs_move_left"):
			direction -= preview_camera.global_basis.x
		if Input.is_action_pressed("cs_move_right"):
			direction += preview_camera.global_basis.x
		if Input.is_action_pressed("cs_jump"):
			direction += Vector3.UP
		if Input.is_action_pressed("cs_crouch"):
			direction -= Vector3.UP
		if direction.length_squared() > 0.0:
			var speed := 4.0
			if Input.is_action_pressed("cs_walk"):
				speed *= 2.0
			preview_camera.global_position += direction.normalized() * speed * delta


func _now_seconds() -> float:
	return float(Time.get_ticks_msec()) / 1000.0


func _goldsrc_spawn_to_godot_feet(origin: Vector3) -> Vector3:
	return Vector3(-origin.x, origin.z + PLAYER_HULL_MIN_Z_GOLDSRC, origin.y) * CS16_CONFIG.UNIT_SCALE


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
