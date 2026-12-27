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
static var WEAPONS: Dictionary = _build_weapon_dictionary()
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
static var ITEMS: Dictionary = _build_item_dictionary()


static func _build_weapon_dictionary() -> Dictionary:
	var result: Dictionary = {}
	for resource_value in WEAPON_RESOURCES:
		var weapon_data := resource_value as CS16WeaponData
		if weapon_data != null:
			result[String(weapon_data.id)] = weapon_data.to_dictionary()
	return result


static func _build_item_dictionary() -> Dictionary:
	var result: Dictionary = {}
	for resource_value in BUY_ITEM_RESOURCES:
		var item_data := resource_value as CS16BuyItemData
		if item_data != null:
			result[String(item_data.id)] = item_data.to_dictionary()
	return result


static func get_weapon_resource(weapon_name: StringName) -> CS16WeaponData:
	for resource_value in WEAPON_RESOURCES:
		var weapon_data := resource_value as CS16WeaponData
		if weapon_data != null and weapon_data.id == weapon_name:
			return weapon_data
	return null


static func get_buy_item_resource(item_name: StringName) -> CS16BuyItemData:
	for resource_value in BUY_ITEM_RESOURCES:
		var item_data := resource_value as CS16BuyItemData
		if item_data != null and item_data.id == item_name:
			return item_data
	return null
