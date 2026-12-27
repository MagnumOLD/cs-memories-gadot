extends Control
class_name CS16Radar
## One-time top-down capture of de_dust2 with live player and C4 state markers.

const MAP_VISUAL_LAYER := 2
const RADAR_PIXELS := 240
const RADAR_CONTENT_PIXELS := RADAR_PIXELS
const RADAR_FILTER_SHADER := preload("res://shaders/cs16_radar_filter.gdshader")

var map_root: Node3D
var player: Node3D
var bomb_controller: CS16BombController
var map_bounds := AABB()
var player_marker: Polygon2D
var bomb_marker: Polygon2D
var ally_markers: Array[Polygon2D] = []
var _radar_content: Control
var _subviewport: SubViewport
var _camera: Camera3D
var _radar_filter_material: ShaderMaterial
var _radar_panel_style: StyleBoxFlat
var _radar_texture: TextureRect
var solid_background := false


func _ready() -> void:
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	offset_left = 14.0
	offset_top = 14.0
	offset_right = 254.0
	offset_bottom = 254.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_layout()


func configure(world_root: Node3D, controlled_player: Node3D, bomb: CS16BombController) -> void:
	map_root = world_root
	player = controlled_player
	bomb_controller = bomb
	map_bounds = _compute_map_bounds(map_root)
	_configure_camera()
	update_marker()
	set_solid_background(solid_background)


func set_solid_background(enabled: bool) -> void:
	solid_background = enabled
	if _radar_panel_style == null:
		return
	_radar_panel_style.bg_color = Color(0.025, 0.035, 0.045, 0.94 if solid_background else 0.36)
	_radar_panel_style.border_color = Color(0.48, 0.52, 0.56, 0.85 if solid_background else 0.45)
	if _radar_texture != null:
		_radar_texture.modulate.a = 1.0 if solid_background else 0.72


func update_marker() -> void:
	if player_marker == null:
		return
	player_marker.visible = player != null and player.visible
	if player_marker.visible:
		player_marker.position = _world_to_radar(player.global_position)
		player_marker.rotation = -player.rotation.y
		player_marker.color = Color(1.0, 0.78, 0.28) if bomb_controller != null and bomb_controller.has_bomb else Color(0.7, 1.0, 0.55)
	_update_ally_markers()
	if bomb_controller == null:
		bomb_marker.visible = false
		return
	var bomb_position := Vector3.ZERO
	var has_bomb_position := false
	match bomb_controller.bomb_state:
		CS16BombController.BombState.CARRIED, CS16BombController.BombState.PLANTING:
			if bomb_controller.has_bomb and is_instance_valid(bomb_controller.player):
				bomb_position = bomb_controller.player.global_position
				has_bomb_position = true
		CS16BombController.BombState.DROPPED:
			for item in get_tree().get_nodes_in_group("cs16_world_items"):
				if item is CS16WorldItem and item.item_type == "c4":
					bomb_position = item.global_position
					has_bomb_position = true
					break
		CS16BombController.BombState.PLANTED, CS16BombController.BombState.DEFUSING:
			bomb_position = bomb_controller.planted_position
			has_bomb_position = true
	bomb_marker.visible = has_bomb_position
	if bomb_marker.visible:
		bomb_marker.position = _world_to_radar(bomb_position)


func _update_ally_markers() -> void:
	var ally_nodes: Array[Node3D] = []
	if player != null and is_instance_valid(player):
		var player_is_t := player.is_in_group("cs16_team_t")
		var player_is_ct := player.is_in_group("cs16_team_ct")
		if player_is_t or player_is_ct:
			for candidate in get_tree().get_nodes_in_group("cs16_players"):
				if not (candidate is Node3D) or candidate == player or not candidate.visible:
					continue
				var is_ally := (player_is_t and candidate.is_in_group("cs16_team_t")) or (player_is_ct and candidate.is_in_group("cs16_team_ct"))
				if is_ally:
					ally_nodes.append(candidate as Node3D)
	while ally_markers.size() < ally_nodes.size():
		var marker := Polygon2D.new()
		marker.name = "RadarAllyMarker"
		var points := PackedVector2Array()
		for point_index in range(8):
			var angle := TAU * float(point_index) / 8.0
			points.append(Vector2(cos(angle), sin(angle)) * 3.5)
		marker.polygon = points
		marker.color = Color(0.72, 0.88, 1.0)
		marker.z_index = 9
		_radar_content.add_child(marker)
		ally_markers.append(marker)
	for marker_index in range(ally_markers.size()):
		var marker := ally_markers[marker_index]
		marker.visible = marker_index < ally_nodes.size()
		if marker.visible:
			marker.position = _world_to_radar(ally_nodes[marker_index].global_position)


func _process(_delta: float) -> void:
	if visible:
		update_marker()


