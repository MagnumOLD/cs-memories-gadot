extends CSGPolygon3D

# Keep the original CSG roof geometry visible to the shadow renderer, but not
# directly visible to the camera. This uses Godot's native shadows-only mode.
# No runtime replacement meshes are generated and no source geometry is changed.

const AUTHORED_ROOF_NAMES: Array[StringName] = [
	&"CSGPolygon3D", &"CSGPolygon3D2", &"CSGPolygon3D3", &"CSGPolygon3D4",
	&"CSGPolygon3D5", &"CSGPolygon3D6", &"CSGPolygon3D7", &"CSGPolygon3D10",
	&"CSGPolygon3D11", &"CSGPolygon3D12", &"CSGPolygon3D13", &"CSGPolygon3D14",
	&"CSGPolygon3D18", &"CSGPolygon3D19"
]

func _ready() -> void:
	await get_tree().process_frame
	_apply_shadows_only_to_authored_roofs()

func _apply_shadows_only_to_authored_roofs() -> void:
	var roofs_root := get_parent()
	if roofs_root == null:
		push_error("Roof visibility: roofs parent was not found.")
		return

	var processed := 0
	for roof_name in AUTHORED_ROOF_NAMES:
		var roof := roofs_root.get_node_or_null(NodePath(String(roof_name))) as CSGPolygon3D
		if roof == null:
			push_error("Roof visibility: authored roof is missing: " + String(roof_name))
			continue
		if not roof.is_root_shape():
			push_error("Roof visibility: %s is not a root CSG shape." % roof.name)
			continue

		roof.visible = true
		roof.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		if roof.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			push_error("Roof visibility: shadows-only mode was not applied to %s." % roof.name)
			continue
		processed += 1

	if processed == AUTHORED_ROOF_NAMES.size():
		print("Roof visibility: Godot shadows-only mode enabled for %d authored CSG roofs; source geometry and transforms remain unchanged." % processed)
	else:
		push_error("Roof visibility: configured %d of %d authored roofs." % [processed, AUTHORED_ROOF_NAMES.size()])
