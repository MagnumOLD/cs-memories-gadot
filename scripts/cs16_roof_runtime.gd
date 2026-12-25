extends RefCounted
class_name CS16RoofRuntime

const AUTHORED_ROOF_NAMES: Array[StringName] = [
	&"CSGPolygon3D", &"CSGPolygon3D2", &"CSGPolygon3D3", &"CSGPolygon3D4",
	&"CSGPolygon3D5", &"CSGPolygon3D6", &"CSGPolygon3D7", &"CSGPolygon3D10",
	&"CSGPolygon3D11", &"CSGPolygon3D12", &"CSGPolygon3D13", &"CSGPolygon3D14",
	&"CSGPolygon3D18", &"CSGPolygon3D19"
]


static func needs_shadow_material_override(roof: CSGPolygon3D) -> bool:
	if roof == null or roof.material_override != null:
		return false
	var mesh_data: Array = roof.get_meshes()
	if mesh_data.size() != 2 or not (mesh_data[1] is Mesh):
		return false
	var generated_mesh := mesh_data[1] as Mesh
	for surface_index in range(generated_mesh.get_surface_count()):
		if generated_mesh.surface_get_material(surface_index) == null:
			return true
	return false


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
		if not needs_shadow_material_override(roof):
			continue
		# Preserve the authored CSGPolygon3D.material; this runtime-only override
		# fills only null generated mesh surfaces so SHADOWS_ONLY can cast safely.
		roof.material_override = shadow_material
		applied += 1
	return applied
