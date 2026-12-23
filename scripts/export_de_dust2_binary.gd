extends SceneTree
## Converts the preserved authored text scene into the canonical binary PackedScene.
## The source .tscn remains untouched and is the authoritative editable backup.
const SOURCE_PATH := "res://maps/imported/de_dust_2_roof_work.tscn"
const TARGET_PATH := "res://maps/imported/de_dust2.scn"
const EXPECTED_ROOF_NODES := 17
const EXPECTED_COMPLETED_ROOFS := 14
func _initialize() -> void:
	call_deferred("_export_authored_map")
func _export_authored_map() -> void:
	var source := load(SOURCE_PATH) as PackedScene
	if source == null:
		_fail("Could not load authoritative working scene: " + SOURCE_PATH)
		return
	var source_instance := source.instantiate()
	root.add_child(source_instance)
	await process_frame
	await process_frame
	var source_roofs := source_instance.get_node_or_null("Roofs")
	if source_roofs == null:
		_fail("The authoritative scene has no Roofs node.")
		return
	var source_nodes: Dictionary = {}
	var roof_count := 0
	var completed_count := 0
	for child in source_roofs.get_children():
		if child is CSGPolygon3D:
			var roof := child as CSGPolygon3D
			roof_count += 1
			source_nodes[String(roof.name)] = roof
			if not roof.polygon.is_empty():
				completed_count += 1
	if roof_count != EXPECTED_ROOF_NODES:
		_fail("Expected %d authored CSG roof nodes, found %d." % [EXPECTED_ROOF_NODES, roof_count])
		return
	if completed_count != EXPECTED_COMPLETED_ROOFS:
		_fail("Expected %d completed roof polygons, found %d." % [EXPECTED_COMPLETED_ROOFS, completed_count])
		return
	if source_roofs.get_node_or_null("CSGPolygon3D7") == null:
		_fail("The roof controller node is missing.")
		return
	var save_error := ResourceSaver.save(source, TARGET_PATH)
	if save_error != OK:
		_fail("ResourceSaver could not write the binary map: error %d." % save_error)
		return
	var file := FileAccess.open(TARGET_PATH, FileAccess.READ)
	if file == null:
		_fail("The exported binary scene could not be opened.")
		return
	var magic := file.get_buffer(4)
	file.close()
	if magic != PackedByteArray([82, 83, 82, 67]):
		_fail("The exported .scn does not have the Godot binary RSRC header.")
		return
	var exported := load(TARGET_PATH) as PackedScene
	if exported == null:
		_fail("The exported binary scene cannot be loaded as PackedScene.")
		return
	var exported_instance := exported.instantiate()
	root.add_child(exported_instance)
	await process_frame
	await process_frame
	var exported_roofs := exported_instance.get_node_or_null("Roofs")
	if exported_roofs == null:
		_fail("The exported binary scene lost its Roofs node.")
		return
	var exported_count := 0
	for child in exported_roofs.get_children():
		if child is CSGPolygon3D:
			exported_count += 1
			var original := source_nodes.get(String(child.name)) as CSGPolygon3D
			if original == null:
				_fail("The exported scene contains an unexpected roof node: " + String(child.name))
				return
			var restored := child as CSGPolygon3D
			if restored.transform != original.transform or restored.depth != original.depth or restored.polygon != original.polygon:
				_fail("Roof geometry or transform changed during binary export: " + String(child.name))
				return
	if exported_count != EXPECTED_ROOF_NODES:
		_fail("Binary scene contains %d roof nodes; expected %d." % [exported_count, EXPECTED_ROOF_NODES])
		return
	print("Authored de_dust2 binary export passed: %d roof nodes (%d completed polygons); geometry, transforms and unfinished roofs preserved." % [exported_count, completed_count])
	quit(0)
func _fail(message: String) -> void:
	push_error("de_dust2 binary export failed: " + message)
	quit(1)
