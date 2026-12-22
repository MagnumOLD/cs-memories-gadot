extends RefCounted
## Builds the roof surfaces classified from the approved de_dust2_classic_opened reference.
## The source image is used only to identify roof regions; the affine registration maps
## those regions back into GoldSrc world coordinates and preserves the original map scale.

const CONFIG := preload("res://scripts/cs16_movement_config.gd")
const DATA_PATH := "res://data/de_dust2_roof_rectangles.json"
const HEIGHT_EPSILON := 0.002


static func add_to_scene(parent: Node3D, map_instance: Node) -> Dictionary:
	var file := FileAccess.open(DATA_PATH, FileAccess.READ)
	if file == null:
		push_error("de_dust2 roof candidate data is missing: " + DATA_PATH)
		return {"success": false, "reason": "missing_data"}

	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if not parsed is Dictionary:
		push_error("de_dust2 roof candidate data is invalid JSON.")
		return {"success": false, "reason": "invalid_json"}

	var data: Dictionary = parsed
	if str(data.get("status", "")) != "candidate_roof_surface_data_review_required":
		push_error("Unexpected de_dust2 roof candidate data status.")
		return {"success": false, "reason": "unexpected_status"}

	var rectangles: Array = data.get("rectangles", [])
	if rectangles.is_empty():
		push_error("de_dust2 roof candidate data contains no rectangles.")
		return {"success": false, "reason": "empty_geometry"}

	var matrix: Array = data.get("registration_matrix_crop_px", [])
	if matrix.size() != 2 or matrix[0].size() != 3 or matrix[1].size() != 3:
		push_error("de_dust2 roof registration matrix is malformed.")
		return {"success": false, "reason": "invalid_registration"}

	var texture := _find_sandccrete_texture(map_instance)
	if texture == null:
		push_error("Could not locate the original SandCCrete texture in imported de_dust2.")
		return {"success": false, "reason": "missing_original_texture"}

	var texture_data: Dictionary = data.get("texture", {})
	var texture_size: Array = texture_data.get("size_px", [256, 192])
	var mapping: Dictionary = texture_data.get("mapping", {})
	var s_axis: Array = mapping.get("s_axis", [0.25, 0.0, 0.0])
	var t_axis: Array = mapping.get("t_axis", [0.0, -0.25, 0.0])
	var s_offset := float(mapping.get("s_offset", 0.0))
	var t_offset := float(mapping.get("t_offset", 0.0))

	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var inverse := _inverse_registration(matrix)
	if inverse.is_empty():
		push_error("de_dust2 roof registration matrix is singular.")
		return {"success": false, "reason": "singular_registration"}

	var unit_scale: float = CONFIG.UNIT_SCALE
	for rectangle_variant in rectangles:
		if not rectangle_variant is Dictionary:
			continue
		var rectangle: Dictionary = rectangle_variant
		var pixel_rect: Array = rectangle.get("rect_crop_px", [])
		if pixel_rect.size() != 4:
			continue

		var x0 := float(pixel_rect[0])
		var y0 := float(pixel_rect[1])
		var x1 := float(pixel_rect[2])
		var y1 := float(pixel_rect[3])
		if x1 <= x0 or y1 <= y0:
			continue

		var height_units := float(rectangle.get("height_goldsrc_units", 0.0))
		var p00 := _goldsrc_to_godot(_pixel_to_goldsrc(Vector2(x0, y0), inverse), height_units, unit_scale)
		var p10 := _goldsrc_to_godot(_pixel_to_goldsrc(Vector2(x1, y0), inverse), height_units, unit_scale)
		var p11 := _goldsrc_to_godot(_pixel_to_goldsrc(Vector2(x1, y1), inverse), height_units, unit_scale)
		var p01 := _goldsrc_to_godot(_pixel_to_goldsrc(Vector2(x0, y1), inverse), height_units, unit_scale)

		# Registration has a negative determinant because image Y points down.
		# Reverse the pixel winding so every roof top has an upward-facing normal.
		var base := vertices.size()
		var points: Array[Vector3] = [p00, p01, p11, p00, p11, p10]
		for point in points:
			vertices.append(point + Vector3.UP * HEIGHT_EPSILON)
			normals.append(Vector3.UP)
		for point in [_pixel_to_goldsrc(Vector2(x0, y0), inverse),
				_pixel_to_goldsrc(Vector2(x0, y1), inverse),
				_pixel_to_goldsrc(Vector2(x1, y1), inverse),
				_pixel_to_goldsrc(Vector2(x0, y0), inverse),
				_pixel_to_goldsrc(Vector2(x1, y1), inverse),
				_pixel_to_goldsrc(Vector2(x1, y0), inverse)]:
			var s: float = (float(s_axis[0]) * point.x + float(s_axis[1]) * point.y + s_offset) / float(texture_size[0])
			var t: float = (float(t_axis[0]) * point.x + float(t_axis[1]) * point.y + t_offset) / float(texture_size[1])
			uvs.append(Vector2(s, t))
		for offset in range(6):
			indices.append(base + offset)

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices

	var roof_mesh := ArrayMesh.new()
	roof_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var roof_material := StandardMaterial3D.new()
	roof_material.albedo_texture = texture
	roof_material.roughness = 1.0
	roof_material.metallic = 0.0
	roof_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	roof_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	roof_mesh.surface_set_material(0, roof_material)

	var body := StaticBody3D.new()
	body.name = "DeDust2RoofCaps"
	body.collision_layer = 1
	body.collision_mask = 1
	parent.add_child(body)

	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = "RoofSurfaces"
	mesh_instance.mesh = roof_mesh
	body.add_child(mesh_instance)

	var collision := CollisionShape3D.new()
	collision.name = "RoofCollision"
	collision.shape = roof_mesh.create_trimesh_shape()
	body.add_child(collision)

	var levels: Array = data.get("summary", {}).get("surface_levels_goldsrc_units", [])
	var result := {
		"success": true,
		"rectangle_count": rectangles.size(),
		"triangle_count": indices.size() / 3,
		"vertex_count": vertices.size(),
		"surface_levels_goldsrc_units": levels,
		"collision": collision.shape != null,
		"texture": "SandCCrete",
	}
	print("de_dust2 roof surfaces created: ", JSON.stringify(result))
	return result


