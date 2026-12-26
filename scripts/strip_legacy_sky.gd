extends SceneTree
## Removes only the legacy GoldSrc sky render meshes and their dedicated collision body
## from the converted de_dust2 scene. Ordinary map geometry and WorldCollision stay intact.

const MAP_PATH := "res://maps/imported/de_dust2.scn"

var removed_sky_meshes := 0
var removed_sky_collision_bodies := 0


func _initialize() -> void:
	_strip_and_save()


func _strip_and_save() -> void:
	var packed := load(MAP_PATH) as PackedScene
	if packed == null:
		push_error("Could not load imported de_dust2 scene: " + MAP_PATH)
		quit(1)
		return

	var map_root := packed.instantiate()
	if map_root == null:
		push_error("Could not instantiate imported de_dust2 scene.")
		quit(1)
		return

	_strip_legacy_sky(map_root)

	if removed_sky_meshes == 0:
		push_error("No legacy sky meshes were found; refusing to save an unverified scene.")
		map_root.free()
		quit(1)
		return
	if removed_sky_collision_bodies == 0:
		push_error("WorldSkyCollision was not found; refusing to claim sky collision was removed.")
		map_root.free()
		quit(1)
		return

	var world_collision := map_root.find_child("WorldCollision", true, false)
	if not (world_collision is CollisionObject3D):
		push_error("The ordinary WorldCollision body is missing or is not a CollisionObject3D.")
		map_root.free()
		quit(1)
		return

	var remaining_meshes := _count_mesh_instances(map_root)
	var remaining_collision_shapes := _count_collision_shapes(map_root)
	if remaining_meshes == 0 or remaining_collision_shapes == 0:
		push_error("The cleaned map has no ordinary render meshes or collision shapes.")
		map_root.free()
		quit(1)
		return

	var cleaned_scene := PackedScene.new()
	var result := cleaned_scene.pack(map_root)
	if result == OK:
		result = ResourceSaver.save(cleaned_scene, MAP_PATH)
	map_root.free()
	if result != OK:
		push_error("Could not save cleaned de_dust2 scene. Error: " + str(result))
		quit(1)
		return

	print("Legacy sky cleanup: removed ", removed_sky_meshes,
		" sky mesh(es) and ", removed_sky_collision_bodies,
		" WorldSkyCollision node(s). Preserved WorldCollision, ",
		remaining_meshes, " ordinary mesh(es), and ",
		remaining_collision_shapes, " collision shape(s).")
	quit(0)


func _count_mesh_instances(parent: Node) -> int:
	var count := 1 if parent is MeshInstance3D else 0
	for child in parent.get_children():
		count += _count_mesh_instances(child)
	return count


func _count_collision_shapes(parent: Node) -> int:
	var count := 1 if parent is CollisionShape3D else 0
	for child in parent.get_children():
		count += _count_collision_shapes(child)
	return count


func _strip_legacy_sky(parent: Node) -> void:
	for child in parent.get_children():
		if child is MeshInstance3D and child.has_meta("is_sky_surface"):
			parent.remove_child(child)
			child.free()
			removed_sky_meshes += 1
			continue
		if child.name == "WorldSkyCollision":
			parent.remove_child(child)
			child.free()
			removed_sky_collision_bodies += 1
			continue
		_strip_legacy_sky(child)
