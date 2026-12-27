extends SceneTree
## Compares authored B-site surface nodes against the preserved original import
## and the canonical binary export. Structural diagnostics only; not a visual test.

const AUTHORED_PATH := "res://maps/imported/de_dust_2_roof_work.tscn"
const ORIGINAL_PATH := "res://maps/imported/de_dust2_original_import.scn"
const EXPORTED_PATH := "res://maps/imported/de_dust2.scn"
const B_SITE_NAME_TOKENS := ["TgtB", "BTb", "BTB", "tgt_b", "bomb_target", "worldspawn/spatial_18/", "worldspawn/spatial_21/", "worldspawn/spatial_24/", "worldspawn/spatial_28/"]

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var authored := _load_scene(AUTHORED_PATH)
	var original := _load_scene(ORIGINAL_PATH)
	var exported := _load_scene(EXPORTED_PATH)
	if authored == null or original == null or exported == null:
		_fail("Could not load all three map scene variants.")
		return

	var authored_b := _collect_b_site_meshes(authored)
	var original_b := _collect_b_site_meshes(original)
	var exported_b := _collect_b_site_meshes(exported)
	_print_inventory("authoritative working scene", authored_b)
	_print_inventory("preserved original import", original_b)
	_print_inventory("canonical binary export", exported_b)

	var failures: Array[String] = []
	if authored_b.is_empty():
		failures.append("No explicitly named B-site surface meshes were found.")
	if authored_b.size() != exported_b.size():
		failures.append("B-site mesh count changed during binary export.")
	if authored_b.size() != original_b.size():
		failures.append("B-site mesh count differs from the preserved original import.")
	for path in authored_b:
		if not original_b.has(path):
			failures.append("B-site mesh missing from preserved original import: " + path)
			continue
		var reference: MeshInstance3D = original_b[path]
		var source_node: MeshInstance3D = authored_b[path]
		if not source_node.global_transform.is_equal_approx(reference.global_transform):
			failures.append("B-site global transform differs from preserved original import: " + path)
		if source_node.mesh == null or reference.mesh == null:
			failures.append("B-site mesh resource is missing in source/reference: " + path)
		elif not _meshes_match(source_node.mesh, reference.mesh):
			failures.append("B-site mesh geometry/bounds differ from preserved original import: " + path)
		if not exported_b.has(path):
			failures.append("B-site mesh missing from binary export: " + path)
			continue
		var a: MeshInstance3D = authored_b[path]
		var e: MeshInstance3D = exported_b[path]
		if not a.global_transform.is_equal_approx(e.global_transform):
			failures.append("B-site global transform changed during export: " + path)
		if a.mesh == null or e.mesh == null:
			failures.append("B-site mesh resource is missing: " + path)
		elif not _meshes_match(a.mesh, e.mesh):
			failures.append("B-site mesh geometry/bounds changed during export: " + path)

	if failures.is_empty():
		print("B-site audit passed: B-site spatial-cluster surfaces match the original import and retain full mesh arrays and global transforms in the canonical export.")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)

func _load_scene(path: String) -> Node:
	var packed := load(path) as PackedScene
	if packed == null:
		push_error("Could not load " + path)
		return null
	var instance := packed.instantiate()
	root.add_child(instance)
	return instance

func _collect_b_site_meshes(node: Node) -> Dictionary:
	var result: Dictionary = {}
	_collect_recursive(node, node, result)
	return result

func _collect_recursive(root_node: Node, node: Node, result: Dictionary) -> void:
	if node is MeshInstance3D:
		var mesh_node := node as MeshInstance3D
		var relative_path := String(root_node.get_path_to(mesh_node))
		for token in B_SITE_NAME_TOKENS:
			if relative_path.contains(token):
				result[relative_path] = mesh_node
				break
	for child in node.get_children():
		_collect_recursive(root_node, child, result)

func _meshes_match(a: Mesh, b: Mesh) -> bool:
	if a.get_surface_count() != b.get_surface_count() or a.get_aabb() != b.get_aabb():
		return false
	for surface_index in range(a.get_surface_count()):
		if a.surface_get_primitive_type(surface_index) != b.surface_get_primitive_type(surface_index):
			return false
		if a.surface_get_arrays(surface_index) != b.surface_get_arrays(surface_index):
			return false
	return true

func _print_inventory(label: String, nodes: Dictionary) -> void:
	print("B-site inventory — ", label, ": ", nodes.size(), " meshes")
	for path in nodes:
		var node: MeshInstance3D = nodes[path]
		var bounds := node.mesh.get_aabb() if node.mesh != null else AABB()
		print("  ", path, " transform=", node.transform, " bounds=", bounds,
			" surfaces=", node.mesh.get_surface_count() if node.mesh != null else 0)

func _fail(message: String) -> void:
	push_error("B-site audit failed: " + message)
	quit(1)
