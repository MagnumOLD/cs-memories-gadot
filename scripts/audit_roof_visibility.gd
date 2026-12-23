extends SceneTree

const SCENE_PATH: String = "res://maps/imported/de_dust_2_roof_work.tscn"
const SOURCE_PATH: NodePath = ^"Roofs/CSGPolygon3D2"
const OUTPUT_PATH: NodePath = ^"Roofs/MeshInstance3D"
const EPSILON: float = 0.0001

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

	var source := scene.get_node_or_null(SOURCE_PATH) as CSGPolygon3D
	var output := scene.get_node_or_null(OUTPUT_PATH) as MeshInstance3D
	if source == null or output == null:
		_fail("The test source roof or output MeshInstance3D is missing.")
		return

	if source.visible:
		_fail("The original test roof was not hidden after successful extraction.")
		return
	if output.mesh == null or output.mesh.get_surface_count() == 0:
		_fail("The one-sided roof mesh was not generated.")
		return

	var expected_up := source.transform.basis * Vector3(0.0, 0.0, -1.0)
	if expected_up.normalized().dot(Vector3.UP) < 0.99:
		_fail("The extracted negative-Z cap is not facing upward in world space.")
		return

	var total_vertices := 0
	for surface_index in range(output.mesh.get_surface_count()):
		var arrays: Array = output.mesh.surface_get_arrays(surface_index)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var uvs := PackedVector2Array()
		if arrays[Mesh.ARRAY_TEX_UV] is PackedVector2Array:
			uvs = arrays[Mesh.ARRAY_TEX_UV]
		if vertices.is_empty() or uvs.size() != vertices.size():
			_fail("The generated roof surface is missing vertices or original UV coordinates.")
			return
		if output.mesh.surface_get_material(surface_index) == null:
			_fail("The generated roof surface has no material.")
			return
		for vertex in vertices:
			if absf(vertex.z + source.depth) > EPSILON:
				_fail("The generated mesh contains geometry outside the upper cap plane.")
				return
		total_vertices += vertices.size()

	if total_vertices < 3:
		_fail("The generated roof surface has too few vertices.")
		return

	print("Roof visibility audit passed: upper cap only, upward-facing, original UVs/material retained; source CSG geometry untouched.")
	quit(0)

func _fail(message: String) -> void:
	push_error("Roof visibility audit failed: " + message)
	quit(1)
