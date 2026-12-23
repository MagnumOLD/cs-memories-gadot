extends CSGPolygon3D

# Temporary one-sided roof test controller.
# The CI headless audit loads this scene and checks the generated upper cap.
# This script is attached to CSGPolygon3D7, but tests CSGPolygon3D2.
# It never changes the source roof's polygon, transform, scale, rotation, or depth.

const SOURCE_ROOF_PATH: NodePath = ^"../CSGPolygon3D2"
const OUTPUT_PATH: NodePath = ^"../MeshInstance3D"
const PLANE_EPSILON: float = 0.0001

func _ready() -> void:
	await get_tree().process_frame
	_build_test_surface()

func _build_test_surface() -> void:
	var source_roof := get_node_or_null(SOURCE_ROOF_PATH) as CSGPolygon3D
	var output := get_node_or_null(OUTPUT_PATH) as MeshInstance3D

	if source_roof == null or output == null:
		push_error("Roof visibility test: source roof or output MeshInstance3D was not found.")
		return

	if not source_roof.is_root_shape():
		push_error("Roof visibility test: source roof must be a root CSG shape.")
		return

	var mesh_data: Array = source_roof.get_meshes()
	if mesh_data.size() != 2:
		push_error("Roof visibility test: CSGPolygon3D did not provide its generated mesh.")
		return

	var source_mesh := mesh_data[1] as Mesh
	if source_mesh == null:
		push_error("Roof visibility test: generated source mesh is empty.")
		return

	var one_sided_mesh := _extract_top_cap(source_mesh, source_roof.depth, source_roof.material)
	if one_sided_mesh == null or one_sided_mesh.get_surface_count() == 0:
		push_error("Roof visibility test: failed to extract the upper roof surface.")
		return

	output.mesh = one_sided_mesh
	output.transform = source_roof.transform
	output.visible = true
	source_roof.visible = false
	print("Roof visibility test: upper surface generated for CSGPolygon3D2; source geometry preserved.")

func _extract_top_cap(source_mesh: Mesh, depth: float, fallback_material: Material) -> ArrayMesh:
	var result := ArrayMesh.new()

	for surface_index in range(source_mesh.get_surface_count()):
		if source_mesh.surface_get_primitive_type(surface_index) != Mesh.PRIMITIVE_TRIANGLES:
			continue

		var source_arrays: Array = source_mesh.surface_get_arrays(surface_index)
		var source_vertices: PackedVector3Array = source_arrays[Mesh.ARRAY_VERTEX]
		if source_vertices.is_empty():
			continue

		var source_uvs := PackedVector2Array()
		var source_normals := PackedVector3Array()
		var source_indices := PackedInt32Array()
		if source_arrays[Mesh.ARRAY_TEX_UV] is PackedVector2Array:
			source_uvs = source_arrays[Mesh.ARRAY_TEX_UV]
		if source_arrays[Mesh.ARRAY_NORMAL] is PackedVector3Array:
			source_normals = source_arrays[Mesh.ARRAY_NORMAL]
		if source_arrays[Mesh.ARRAY_INDEX] is PackedInt32Array:
			source_indices = source_arrays[Mesh.ARRAY_INDEX]

		var output_vertices := PackedVector3Array()
		var output_uvs := PackedVector2Array()
		var output_normals := PackedVector3Array()

		var element_count := source_indices.size() if not source_indices.is_empty() else source_vertices.size()
		for triangle_start in range(0, element_count - 2, 3):
			var ia: int = source_indices[triangle_start] if not source_indices.is_empty() else triangle_start
			var ib: int = source_indices[triangle_start + 1] if not source_indices.is_empty() else triangle_start + 1
			var ic: int = source_indices[triangle_start + 2] if not source_indices.is_empty() else triangle_start + 2

			var a := source_vertices[ia]
			var b := source_vertices[ib]
			var c := source_vertices[ic]
			if absf(a.z + depth) > PLANE_EPSILON or absf(b.z + depth) > PLANE_EPSILON or absf(c.z + depth) > PLANE_EPSILON:
				continue

			# The CSG mesh's upper-cap normals face upward, but its emitted
			# triangle winding is reversed for this extracted surface. Reverse
			# the second and third vertices so back-face culling keeps the top.
			for vertex_index in [ia, ic, ib]:
				output_vertices.append(source_vertices[vertex_index])
				if source_uvs.size() == source_vertices.size():
					output_uvs.append(source_uvs[vertex_index])
				if source_normals.size() == source_vertices.size():
					output_normals.append(source_normals[vertex_index])
				else:
					output_normals.append(Vector3(0.0, 0.0, -1.0))

		if output_vertices.is_empty():
			continue

		var output_arrays: Array = []
		output_arrays.resize(Mesh.ARRAY_MAX)
		output_arrays[Mesh.ARRAY_VERTEX] = output_vertices
		if output_uvs.size() == output_vertices.size():
			output_arrays[Mesh.ARRAY_TEX_UV] = output_uvs
		if output_normals.size() == output_vertices.size():
			output_arrays[Mesh.ARRAY_NORMAL] = output_normals

		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, output_arrays)
		var material := source_mesh.surface_get_material(surface_index)
		result.surface_set_material(result.get_surface_count() - 1, material if material != null else fallback_material)

	return result if result.get_surface_count() > 0 else null
