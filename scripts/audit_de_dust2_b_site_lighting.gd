extends SceneTree
## Samples the actual lm_sun texture through B-site mesh UV2 coordinates.
## This separates baked sky/sun contribution from dynamic DirectionalLight energy.

const MAP_PATH := "res://maps/imported/de_dust2.scn"
const B_SITE_NAME_TOKENS := [
	"TgtB", "BTb", "BTB", "tgt_b", "bomb_target",
	"worldspawn/spatial_18/", "worldspawn/spatial_21/",
	"worldspawn/spatial_24/", "worldspawn/spatial_28/",
]


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load(MAP_PATH) as PackedScene
	if packed == null:
		_fail("Could not load canonical de_dust2 map.")
		return
	var map_instance := packed.instantiate()
	root.add_child(map_instance)

	var b_site_meshes: Array[MeshInstance3D] = []
	_collect_b_site_meshes(map_instance, map_instance, b_site_meshes)
	if b_site_meshes.is_empty():
		_fail("No B-site mesh surfaces were found for lighting analysis.")
		return

	var all_samples: Array[float] = []
	var analyzed_surfaces := 0
	for mesh_instance in b_site_meshes:
		if mesh_instance.mesh == null:
			continue
		for surface_index in range(mesh_instance.mesh.get_surface_count()):
			var material := mesh_instance.mesh.surface_get_material(surface_index) as ShaderMaterial
			if material == null or material.shader == null:
				continue
			if not material.shader.code.contains("uniform sampler2D lm_sun"):
				continue
			var sun_texture := material.get_shader_parameter("lm_sun") as Texture2D
			if sun_texture == null:
				continue
			var sun_image := sun_texture.get_image()
			if sun_image == null or sun_image.is_empty():
				continue
			var arrays := mesh_instance.mesh.surface_get_arrays(surface_index)
			if arrays.size() <= Mesh.ARRAY_TEX_UV2 or not (arrays[Mesh.ARRAY_TEX_UV2] is PackedVector2Array):
				continue
			var uv2_array: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
			var surface_samples: Array[float] = []
			for uv in uv2_array:
				var x := clampi(int(round(uv.x * float(sun_image.get_width() - 1))), 0, sun_image.get_width() - 1)
				var y := clampi(int(round(uv.y * float(sun_image.get_height() - 1))), 0, sun_image.get_height() - 1)
				surface_samples.append(sun_image.get_pixel(x, y).r)
			if surface_samples.is_empty():
				continue
			surface_samples.sort()
			all_samples.append_array(surface_samples)
			analyzed_surfaces += 1
			var mean := _mean(surface_samples)
			var p90 := surface_samples[int(floor(float(surface_samples.size() - 1) * 0.90))]
			print("B-site sun-share sample: ", mesh_instance.get_path(), " surface=", surface_index,
				" vertices=", surface_samples.size(), " mean=", mean,
				" p90=", p90, " max=", surface_samples[-1])

	if all_samples.is_empty():
		_fail("No B-site UV2 samples could be read from the lm_sun texture.")
		return
	all_samples.sort()
	print("B-site baked-sun analysis: meshes=", b_site_meshes.size(),
		" shader_surfaces=", analyzed_surfaces,
		" samples=", all_samples.size(),
		" mean=", _mean(all_samples),
		" median=", all_samples[int(all_samples.size() / 2)],
		" p90=", all_samples[int(floor(float(all_samples.size() - 1) * 0.90))],
		" max=", all_samples[-1])
	quit(0)


func _collect_b_site_meshes(root_node: Node, node: Node, result: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		var relative_path := String(root_node.get_path_to(node))
		for token in B_SITE_NAME_TOKENS:
			if relative_path.contains(token):
				result.append(node as MeshInstance3D)
				break
	for child in node.get_children():
		_collect_b_site_meshes(root_node, child, result)


func _mean(values: Array[float]) -> float:
	var total := 0.0
	for value in values:
		total += value
	return total / float(values.size())


func _fail(message: String) -> void:
	push_error("B-site baked-sun analysis failed: " + message)
	quit(1)
