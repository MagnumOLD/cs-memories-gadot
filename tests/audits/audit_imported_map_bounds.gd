extends SceneTree
## Measures the imported de_dust2 mesh bounds without assuming a GoldSrc scale.
## This is a diagnostic only: BSP bounds may include invisible or removed sky geometry.

const MAP_SCENE_PATH := "res://maps/imported/de_dust2_original_import.scn"
const BSP_AUDIT_PATH := "res://de-dust2-geometry-audit.json"
const REPORT_PATH := "res://imported-map-bounds-audit.json"
const EXPECTED_MAP_SCALE := 0.025
const SCALE_TOLERANCE := 0.000001

var has_bounds := false
var bounds_min := Vector3(INF, INF, INF)
var bounds_max := Vector3(-INF, -INF, -INF)
var mesh_count := 0
var surface_count := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var bsp_file := FileAccess.open(BSP_AUDIT_PATH, FileAccess.READ)
	if bsp_file == null:
		push_error("Missing BSP geometry audit: " + BSP_AUDIT_PATH)
		quit(1)
		return
	var bsp_data = JSON.parse_string(bsp_file.get_as_text())
	if not (bsp_data is Dictionary) or not bsp_data.has("world_non_sky_geometry_bounds_goldsrc_units"):
		push_error("BSP geometry audit has no non-sky world geometry bounds.")
		quit(1)
		return

	var packed := load(MAP_SCENE_PATH) as PackedScene
	if packed == null:
		push_error("Could not load imported de_dust2 scene: " + MAP_SCENE_PATH)
		quit(1)
		return
	var map_instance := packed.instantiate()
	root.add_child(map_instance)
	await process_frame
	_collect_mesh_bounds(map_instance)
	map_instance.queue_free()
	await process_frame

	if not has_bounds or mesh_count == 0:
		push_error("No imported map mesh bounds were measured.")
		quit(1)
		return

	var godot_size := bounds_max - bounds_min
	# GoldSrc (X, Y, Z) maps to Godot (-X, Z, Y); signs do not affect extents.
	var godot_size_in_goldsrc_axis_order := [godot_size.x, godot_size.z, godot_size.y]
	var bsp_size: Array = bsp_data["world_non_sky_geometry_bounds_goldsrc_units"]["size"]
	var implied_scale: Array[float] = []
	var scale_matches := true
	for axis in range(3):
		var axis_scale: float = float(godot_size_in_goldsrc_axis_order[axis]) / float(bsp_size[axis])
		implied_scale.append(axis_scale)
		if absf(axis_scale - EXPECTED_MAP_SCALE) > SCALE_TOLERANCE:
			scale_matches = false

	var report := {
		"map_scene": MAP_SCENE_PATH,
		"mesh_instance_count": mesh_count,
		"surface_count": surface_count,
		"godot_bounds_min": _vector_to_array(bounds_min),
		"godot_bounds_max": _vector_to_array(bounds_max),
		"godot_size": _vector_to_array(godot_size),
		"godot_size_reordered_to_goldsrc_xyz": godot_size_in_goldsrc_axis_order,
		"source_bsp_non_sky_geometry_size_goldsrc_units": bsp_size,
		"source_bsp_non_sky_face_count": bsp_data["world_non_sky_geometry_bounds_goldsrc_units"]["face_count"],
		"source_bsp_excluded_sky_face_count": bsp_data["world_non_sky_geometry_bounds_goldsrc_units"]["excluded_sky_face_count"],
		"implied_axis_scale_godot_units_per_goldsrc_unit": implied_scale,
		"expected_map_scale_godot_units_per_goldsrc_unit": EXPECTED_MAP_SCALE,
		"scale_check_passed": scale_matches,
		"method": "Aggregate transformed MeshInstance3D AABBs from the imported portable PackedScene. The source reference is calculated from raw non-sky world-face vertices in the original BSP.",
		"limitations": [
			"The source reference uses world BSP face vertices after excluding faces whose miptex name starts with sky.",
			"Non-sky BSP faces and imported mesh AABBs may still differ at invisible, clipped, or importer-filtered surfaces.",
			"Mesh AABBs do not prove collision bounds, route dimensions, or visual alignment.",
			"This check validates the map BSP-to-importer scale only; player model, hitbox, weapon, and visual alignment audits remain separate.",
		],
	}
	var output := FileAccess.open(REPORT_PATH, FileAccess.WRITE)
	if output == null:
		push_error("Could not write imported map bounds report.")
		quit(1)
		return
	output.store_string(JSON.stringify(report, "\t") + "\n")
	output.close()

	print("Imported map bounds audit:")
	print(JSON.stringify(report, "\t"))
	print("Imported map bounds audit saved.")
	if not scale_matches:
		push_error("Imported de_dust2 geometry does not match the measured 0.025 map scale on all axes.")
		quit(1)
		return
	print("de_dust2 BSP-to-Godot map scale verified: 0.025 on all three axes.")
	quit(0)


func _collect_mesh_bounds(node: Node) -> void:
	if node is MeshInstance3D:
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh != null:
			var aabb := mesh_instance.get_aabb()
			var transform := mesh_instance.global_transform
			for x in [aabb.position.x, aabb.end.x]:
				for y in [aabb.position.y, aabb.end.y]:
					for z in [aabb.position.z, aabb.end.z]:
						var point := transform * Vector3(x, y, z)
						bounds_min = bounds_min.min(point)
						bounds_max = bounds_max.max(point)
			mesh_count += 1
			surface_count += mesh_instance.mesh.get_surface_count()
			has_bounds = true
	for child in node.get_children():
		_collect_mesh_bounds(child)


func _vector_to_array(value: Vector3) -> Array[float]:
	return [
		snappedf(value.x, 0.001),
		snappedf(value.y, 0.001),
		snappedf(value.z, 0.001),
	]