static func _find_sandccrete_texture(node: Node) -> Texture2D:
	if node is MeshInstance3D:
		var mesh_node := node as MeshInstance3D
		if mesh_node.name.to_lower().begins_with("sandccrete") and mesh_node.mesh != null:
			for surface_index in range(mesh_node.mesh.get_surface_count()):
				var material := mesh_node.get_active_material(surface_index)
				if material is ShaderMaterial:
					var candidate: Variant = material.get_shader_parameter("albedo_texture")
					if candidate is Texture2D:
						return candidate
	for child in node.get_children():
		var found := _find_sandccrete_texture(child)
		if found != null:
			return found
	return null


static func _inverse_registration(matrix: Array) -> Dictionary:
	var a := float(matrix[0][0])
	var b := float(matrix[0][1])
	var c := float(matrix[1][0])
	var d := float(matrix[1][1])
	var determinant := a * d - b * c
	if absf(determinant) < 0.000000001:
		return {}
	return {
		"a": d / determinant,
		"b": -b / determinant,
		"c": -c / determinant,
		"d": a / determinant,
		"tx": float(matrix[0][2]),
		"ty": float(matrix[1][2]),
	}


static func _pixel_to_goldsrc(pixel: Vector2, inverse: Dictionary) -> Vector2:
	var dx := pixel.x - float(inverse["tx"])
	var dy := pixel.y - float(inverse["ty"])
	return Vector2(
		float(inverse["a"]) * dx + float(inverse["b"]) * dy,
		float(inverse["c"]) * dx + float(inverse["d"]) * dy
	)


static func _goldsrc_to_godot(point: Vector2, height_units: float, unit_scale: float) -> Vector3:
	return Vector3(-point.x, height_units, point.y) * unit_scale
