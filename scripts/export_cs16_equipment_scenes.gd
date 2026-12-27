extends SceneTree
## Packs imported original GoldSrc grenade/C4 world MDLs into portable Godot scenes.

const ITEMS := {
	"hegrenade": "w_hegrenade",
	"flashbang": "w_flashbang",
	"smokegrenade": "w_smokegrenade",
	"c4_backpack": "w_backpack",
	"c4_planted": "w_c4",
}

const VIEWMODELS := {
	"hegrenade": "v_hegrenade",
	"flashbang": "v_flashbang",
	"smokegrenade": "v_smokegrenade",
	"c4": "v_c4",
}


func _initialize() -> void:
	call_deferred("_export_scenes")


func _export_scenes() -> void:
	await process_frame
	for item_name in ITEMS:
		var model_name: String = ITEMS[item_name]
		var model_path := "res://models/items/%s/%s.mdl" % [item_name, model_name]
		var imported := ResourceLoader.load(model_path) as PackedScene
		if imported == null:
			_fail("GoldSrc MDL importer did not produce a PackedScene: " + model_path)
			return
		var instance := imported.instantiate() as Node3D
		if instance == null:
			_fail("Imported equipment model root is not Node3D: " + model_path)
			return
		root.add_child(instance)
		await process_frame
		_set_owner_recursive(instance, instance)
		var packed := PackedScene.new()
		var pack_error := packed.pack(instance)
		if pack_error != OK:
			_fail("Could not pack imported equipment model: %s (%s)" % [model_path, error_string(pack_error)])
			return
		var output_path := "res://models/items/%s/worldmodel.scn" % item_name
		var save_error := ResourceSaver.save(packed, output_path)
		if save_error != OK:
			_fail("Could not save native equipment scene: %s (%s)" % [output_path, error_string(save_error)])
			return
		instance.free()
		await process_frame
		print("CS16_EQUIPMENT_SCENE_EXPORTED ", output_path)

	for item_name in VIEWMODELS:
		var model_name: String = VIEWMODELS[item_name]
		var model_path := "res://models/items/%s/%s.mdl" % [item_name, model_name]
		var imported := ResourceLoader.load(model_path) as PackedScene
		if imported == null:
			_fail("GoldSrc viewmodel importer did not produce a PackedScene: " + model_path)
			return
		var instance := imported.instantiate() as Node3D
		if instance == null:
			_fail("Imported equipment viewmodel root is not Node3D: " + model_path)
			return
		root.add_child(instance)
		await process_frame
		_set_owner_recursive(instance, instance)
		var packed := PackedScene.new()
		var pack_error := packed.pack(instance)
		if pack_error != OK:
			_fail("Could not pack imported equipment viewmodel: %s (%s)" % [model_path, error_string(pack_error)])
			return
		var output_path := "res://models/items/%s/viewmodel.scn" % item_name
		var save_error := ResourceSaver.save(packed, output_path)
		if save_error != OK:
			_fail("Could not save native equipment viewmodel scene: %s (%s)" % [output_path, error_string(save_error)])
			return
		instance.free()
		await process_frame
		print("CS16_EQUIPMENT_VIEWMODEL_EXPORTED ", output_path)
	print("CS16 equipment scene export passed: original grenade/C4 world and first-person models.")
	quit(0)


func _set_owner_recursive(node: Node, scene_root: Node) -> void:
	for child in node.get_children():
		child.owner = scene_root
		_set_owner_recursive(child, scene_root)


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
