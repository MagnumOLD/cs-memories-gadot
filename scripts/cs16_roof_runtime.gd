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
		# CSGPolygon3D needs a concrete surface material while generating its
		# runtime mesh. An override alone leaves the generated CSG surface with
		# a null material on the OpenGL compatibility renderer.
		# Both assignments are runtime-only: the authored .tscn stays intact.
		roof.material = shadow_material
		roof.material_override = shadow_material
		applied += 1
	return applied
