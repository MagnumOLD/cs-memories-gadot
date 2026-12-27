extends Node
class_name CS16MapRuntimeSetup
## Applies map-specific runtime lighting and collision adjustments after map loading.

var map_definition: CS16MapDefinition


func configure_map(map_root: Node, session_root: Node, definition: CS16MapDefinition) -> Dictionary:
	if map_root == null or session_root == null or definition == null:
		push_error("Map runtime setup requires a map, session root and map definition.")
		return {}
	map_definition = definition
	var configured_surfaces := _configure_sun_light(map_root, session_root)
	var disabled_buyzones := _disable_buyzone_collision(map_root)
	var two_sided_collision_shapes := _enable_concave_backface_collision(map_root)
	return {
		"configured_sun_surfaces": configured_surfaces,
		"disabled_buyzones": disabled_buyzones,
		"two_sided_collision_shapes": two_sided_collision_shapes,
	}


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


func _configure_sun_light(map_root: Node, session_root: Node) -> int:
	var directional_lights: Array[DirectionalLight3D] = []
	_collect_directional_lights(session_root, directional_lights)

	var sun: DirectionalLight3D
	if directional_lights.is_empty():
		sun = DirectionalLight3D.new()
		sun.name = "SunLight"
		session_root.add_child(sun)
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
	sun.light_color = map_definition.sun_color
	sun.light_energy = map_definition.dynamic_sun_energy
	sun.shadow_enabled = true
	# Keep the directional light on the map but let the native procedural sky stay clear and evenly blue.
	sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	var sun_ray_direction := goldsrc_sun_ray_direction(map_definition.sun_yaw_degrees, map_definition.sun_pitch_degrees)
	sun.global_basis = Basis.looking_at(sun_ray_direction, Vector3.UP)
	var configured_surfaces := _configure_goldsrc_sun_materials(map_root)
	print("CS16 dynamic sun separation: ", configured_surfaces, " world surfaces retain the retained ambient-sky share (15%); fitted direct sun energy 0.2692 is supplied dynamically with shadows; renderer=", RenderingServer.get_current_rendering_method())
	if configured_surfaces == 0 and map_definition.requires_sun_material_hook:
		push_error("Map %s requires a baked-sky material hook but none was found." % String(map_definition.map_id))
	return configured_surfaces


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
			material.set_shader_parameter("cs16_baked_sky_light", map_definition.baked_sky_light)
			material.set_shader_parameter("linear_output", linear_output)
			configured_surfaces += 1
	return configured_surfaces


func _collect_directional_lights(node: Node, lights: Array[DirectionalLight3D]) -> void:
	if node is DirectionalLight3D:
		lights.append(node as DirectionalLight3D)
	for child in node.get_children():
		_collect_directional_lights(child, lights)


func _disable_buyzone_collision(node: Node) -> int:
	var disabled := 0
	if node is CollisionObject3D and node.name.begins_with(map_definition.buy_zone_node_prefix):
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
