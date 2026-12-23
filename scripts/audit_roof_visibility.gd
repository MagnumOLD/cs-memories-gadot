extends SceneTree

const SCENE_PATH: String = "res://maps/imported/de_dust2.scn"
const ROOFS_PATH: NodePath = ^"Roofs"
const AUTHORED_ROOF_NAMES: Array[StringName] = [
	&"CSGPolygon3D", &"CSGPolygon3D2", &"CSGPolygon3D3", &"CSGPolygon3D4",
	&"CSGPolygon3D5", &"CSGPolygon3D6", &"CSGPolygon3D7", &"CSGPolygon3D10",
	&"CSGPolygon3D11", &"CSGPolygon3D12", &"CSGPolygon3D13", &"CSGPolygon3D14",
	&"CSGPolygon3D18", &"CSGPolygon3D19"
]
const UNFINISHED_ROOF_NAMES: Array[StringName] = [
	&"CSGPolygon3D15", &"CSGPolygon3D16", &"CSGPolygon3D17"
]
const EXPECTED_ROOF_COUNT: int = 17

func _initialize() -> void:
	call_deferred("_run_audit")

func _run_audit() -> void:
	var packed_scene := load(SCENE_PATH) as PackedScene
	if packed_scene == null:
		_fail("Could not load the canonical map scene.")
		return

	var scene := packed_scene.instantiate()
	var roofs := scene.get_node_or_null(ROOFS_PATH)
	if roofs == null:
		_fail("The Roofs parent node is missing.")
		return

	var original_state: Dictionary = {}
	for roof_name in AUTHORED_ROOF_NAMES:
		var roof := roofs.get_node_or_null(NodePath(String(roof_name))) as CSGPolygon3D
		if roof == null:
			_fail("Missing authored roof before runtime: " + String(roof_name))
			return
		original_state[String(roof_name)] = {
			"transform": roof.transform,
			"polygon": roof.polygon,
			"depth": roof.depth
		}

	root.add_child(scene)
	await process_frame
	await process_frame

	var roof_nodes: Array[CSGPolygon3D] = []
	for child in roofs.get_children():
		if child is CSGPolygon3D:
			roof_nodes.append(child as CSGPolygon3D)
	if roof_nodes.size() != EXPECTED_ROOF_COUNT:
		_fail("Expected %d original CSGPolygon3D nodes, found %d." % [EXPECTED_ROOF_COUNT, roof_nodes.size()])
		return

	for unfinished_name in UNFINISHED_ROOF_NAMES:
		var unfinished := roofs.get_node_or_null(NodePath(String(unfinished_name))) as CSGPolygon3D
		if unfinished == null or not unfinished.visible or not unfinished.polygon.is_empty():
			_fail("%s must remain untouched and unfinished." % unfinished_name)
			return

	var processed := 0
	for roof_name in AUTHORED_ROOF_NAMES:
		var source := roofs.get_node_or_null(NodePath(String(roof_name))) as CSGPolygon3D
		if source == null:
			_fail("The authored CSG roof is missing: " + String(roof_name))
			return
		if not source.visible:
			_fail("The authored CSG roof is hidden: " + String(roof_name))
			return
		if source.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			_fail("%s is not using SHADOWS_ONLY." % roof_name)
			return
		var expected: Dictionary = original_state[String(roof_name)]
		if source.transform != expected["transform"] or source.polygon != expected["polygon"] or source.depth != expected["depth"]:
			_fail("The authored geometry or transform changed for " + String(roof_name))
			return
		var mesh_data: Array = source.get_meshes()
		if mesh_data.size() != 2 or not (mesh_data[1] is Mesh) or (mesh_data[1] as Mesh).get_surface_count() == 0:
			_fail("The original CSG mesh is unavailable for shadow casting: " + String(roof_name))
			return
		if roofs.has_node(NodePath("OneSided_" + String(roof_name))):
			_fail("A replacement roof mesh was unexpectedly generated for " + String(roof_name))
			return
		processed += 1

	if processed != AUTHORED_ROOF_NAMES.size():
		_fail("Only %d of %d authored roofs use shadows-only mode." % [processed, AUTHORED_ROOF_NAMES.size()])
		return

	print("Roof visibility audit passed: %d authored CSG roofs use native SHADOWS_ONLY; source geometry, transforms and 3 unfinished roofs are preserved." % processed)
	quit(0)

func _fail(message: String) -> void:
	push_error("Roof visibility audit failed: " + message)
	quit(1)
