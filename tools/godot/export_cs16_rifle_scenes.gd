extends SceneTree
## Packs imported GoldSrc rifle MDLs into portable, native Godot PackedScenes.

const WEAPONS := ["ak47", "m4a1", "galil", "famas", "aug", "sg552", "awp", "scout", "g3sg1", "sg550", "glock18", "usp", "p228", "deagle", "fiveseven", "elite", "m3", "xm1014", "mac10", "tmp", "mp5", "ump45", "p90", "m249", "knife"]
const ROLES := {
	"viewmodel": "v",
	"playermodel": "p",
	"worldmodel": "w",
}


func _initialize() -> void:
	call_deferred("_export_scenes")


func _export_scenes() -> void:
	await process_frame
	for weapon in WEAPONS:
		for role in ROLES:
			var model_path := "res://models/weapons/%s/%s_%s.mdl" % [weapon, ROLES[role], weapon]
			var imported := ResourceLoader.load(model_path) as PackedScene
			if imported == null:
				_fail("GoldSrc MDL importer did not produce a PackedScene: " + model_path)
				return
			var instance := imported.instantiate() as Node3D
			if instance == null:
				_fail("Imported rifle model root is not Node3D: " + model_path)
				return
			root.add_child(instance)
			await process_frame
			_strip_importer_embedded_textures(instance)
			_set_owner_recursive(instance, instance)
			var packed := PackedScene.new()
			var pack_error := packed.pack(instance)
			if pack_error != OK:
				_fail("Could not pack imported rifle model: %s (%s)" % [model_path, error_string(pack_error)])
				return
			var output_path := "res://models/weapons/%s/%s.scn" % [weapon, role]
			var save_error := ResourceSaver.save(packed, output_path)
			if save_error != OK:
				_fail("Could not save native rifle scene: %s (%s)" % [output_path, error_string(save_error)])
				return
			instance.free()
			await process_frame
			print("CS16_RIFLE_SCENE_EXPORTED ", output_path)
	print("CS16 weapon model scene export passed: all 24 original firearm sets plus knife, view/play/world scenes; importer texture payloads sanitized for runtime rebinding.")
	quit(0)


func _strip_importer_embedded_textures(node: Node) -> void:
	# Runtime model textures are rebound from the extracted, audited GoldSrc TGA
	# files by CS16ModelTextureBinder. The MDL importer can emit empty embedded
	# PortableCompressedTexture2D resources for malformed/unused source skins;
	# those resources produce "texture is null" errors when a PackedScene is loaded.
	# Keep each imported material's non-texture properties, but remove its embedded
	# albedo texture before the native scene is packed.
	if node is MeshInstance3D:
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh is ArrayMesh:
			var clean_mesh := (mesh_instance.mesh as ArrayMesh).duplicate(true) as ArrayMesh
			for surface_index in range(clean_mesh.get_surface_count()):
				var source_material := clean_mesh.surface_get_material(surface_index)
				var clean_material: StandardMaterial3D
				if source_material is StandardMaterial3D:
					clean_material = (source_material as StandardMaterial3D).duplicate() as StandardMaterial3D
				else:
					clean_material = StandardMaterial3D.new()
				clean_material.albedo_texture = null
				clean_mesh.surface_set_material(surface_index, clean_material)
			mesh_instance.mesh = clean_mesh
	for child in node.get_children():
		_strip_importer_embedded_textures(child)


func _set_owner_recursive(node: Node, scene_root: Node) -> void:
	for child in node.get_children():
		child.owner = scene_root
		_set_owner_recursive(child, scene_root)


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
