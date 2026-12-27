extends SceneTree
## Converts the preserved authored text scene into the canonical binary PackedScene.
## The source .tscn remains untouched and is the authoritative editable backup.
const SOURCE_PATH := "res://maps/imported/de_dust_2_roof_sun_work.tscn"
const FALLBACK_SOURCE_PATH := "res://maps/imported/de_dust_2_roof_work.tscn"
const TARGET_PATH := "res://maps/imported/de_dust2.scn"
const EXPECTED_ROOF_NODES := 17
const EXPECTED_COMPLETED_ROOFS := 14
const AUTHORED_ROOF_NAMES: Array[StringName] = [
	&"CSGPolygon3D", &"CSGPolygon3D2", &"CSGPolygon3D3", &"CSGPolygon3D4",
	&"CSGPolygon3D5", &"CSGPolygon3D6", &"CSGPolygon3D7", &"CSGPolygon3D10",
	&"CSGPolygon3D11", &"CSGPolygon3D12", &"CSGPolygon3D13", &"CSGPolygon3D14",
	&"CSGPolygon3D18", &"CSGPolygon3D19"
]
const UNFINISHED_ROOF_NAMES: Array[StringName] = [
	&"CSGPolygon3D15", &"CSGPolygon3D16", &"CSGPolygon3D17"
]
func _initialize() -> void:
	call_deferred("_export_authored_map")
func _export_authored_map() -> void:
	var authored_source_path := SOURCE_PATH if FileAccess.file_exists(SOURCE_PATH) else FALLBACK_SOURCE_PATH
	var source := load(authored_source_path) as PackedScene
	if source == null:
		_fail("Could not load authored working scene: " + authored_source_path)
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
	for child in source_roofs.get_children():
		if child is CSGPolygon3D:
			roof_count += 1
			source_nodes[String(child.name)] = child as CSGPolygon3D
	if roof_count != EXPECTED_ROOF_NODES:
		_fail("Expected %d authored CSG roof nodes, found %d." % [EXPECTED_ROOF_NODES, roof_count])
		return

	var source_file := FileAccess.open(authored_source_path, FileAccess.READ)
	if source_file == null:
		_fail("Could not read the authored text scene for polygon checks: " + authored_source_path)
		return
	var source_text := source_file.get_as_text()
	source_file.close()

	var completed_count := 0
	for roof_name in AUTHORED_ROOF_NAMES:
		if not source_nodes.has(String(roof_name)):
			_fail("A completed user roof is missing: " + String(roof_name))
			return
		var authored_block := _get_node_block(source_text, roof_name)
		if authored_block.is_empty() or not authored_block.contains("polygon = PackedVector2Array("):
			_fail("The authored polygon data is missing for " + String(roof_name))
			return
		completed_count += 1

	for roof_name in UNFINISHED_ROOF_NAMES:
		if not source_nodes.has(String(roof_name)):
			_fail("An unfinished user roof node is missing: " + String(roof_name))
			return
		var unfinished_block := _get_node_block(source_text, roof_name)
		if unfinished_block.is_empty() or unfinished_block.contains("polygon ="):
			_fail("The unfinished roof was modified unexpectedly: " + String(roof_name))
			return

	if completed_count != EXPECTED_COMPLETED_ROOFS:
		_fail("Expected %d explicitly authored roof polygons, found %d." % [EXPECTED_COMPLETED_ROOFS, completed_count])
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

func _get_node_block(scene_text: String, roof_name: StringName) -> String:
	var marker := '[node name="%s" type="CSGPolygon3D" parent="Roofs"' % String(roof_name)
	var start := scene_text.find(marker)
	if start < 0:
		return ""
	var end := scene_text.find("\n[node ", start + 1)
	return scene_text.substr(start) if end < 0 else scene_text.substr(start, end - start)