func _build_layout() -> void:
	var panel := PanelContainer.new()
	panel.name = "RadarPanel"
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_radar_panel_style = StyleBoxFlat.new()
	_radar_panel_style.bg_color = Color(0.025, 0.035, 0.045, 0.36)
	_radar_panel_style.border_color = Color(0.48, 0.52, 0.56, 0.45)
	_radar_panel_style.set_border_width_all(1)
	_radar_panel_style.set_content_margin_all(0.0)
	panel.add_theme_stylebox_override("panel", _radar_panel_style)
	add_child(panel)

	var content := Control.new()
	_radar_content = content
	content.custom_minimum_size = Vector2(RADAR_CONTENT_PIXELS, RADAR_CONTENT_PIXELS)
	panel.add_child(content)
	_subviewport = SubViewport.new()
	_subviewport.name = "RadarMapViewport"
	_subviewport.size = Vector2i(RADAR_PIXELS, RADAR_PIXELS)
	# SubViewport inherits the parent Viewport's World3D by default (own_world_3d=false).
	_subviewport.transparent_bg = false
	_subviewport.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	_subviewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	content.add_child(_subviewport)

	var radar_texture := TextureRect.new()
	_radar_texture = radar_texture
	radar_texture.name = "RadarMapTexture"
	radar_texture.set_anchors_preset(Control.PRESET_FULL_RECT)
	radar_texture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	radar_texture.stretch_mode = TextureRect.STRETCH_SCALE
	radar_texture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	radar_texture.texture = _subviewport.get_texture()
	_radar_filter_material = ShaderMaterial.new()
	_radar_filter_material.shader = RADAR_FILTER_SHADER
	# The headless dummy renderer cannot instantiate CanvasItem shader materials.
	# Keep the resource for audits, but apply it in real rendered game sessions.
	if RenderingServer.get_current_rendering_method() != &"dummy":
		radar_texture.material = _radar_filter_material
	content.add_child(radar_texture)

	_camera = Camera3D.new()
	_camera.name = "RadarTopDownCamera"
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.cull_mask = 1 | MAP_VISUAL_LAYER
	_camera.near = 0.1
	var radar_environment := Environment.new()
	radar_environment.background_mode = Environment.BG_COLOR
	radar_environment.background_color = Color(0.07, 0.08, 0.09)
	radar_environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	radar_environment.ambient_light_color = Color(0.72, 0.72, 0.72)
	radar_environment.ambient_light_energy = 1.0
	_camera.environment = radar_environment
	_subviewport.add_child(_camera)
	_camera.current = true

	player_marker = Polygon2D.new()
	player_marker.name = "RadarPlayerMarker"
	player_marker.polygon = PackedVector2Array([Vector2(0.0, -7.0), Vector2(-5.0, 5.0), Vector2(5.0, 5.0)])
	player_marker.color = Color(0.7, 1.0, 0.55)
	player_marker.z_index = 10
	content.add_child(player_marker)

	bomb_marker = Polygon2D.new()
	bomb_marker.name = "RadarBombMarker"
	bomb_marker.polygon = PackedVector2Array([
		Vector2(0.0, -5.0), Vector2(3.5, -3.5), Vector2(5.0, 0.0),
		Vector2(3.5, 3.5), Vector2(0.0, 5.0), Vector2(-3.5, 3.5),
		Vector2(-5.0, 0.0), Vector2(-3.5, -3.5),
	])
	bomb_marker.color = Color(1.0, 0.28, 0.2)
	bomb_marker.z_index = 11
	bomb_marker.visible = false
	content.add_child(bomb_marker)


func _configure_camera() -> void:
	if _camera == null:
		return
	var center := map_bounds.position + map_bounds.size * 0.5
	var map_size := maxf(map_bounds.size.x, map_bounds.size.z)
	if map_size < 1.0:
		map_size = 1800.0
	_camera.size = map_size * 1.08
	_camera.position = Vector3(center.x, map_bounds.position.y + map_bounds.size.y + map_size, center.z)
	_camera.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
	_camera.far = map_size * 5.0
	call_deferred("_freeze_capture")


func _freeze_capture() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if _subviewport != null:
		_subviewport.render_target_update_mode = SubViewport.UPDATE_DISABLED


func _compute_map_bounds(root: Node3D) -> AABB:
	if root == null:
		return AABB(Vector3(-900.0, -100.0, -900.0), Vector3(1800.0, 300.0, 1800.0))
	var bounds := AABB()
	var has_bounds := false
	var pending: Array[Node] = [root]
	while not pending.is_empty():
		var current: Node = pending.pop_back()
		if current is VisualInstance3D:
			var visual := current as VisualInstance3D
			var local_aabb: AABB = visual.get_aabb()
			if local_aabb.size.length_squared() > 0.0001:
				var min_corner := local_aabb.position
				var max_corner := local_aabb.position + local_aabb.size
				for x in [min_corner.x, max_corner.x]:
					for y in [min_corner.y, max_corner.y]:
						for z in [min_corner.z, max_corner.z]:
							var world_point: Vector3 = visual.global_transform * Vector3(x, y, z)
							if not has_bounds:
								bounds = AABB(world_point, Vector3.ZERO)
								has_bounds = true
							else:
								bounds = bounds.expand(world_point)
		for child in current.get_children():
			pending.append(child)
	if not has_bounds or bounds.size.x < 1.0 or bounds.size.z < 1.0:
		return AABB(Vector3(-900.0, -100.0, -900.0), Vector3(1800.0, 300.0, 1800.0))
	return bounds


func _world_to_radar(world_position: Vector3) -> Vector2:
	# Use the same square orthographic projection as the radar camera. Stretching
	# the rectangular map AABB to the full texture makes player markers drift.
	var center := map_bounds.position + map_bounds.size * 0.5
	var projection_size := _camera.size if _camera != null else maxf(maxf(map_bounds.size.x, map_bounds.size.z), 1.0) * 1.08
	var half_size := maxf(projection_size * 0.5, 0.5)
	var x := clampf(0.5 + (world_position.x - center.x) / (half_size * 2.0), 0.0, 1.0)
	# The top of the downward-facing camera looks toward world -Z; +Z moves down.
	var y := clampf(0.5 + (world_position.z - center.z) / (half_size * 2.0), 0.0, 1.0)
	return Vector2(x * RADAR_CONTENT_PIXELS, y * RADAR_CONTENT_PIXELS)
