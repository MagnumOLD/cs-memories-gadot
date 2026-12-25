extends SceneTree
## Packs imported GoldSrc rifle MDLs into portable, native Godot PackedScenes.

const WEAPONS := ["ak47", "m4a1", "galil", "famas", "aug", "sg552", "awp", "scout", "g3sg1", "sg550", "knife"]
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
	print("CS16 weapon model scene export passed: 10 original rifle sets plus the original knife, view/play/world scenes.")
	quit(0)


func _set_owner_recursive(node: Node, scene_root: Node) -> void:
	for child in node.get_children():
		child.owner = scene_root
		_set_owner_recursive(child, scene_root)


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
