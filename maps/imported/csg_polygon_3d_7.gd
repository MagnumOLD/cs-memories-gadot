extends CSGPolygon3D

# Use Godot's native shadows-only mode for completed roofs.
# Unfinished CSG nodes have no authored polygon; Godot supplies a default
# polygon, so keep those placeholders hidden until their geometry is authored.

const AUTHORED_ROOF_NAMES: Array[StringName] = [
	&"CSGPolygon3D", &"CSGPolygon3D2", &"CSGPolygon3D3", &"CSGPolygon3D4",
	&"CSGPolygon3D5", &"CSGPolygon3D6", &"CSGPolygon3D7", &"CSGPolygon3D10",
	&"CSGPolygon3D11", &"CSGPolygon3D12", &"CSGPolygon3D13", &"CSGPolygon3D14",
	&"CSGPolygon3D18", &"CSGPolygon3D19"
]
const UNFINISHED_ROOF_NAMES: Array[StringName] = [
	&"CSGPolygon3D15", &"CSGPolygon3D16", &"CSGPolygon3D17"
]

func _ready() -> void:
	var roofs_root := get_parent()
	if roofs_root != null:
		# Hide unfinished CSG nodes before the first render frame. Their default
		# polygons are not part of the authored roof geometry.
		for roof_name in UNFINISHED_ROOF_NAMES:
			var placeholder := roofs_root.get_node_or_null(NodePath(String(roof_name))) as CSGPolygon3D
			if placeholder != null:
				placeholder.visible = false
				placeholder.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# The authored scene also contains an empty importer MeshInstance3D
		# placeholder with no mesh or material. Keep the node intact for the
		# source-scene export audit, but disable rendering and shadow submission.
		for child in roofs_root.get_children():
			if child is MeshInstance3D and (child as MeshInstance3D).mesh == null:
				var empty_placeholder := child as MeshInstance3D
				empty_placeholder.visible = false
				empty_placeholder.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				empty_placeholder.material_override = StandardMaterial3D.new()
	await get_tree().process_frame
	_apply_roof_visibility()

func _apply_roof_visibility() -> void:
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

	var hidden_placeholders := 0
	for roof_name in UNFINISHED_ROOF_NAMES:
		var roof := roofs_root.get_node_or_null(NodePath(String(roof_name))) as CSGPolygon3D
		if roof == null:
			push_error("Roof visibility: unfinished placeholder is missing: " + String(roof_name))
			continue
		# Keep the node's authored transform, material and default polygon untouched.
		# Only prevent Godot's default placeholder polygon from rendering or casting shadows.
		roof.visible = false
		roof.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		hidden_placeholders += 1

	if processed == AUTHORED_ROOF_NAMES.size() and hidden_placeholders == UNFINISHED_ROOF_NAMES.size():
		print("Roof visibility: shadows-only enabled for %d authored roofs; %d unfinished default-polygon placeholders hidden without changing their source geometry." % [processed, hidden_placeholders])
	else:
		push_error("Roof visibility: configured %d/%d authored roofs and hid %d/%d unfinished placeholders." % [processed, AUTHORED_ROOF_NAMES.size(), hidden_placeholders, UNFINISHED_ROOF_NAMES.size()])
