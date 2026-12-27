extends RefCounted
## Registry of selectable map definitions. Core systems only request a map ID.

const MAP_RESOURCE_PATHS := {
	"de_dust2": "res://data/maps/de_dust2.tres",
	"test_arena": "res://data/maps/test_arena.tres",
}


static func get_available_definitions() -> Array[CS16MapDefinition]:
	var definitions: Array[CS16MapDefinition] = []
	for map_id in MAP_RESOURCE_PATHS:
		var resource_path := str(MAP_RESOURCE_PATHS[map_id])
		if not ResourceLoader.exists(resource_path):
			continue
		var definition := load(resource_path) as CS16MapDefinition
		if definition == null or definition.scene == null or String(definition.map_id) != str(map_id):
			continue
		definitions.append(definition)
	return definitions


static func get_default_map_id() -> String:
	var definitions := get_available_definitions()
	return String(definitions[0].map_id) if not definitions.is_empty() else ""


static func get_map_ids() -> PackedStringArray:
	var ids := PackedStringArray()
	for definition in get_available_definitions():
		ids.append(String(definition.map_id))
	return ids


static func load_definition(map_id: String) -> CS16MapDefinition:
	var resource_path := str(MAP_RESOURCE_PATHS.get(map_id, ""))
	if resource_path.is_empty():
		push_error("Map is not registered: " + map_id)
		return null
	var definition := load(resource_path) as CS16MapDefinition
	if definition == null:
		push_error("Could not load map definition: " + resource_path)
		return null
	if String(definition.map_id) != map_id or definition.scene == null:
		push_error("Map definition is incomplete or its ID does not match: " + resource_path)
		return null
	return definition
