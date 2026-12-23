extends SceneTree

const SCENE_PATH: String = "res://maps/imported/de_dust_2_roof_work.tscn"
const ROOFS_PATH: NodePath = ^"Roofs"
const TEST_SOURCE_NAME: StringName = &"CSGPolygon3D2"
const AUTHORED_ROOF_NAMES: Array[StringName] = [
	&"CSGPolygon3D", &"CSGPolygon3D2", &"CSGPolygon3D3", &"CSGPolygon3D4",
	&"CSGPolygon3D5", &"CSGPolygon3D6", &"CSGPolygon3D7", &"CSGPolygon3D10",
	&"CSGPolygon3D11", &"CSGPolygon3D12", &"CSGPolygon3D13", &"CSGPolygon3D14",
	&"CSGPolygon3D18", &"CSGPolygon3D19"
]
const TEST_OUTPUT_NAME: StringName = &"MeshInstance3D"
const EPSILON: float = 0.0001
const MIN_UP_DOT: float = 0.99
const EXPECTED_ROOF_COUNT: int = 17
const EXPECTED_AUTHORED_POLYGON_COUNT: int = 14

func _initialize() -> void:
	call_deferred("_run_audit")

func _run_audit() -> void:
	var packed_scene := load(SCENE_PATH) as PackedScene
	if packed_scene == null:
		_fail("Could not load the roof work scene.")
		return

	var scene := packed_scene.instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame

	var roofs := scene.get_node_or_null(ROOFS_PATH)
	if roofs == null:
		_fail("The Roofs parent node is missing.")
		return

	var roof_nodes: Array[CSGPolygon3D] = []
	var expected_roofs: Array[CSGPolygon3D] = []
	for child in roofs.get_children():
		if child is CSGPolygon3D:
			roof_nodes.append(child)
			if AUTHORED_ROOF_NAMES.has(child.name):
				expected_roofs.append(child)

	if roof_nodes.size() != EXPECTED_ROOF_COUNT:
		_fail("Expected %d original CSGPolygon3D nodes, found %d." % [EXPECTED_ROOF_COUNT, roof_nodes.size()])
		return
	if expected_roofs.size() != EXPECTED_AUTHORED_POLYGON_COUNT:
		_fail("Expected %d authored roof polygons, found %d." % [EXPECTED_AUTHORED_POLYGON_COUNT, expected_roofs.size()])
		return

	for unfinished_name in [&"CSGPolygon3D15", &"CSGPolygon3D16", &"CSGPolygon3D17"]:
		var unfinished := roofs.get_node_or_null(NodePath(String(unfinished_name))) as CSGPolygon3D
		if unfinished == null or not unfinished.visible:
			_fail("%s should remain untouched and visible." % unfinished_name)
			return
		if roofs.has_node(NodePath("OneSided_" + String(unfinished_name))):
			_fail("%s was incorrectly given a generated roof surface." % unfinished_name)
			return

	var processed := 0
	for source in expected_roofs:
		var output_name := StringName("OneSided_" + String(source.name))
		var output: MeshInstance3D
		if source.name == TEST_SOURCE_NAME:
			output = roofs.get_node_or_null(NodePath(String(TEST_OUTPUT_NAME))) as MeshInstance3D
		else:
			output = roofs.get_node_or_null(NodePath(String(output_name))) as MeshInstance3D

		if output == null:
			_fail("The one-sided output for %s is missing." % source.name)
			return
		if source.visible:
			_fail("The original CSG roof %s was not hidden after extraction." % source.name)
			return
		if output.mesh == null or output.mesh.get_surface_count() == 0:
			_fail("The one-sided mesh for %s was not generated." % source.name)
			return
		if not output.transform.is_equal_approx(source.transform):
			_fail("The output transform does not match the untouched source roof %s." % source.name)
			return

		var expected_up := (source.global_transform.basis.inverse().transposed() * Vector3(0.0, 0.0, -1.0)).normalized()
		if expected_up.dot(Vector3.UP) < MIN_UP_DOT:
			_fail("The extracted negative-Z cap of %s does not face upward in world space." % source.name)
			return

		var roof_vertices := 0
		for surface_index in range(output.mesh.get_surface_count()):
			if output.mesh.surface_get_primitive_type(surface_index) != Mesh.PRIMITIVE_TRIANGLES:
				_fail("%s contains a non-triangle output surface." % source.name)
				return

			var arrays: Array = output.mesh.surface_get_arrays(surface_index)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var uvs := PackedVector2Array()
			var normals := PackedVector3Array()
			if arrays[Mesh.ARRAY_TEX_UV] is PackedVector2Array:
				uvs = arrays[Mesh.ARRAY_TEX_UV]
			if arrays[Mesh.ARRAY_NORMAL] is PackedVector3Array:
				normals = arrays[Mesh.ARRAY_NORMAL]
			if vertices.is_empty() or uvs.size() != vertices.size():
				_fail("%s is missing vertices or original UV coordinates." % source.name)
				return
			if normals.size() != vertices.size() or vertices.size() % 3 != 0:
				_fail("%s is missing normals or has incomplete triangles." % source.name)
				return

			var material := output.mesh.surface_get_material(surface_index)
			if material == null:
				_fail("%s has no output material." % source.name)
				return
			if material is BaseMaterial3D and material.cull_mode != BaseMaterial3D.CULL_BACK:
				_fail("%s does not use back-face culling." % source.name)
				return

			for vertex_index in range(vertices.size()):
				var vertex: Vector3 = vertices[vertex_index]
				if absf(vertex.z + source.depth) > EPSILON:
					_fail("%s output contains geometry outside its upper cap plane." % source.name)
					return
				var world_normal := (source.global_transform.basis.inverse().transposed() * normals[vertex_index]).normalized()
				if world_normal.dot(Vector3.UP) < MIN_UP_DOT:
					_fail("%s contains a normal that does not face upward." % source.name)
					return

			for triangle_start in range(0, vertices.size(), 3):
				var edge_a: Vector3 = vertices[triangle_start + 1] - vertices[triangle_start]
				var edge_b: Vector3 = vertices[triangle_start + 2] - vertices[triangle_start]
				var local_face_normal := edge_a.cross(edge_b).normalized()
				var world_face_normal := (source.global_transform.basis.inverse().transposed() * local_face_normal).normalized()
				if world_face_normal.dot(Vector3.UP) < MIN_UP_DOT:
					_fail("%s contains a triangle with reversed or downward-facing winding." % source.name)
					return
			roof_vertices += vertices.size()

		if roof_vertices < 3:
			_fail("%s has too few output vertices." % source.name)
			return
		processed += 1

	if processed != EXPECTED_AUTHORED_POLYGON_COUNT:
		_fail("Only %d of %d authored roofs were processed." % [processed, EXPECTED_AUTHORED_POLYGON_COUNT])
		return

	print("Roof visibility audit passed: %d authored roofs rendered one-sided; 3 unfinished roofs untouched; source transforms, polygons, depth, UVs and textures preserved." % processed)
	quit(0)

func _fail(message: String) -> void:
	push_error("Roof visibility audit failed: " + message)
	quit(1)
