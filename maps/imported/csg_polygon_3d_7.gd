extends CSGPolygon3D

# Runtime controller for one-sided roof rendering.
# The editor scene and all source CSG geometry remain unchanged.
# At runtime, each roof with an authored polygon gets a top-only mesh.
# Three unfinished CSGPolygon3D nodes without polygons are intentionally skipped.

const TEST_SOURCE_NAME: StringName = &"CSGPolygon3D2"
const AUTHORED_ROOF_NAMES: Array[StringName] = [\
\t&"CSGPolygon3D", &"CSGPolygon3D2", &"CSGPolygon3D3", &"CSGPolygon3D4",\
\t&"CSGPolygon3D5", &"CSGPolygon3D6", &"CSGPolygon3D7", &"CSGPolygon3D10",\
\t&"CSGPolygon3D11", &"CSGPolygon3D12", &"CSGPolygon3D13", &"CSGPolygon3D14",\
\t&"CSGPolygon3D18", &"CSGPolygon3D19"\
]
const TEST_OUTPUT_NAME: StringName = &"MeshInstance3D"
const PLANE_EPSILON: float = 0.0001

func _ready() -> void:
	await get_tree().process_frame
	_build_one_sided_roofs()

func _build_one_sided_roofs() -> void:
	var roofs_root := get_parent()
	if roofs_root == null:
		push_error("Roof visibility: roofs parent was not found.")
		return

	var sources: Array[CSGPolygon3D] = []
	for child in roofs_root.get_children():
		if child is CSGPolygon3D and AUTHORED_ROOF_NAMES.has(child.name):
			sources.append(child)

	var processed := 0
	for source_roof in sources:
		if not source_roof.is_root_shape():
			push_error("Roof visibility: %s is not a root CSG shape." % source_roof.name)
			continue

		var mesh_data: Array = source_roof.get_meshes()
		if mesh_data.size() != 2 or not (mesh_data[1] is Mesh):
			push_error("Roof visibility: generated mesh is missing for %s." % source_roof.name)
			continue

		var source_mesh := mesh_data[1] as Mesh
		var one_sided_mesh := _extract_top_cap(source_mesh, source_roof.depth, source_roof.material)
		if one_sided_mesh == null or one_sided_mesh.get_surface_count() == 0:
			push_error("Roof visibility: upper cap extraction failed for %s." % source_roof.name)
			continue

		var output := _get_output_node(roofs_root, source_roof)
		if output == null:
			push_error("Roof visibility: output node could not be created for %s." % source_roof.name)
			continue

		output.mesh = one_sided_mesh
		output.transform = source_roof.transform
		output.visible = true
		source_roof.visible = false
		processed += 1

	if processed == sources.size():
		print("Roof visibility: generated one-sided upper surfaces for %d roofs; source geometry preserved." % processed)
	else:
		push_error("Roof visibility: processed %d of %d roofs." % [processed, sources.size()])

func _get_output_node(roofs_root: Node, source_roof: CSGPolygon3D) -> MeshInstance3D:
	if source_roof.name == TEST_SOURCE_NAME:
		return roofs_root.get_node_or_null(NodePath(String(TEST_OUTPUT_NAME))) as MeshInstance3D

	var output_name := StringName("OneSided_" + String(source_roof.name))
	var output := roofs_root.get_node_or_null(NodePath(String(output_name))) as MeshInstance3D
	if output == null:
		output = MeshInstance3D.new()
		output.name = output_name
		roofs_root.add_child(output)
	return output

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

			# Reverse the second and third vertices: this makes the extracted
			# top cap's triangle winding agree with its upward-facing normals.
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
		if material == null:
			material = fallback_material
		if material is BaseMaterial3D:
			var one_sided_material := (material as BaseMaterial3D).duplicate() as BaseMaterial3D
			one_sided_material.cull_mode = BaseMaterial3D.CULL_BACK
			material = one_sided_material
		result.surface_set_material(result.get_surface_count() - 1, material)

	return result if result.get_surface_count() > 0 else null
