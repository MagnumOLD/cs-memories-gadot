extends RefCounted
class_name CS16RoofRuntime

static func needs_shadow_material_override(roof: CSGPolygon3D) -> bool:
	return roof != null and roof.material_override == null


static func apply_shadow_material_overrides(map_root: Node) -> int:
	var roofs := map_root.get_node_or_null(^"Roofs")
	if roofs == null:
		return 0
	var shadow_material := StandardMaterial3D.new()
	shadow_material.albedo_color = Color.WHITE
	shadow_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var applied := 0
	for child in roofs.get_children():
		if not (child is CSGPolygon3D):
			continue
		var roof := child as CSGPolygon3D
		if not needs_shadow_material_override(roof):
			continue
		# Keep the authored material property untouched. The runtime override
		# supplies an opaque caster material for SHADOWS_ONLY roofs and hidden
		# unfinished placeholders, without changing their source geometry.
		roof.material_override = shadow_material
		applied += 1
	return applied
