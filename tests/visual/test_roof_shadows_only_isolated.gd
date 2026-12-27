extends SceneTree
## Isolated copy test for Godot's shadows-only casting mode.
## The source scene and production roof controller are not modified.

const SOURCE_PATH := "res://maps/imported/de_dust_2_roof_work.tscn"
const AUTHORED_ROOF_NAMES: Array[StringName] = [
	&"CSGPolygon3D", &"CSGPolygon3D2", &"CSGPolygon3D3", &"CSGPolygon3D4",
	&"CSGPolygon3D5", &"CSGPolygon3D6", &"CSGPolygon3D7", &"CSGPolygon3D10",
	&"CSGPolygon3D11", &"CSGPolygon3D12", &"CSGPolygon3D13", &"CSGPolygon3D14",
	&"CSGPolygon3D18", &"CSGPolygon3D19"
]

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var packed := load(SOURCE_PATH) as PackedScene
	if packed == null:
		_fail("Could not load the authoritative working scene.")
		return
	var copy := packed.instantiate()
	var roofs := copy.get_node_or_null("Roofs")
	if roofs == null:
		_fail("The isolated scene copy has no Roofs node.")
		return
	var controller := roofs.get_node_or_null("CSGPolygon3D7") as CSGPolygon3D
	if controller != null:
		controller.set_script(null)
	root.add_child(copy)
	await process_frame
	var checked := 0
	for roof_name in AUTHORED_ROOF_NAMES:
		var roof := roofs.get_node_or_null(NodePath(String(roof_name))) as CSGPolygon3D
		if roof == null:
			_fail("Missing authored roof in isolated copy: " + String(roof_name))
			return
		var original_transform := roof.transform
		var original_polygon := roof.polygon
		var original_depth := roof.depth
		roof.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		roof.visible = true
		if roof.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			_fail("Godot did not retain SHADOWS_ONLY for " + String(roof_name))
			return
		if not roof.visible or roof.transform != original_transform or roof.polygon != original_polygon or roof.depth != original_depth:
			_fail("Shadows-only setting changed visibility or authored geometry for " + String(roof_name))
			return
		checked += 1
	if checked != AUTHORED_ROOF_NAMES.size():
		_fail("Only %d of %d authored roofs were tested." % [checked, AUTHORED_ROOF_NAMES.size()])
		return
	print("Isolated shadows-only test passed: %d authored CSG roofs retain their exact geometry and transforms with cast_shadow=SHADOWS_ONLY. Rendered shadow appearance still requires visual confirmation." % checked)
	quit(0)

func _fail(message: String) -> void:
	push_error("Isolated shadows-only test failed: " + message)
	quit(1)
