extends RefCounted
class_name CS16ItemCatalog
## Static source of truth for weapon behavior and buy-menu item metadata.

const AUTO_ACCURACY_WEAPONS := ["ak47", "m4a1", "galil", "famas", "aug", "sg552", "mac10", "tmp", "mp5", "ump45", "p90", "m249"]
const SCOPED_WEAPONS := ["awp", "scout", "g3sg1", "sg550", "aug", "sg552"]

const WEAPON_RESOURCES := [
	preload("res://data/weapons/usp.tres"),
	preload("res://data/weapons/glock18.tres"),
	preload("res://data/weapons/ak47.tres"),
	preload("res://data/weapons/m4a1.tres"),
	preload("res://data/weapons/galil.tres"),
	preload("res://data/weapons/famas.tres"),
	preload("res://data/weapons/aug.tres"),
	preload("res://data/weapons/sg552.tres"),
	preload("res://data/weapons/awp.tres"),
	preload("res://data/weapons/scout.tres"),
	preload("res://data/weapons/g3sg1.tres"),
	preload("res://data/weapons/sg550.tres"),
	preload("res://data/weapons/p228.tres"),
	preload("res://data/weapons/deagle.tres"),
	preload("res://data/weapons/fiveseven.tres"),
	preload("res://data/weapons/elite.tres"),
	preload("res://data/weapons/m3.tres"),
	preload("res://data/weapons/xm1014.tres"),
	preload("res://data/weapons/mac10.tres"),
	preload("res://data/weapons/tmp.tres"),
	preload("res://data/weapons/mp5.tres"),
	preload("res://data/weapons/ump45.tres"),
	preload("res://data/weapons/p90.tres"),
	preload("res://data/weapons/m249.tres"),
	preload("res://data/weapons/knife.tres")
]
static var WEAPONS: Dictionary = {}
const PRIMARY_WEAPONS: Array[String] = ["m3", "xm1014", "mac10", "tmp", "mp5", "ump45", "p90", "ak47", "m4a1", "galil", "famas", "aug", "sg552", "awp", "scout", "g3sg1", "sg550", "m249"]
const PISTOL_WEAPONS: Array[String] = ["usp", "glock18", "p228", "deagle", "fiveseven", "elite"]

const CATEGORY_ITEM_ORDER := {
	"pistols": ["glock18", "usp", "p228", "deagle", "fiveseven", "elite"],
	"shotguns": ["m3", "xm1014"],
	"smgs": ["mac10", "tmp", "mp5", "ump45", "p90"],
	"rifles": ["galil", "ak47", "famas", "scout", "m4a1", "aug", "sg552", "sg550", "awp", "g3sg1"],
	"machine_guns": ["m249"],
	"primary_ammo": ["primary_ammo"],
	"secondary_ammo": ["secondary_ammo"],
	"equipment": ["kevlar", "vesthelm", "flashbang", "hegrenade", "smokegrenade", "defuser", "nightvision"],
}
const AUTOBUY_ITEM_MAP := {
	"m4a1": "m4a1", "ak47": "ak47", "famas": "famas", "galil": "galil", "p90": "p90", "mp5": "mp5",
	"primammo": "primary_ammo", "secammo": "secondary_ammo", "defuser": "defuser",
	"vesthelm": "vesthelm", "vest": "kevlar", "nightvision": "nightvision",
}
const REBUY_ORDER := ["primaryweapon", "primaryammo", "defuser", "armor", "hegrenade", "flashbang", "smokegrenade", "secondaryweapon", "secondaryammo", "nightvision"]

const BUY_ITEM_RESOURCES := [
	preload("res://data/buy_items/p228.tres"),
	preload("res://data/buy_items/deagle.tres"),
	preload("res://data/buy_items/fiveseven.tres"),
	preload("res://data/buy_items/elite.tres"),
	preload("res://data/buy_items/m3.tres"),
	preload("res://data/buy_items/xm1014.tres"),
	preload("res://data/buy_items/mac10.tres"),
	preload("res://data/buy_items/tmp.tres"),
	preload("res://data/buy_items/mp5.tres"),
	preload("res://data/buy_items/ump45.tres"),
	preload("res://data/buy_items/p90.tres"),
	preload("res://data/buy_items/m249.tres"),
	preload("res://data/buy_items/usp.tres"),
	preload("res://data/buy_items/glock18.tres"),
	preload("res://data/buy_items/ak47.tres"),
	preload("res://data/buy_items/m4a1.tres"),
	preload("res://data/buy_items/galil.tres"),
	preload("res://data/buy_items/famas.tres"),
	preload("res://data/buy_items/aug.tres"),
	preload("res://data/buy_items/sg552.tres"),
	preload("res://data/buy_items/awp.tres"),
	preload("res://data/buy_items/scout.tres"),
	preload("res://data/buy_items/g3sg1.tres"),
	preload("res://data/buy_items/sg550.tres"),
	preload("res://data/buy_items/kevlar.tres"),
	preload("res://data/buy_items/vesthelm.tres"),
	preload("res://data/buy_items/defuser.tres"),
	preload("res://data/buy_items/hegrenade.tres"),
	preload("res://data/buy_items/flashbang.tres"),
	preload("res://data/buy_items/smokegrenade.tres"),
	preload("res://data/buy_items/nightvision.tres"),
	preload("res://data/buy_items/primary_ammo.tres"),
	preload("res://data/buy_items/secondary_ammo.tres")
]
static var ITEMS: Dictionary = {}


static func _static_init() -> void:
	WEAPONS = _build_weapon_dictionary()
	ITEMS = _build_item_dictionary()


static func _build_weapon_dictionary() -> Dictionary:
	var result: Dictionary = {}
	for resource_value in WEAPON_RESOURCES:
		if resource_value == null:
			continue
		var weapon_id := String(resource_value.get("id"))
		var weapon_values: Variant = resource_value.call("to_dictionary")
		if not weapon_id.is_empty() and weapon_values is Dictionary:
			result[weapon_id] = weapon_values
	if result.is_empty():
		push_error("CS16ItemCatalog failed to load weapon Resource data.")
	return result


static func _build_item_dictionary() -> Dictionary:
	var result: Dictionary = {}
	for resource_value in BUY_ITEM_RESOURCES:
		if resource_value == null:
			continue
		var item_id := String(resource_value.get("id"))
		var item_values: Variant = resource_value.call("to_dictionary")
		if not item_id.is_empty() and item_values is Dictionary:
			result[item_id] = item_values
	if result.is_empty():
		push_error("CS16ItemCatalog failed to load buy item Resource data.")
	return result


static func get_weapon_resource(weapon_name: StringName) -> Resource:
	for resource_value in WEAPON_RESOURCES:
		if resource_value != null and resource_value.get("id") == weapon_name:
			return resource_value
	return null


static func get_buy_item_resource(item_name: StringName) -> Resource:
	for resource_value in BUY_ITEM_RESOURCES:
		if resource_value != null and resource_value.get("id") == item_name:
			return resource_value
	return null
