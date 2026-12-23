extends SceneTree

const MAP_PATH := "res://maps/imported/de_dust2_original_import.scn"
const REPORT_PATH := "res://de-dust2-imported-material-audit.json"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed_map := load(MAP_PATH) as PackedScene
	if packed_map == null:
		push_error("Could not load imported de_dust2 scene for material audit.")
		quit(1)
		return

	var map_instance := packed_map.instantiate()
	map_instance.name = "de_dust2_material_audit"
	root.add_child(map_instance)
	await process_frame

	var report: Dictionary = {
		"mesh_instance_count": 0,
		"surface_count": 0,
		"sandccrete_candidates": [],
		"materials": {},
	}
	_collect_materials(map_instance, report)

	var output := FileAccess.open(REPORT_PATH, FileAccess.WRITE)
	if output == null:
		push_error("Could not write imported material audit report.")
		quit(1)
		return
	output.store_string(JSON.stringify(report, "\t") + "\n")
	output.close()

	print("de_dust2 imported material audit: ", JSON.stringify({
		"mesh_instance_count": report["mesh_instance_count"],
		"surface_count": report["surface_count"],
		"sandccrete_candidates": report["sandccrete_candidates"],
	}))
	quit(0)


func _collect_materials(node: Node, report: Dictionary) -> void:
	var mesh_node := node as MeshInstance3D
	if mesh_node != null and mesh_node.mesh != null:
		report["mesh_instance_count"] = int(report["mesh_instance_count"]) + 1
		var mesh: Mesh = mesh_node.mesh
		for surface_index in range(mesh.get_surface_count()):
			report["surface_count"] = int(report["surface_count"]) + 1
			var material: Material = mesh_node.get_active_material(surface_index)
			if material == null:
				continue

			var texture_name := ""
			var texture_path := ""
			var texture_size: Array = []
			var albedo_color := ""
			if material is StandardMaterial3D:
				var standard := material as StandardMaterial3D
				albedo_color = standard.albedo_color.to_html(true)
				if standard.albedo_texture != null:
					var texture: Texture2D = standard.albedo_texture
					texture_name = texture.resource_name
					texture_path = texture.resource_path
					var size: Vector2i = texture.get_size()
					texture_size = [int(size.x), int(size.y)]

			var key: String = material.resource_name
			if key.is_empty():
				key = texture_name
			if key.is_empty():
				key = material.resource_path
			if key.is_empty():
				key = material.get_class()

			var materials: Dictionary = report["materials"]
			var entry: Dictionary = materials.get(key, {})
			if entry.is_empty():
				entry = {
					"resource_name": material.resource_name,
					"resource_path": material.resource_path,
					"material_class": material.get_class(),
					"albedo_texture_name": texture_name,
					"albedo_texture_path": texture_path,
					"albedo_texture_size": texture_size,
					"albedo_color": albedo_color,
					"surface_use_count": 0,
					"sample_nodes": [],
				}
			if material is ShaderMaterial:
				var shader_material: ShaderMaterial = material as ShaderMaterial
				var shader: Shader = shader_material.shader
				if shader != null:
					entry["shader_path"] = shader.resource_path
					var shader_uniforms: Dictionary = {}
					for uniform in shader.get_shader_uniform_list():
						var uniform_name: String = str(uniform.get("name", ""))
						if uniform_name.is_empty():
							continue
						var value: Variant = shader_material.get_shader_parameter(uniform_name)
						if value is Texture2D:
							var uniform_texture: Texture2D = value
							var uniform_size: Vector2i = uniform_texture.get_size()
							shader_uniforms[uniform_name] = {
								"type": "Texture2D",
								"resource_name": uniform_texture.resource_name,
								"resource_path": uniform_texture.resource_path,
								"size": [int(uniform_size.x), int(uniform_size.y)],
							}
						elif value is Color:
							shader_uniforms[uniform_name] = value.to_html(true)
						elif value is Vector2:
							shader_uniforms[uniform_name] = [value.x, value.y]
						elif value is Vector3:
							shader_uniforms[uniform_name] = [value.x, value.y, value.z]
						elif value is Vector4:
							shader_uniforms[uniform_name] = [value.x, value.y, value.z, value.w]
						else:
							shader_uniforms[uniform_name] = str(value)
					entry["shader_uniforms"] = shader_uniforms
					if str(node.name).to_lower().contains("sandccrete"):
						entry["shader_code"] = shader.code
						_save_texture_preview(shader_material, "albedo_texture", "sandccrete_albedo")
						_save_texture_preview(shader_material, "lm_layer0", "sandccrete_lightmap")
			entry["surface_use_count"] = int(entry["surface_use_count"]) + 1
			var samples: Array = entry["sample_nodes"]
			if samples.size() < 3:
				samples.append(str(node.get_path()))
			materials[key] = entry

			if key.to_lower().contains("sandccrete") or texture_name.to_lower().contains("sandccrete") or str(node.name).to_lower().contains("sandccrete"):
				var candidates: Array = report["sandccrete_candidates"]
				if not candidates.has(key):
					candidates.append(key)
				report["sandccrete_candidates"] = candidates

	for child in node.get_children():
		_collect_materials(child, report)


func _save_texture_preview(material: ShaderMaterial, parameter_name: String, file_stem: String) -> void:
	var value: Variant = material.get_shader_parameter(parameter_name)
	if not value is Texture2D:
		return
	var texture: Texture2D = value
	var image: Image = texture.get_image()
	if image == null or image.is_empty():
		return
	var directory := "res://de_dust2_material_previews"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var path := directory.path_join(file_stem + ".png")
	if not FileAccess.file_exists(path):
		var error := image.save_png(path)
		if error != OK:
			push_warning("Could not save material preview: " + path)
