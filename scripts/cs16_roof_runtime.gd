extends RefCounted
class_name CS16RoofRuntime

const AUTHORED_ROOF_NAMES: Array[StringName] = [
	&"CSGPolygon3D", &"CSGPolygon3D2", &"CSGPolygon3D3", &"CSGPolygon3D4",
	&"CSGPolygon3D5", &"CSGPolygon3D6", &"CSGPolygon3D7", &"CSGPolygon3D10",
	&"CSGPolygon3D11", &"CSGPolygon3D12", &"CSGPolygon3D13", &"CSGPolygon3D14",
	&"CSGPolygon3D18", &"CSGPolygon3D19"
]


static func apply_shadow_material_overrides(map_root: Node) -> int:
	var roofs := map_root.get_node_or_null(^"Roofs")
	if roofs == null:
		return 0
	var shadow_material := StandardMaterial3D.new()
	shadow_material.albedo_color = Color.WHITE
	shadow_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var applied := 0
	for roof_name in AUTHORED_ROOF_NAMES:
		var roof := roofs.get_node_or_null(NodePath(String(roof_name))) as CSGPolygon3D
		if roof == null or roof.material != null or roof.material_override != null:
			continue
		# Preserve the authored CSGPolygon3D.material (including null); this
		# runtime-only override gives SHADOWS_ONLY geometry a valid caster material.
		roof.material_override = shadow_material
		applied += 1
	return applied
