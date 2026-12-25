extends Node
class_name CS16BuySystem
## Purchase rules for the implemented CS16 armory and equipment.

const CATEGORY_ITEM_ORDER := {
	"pistols": ["usp", "glock18", "p228", "deagle", "fiveseven", "elite"],
	"shotguns": ["m3", "xm1014"],
	"smgs": ["mac10", "tmp", "mp5", "ump45", "p90"],
	"rifles": ["ak47", "m4a1", "sg552", "aug", "galil", "famas", "scout", "awp", "g3sg1", "sg550"],
	"machine_guns": ["m249"],
	"primary_ammo": ["primary_ammo"],
	"secondary_ammo": ["secondary_ammo"],
	"equipment": ["kevlar", "vesthelm", "flashbang", "hegrenade", "smokegrenade", "defuser"],
}

const ITEMS := {
	"p228": {"name": "P228", "price": 600, "category": "pistols", "teams": [1, 2], "kind": "weapon"},
	"deagle": {"name": "Desert Eagle", "price": 650, "category": "pistols", "teams": [1, 2], "kind": "weapon"},
	"fiveseven": {"name": "Five-SeveN", "price": 750, "category": "pistols", "teams": [2], "kind": "weapon"},
	"elite": {"name": "Dual Berettas", "price": 800, "category": "pistols", "teams": [1], "kind": "weapon"},
	"m3": {"name": "M3", "price": 1700, "category": "shotguns", "teams": [1, 2], "kind": "weapon"},
	"xm1014": {"name": "XM1014", "price": 3000, "category": "shotguns", "teams": [1, 2], "kind": "weapon"},
	"mac10": {"name": "MAC-10", "price": 1400, "category": "smgs", "teams": [1], "kind": "weapon"},
	"tmp": {"name": "TMP", "price": 1250, "category": "smgs", "teams": [2], "kind": "weapon"},
	"mp5": {"name": "MP5 Navy", "price": 1500, "category": "smgs", "teams": [1, 2], "kind": "weapon"},
	"ump45": {"name": "UMP-45", "price": 1700, "category": "smgs", "teams": [1, 2], "kind": "weapon"},
	"p90": {"name": "P90", "price": 2350, "category": "smgs", "teams": [1, 2], "kind": "weapon"},
	"m249": {"name": "M249", "price": 5750, "category": "machine_guns", "teams": [1, 2], "kind": "weapon"},
	"usp": {"name": "USP", "price": 500, "category": "pistols", "teams": [2], "kind": "weapon"},
	"glock18": {"name": "Glock-18", "price": 400, "category": "pistols", "teams": [1], "kind": "weapon"},
	"ak47": {"name": "AK-47", "price": 2500, "category": "rifles", "teams": [1], "kind": "weapon"},
	"m4a1": {"name": "M4A1", "price": 3100, "category": "rifles", "teams": [2], "kind": "weapon"},
	"galil": {"name": "Galil", "price": 2000, "category": "rifles", "teams": [1], "kind": "weapon"},
	"famas": {"name": "FAMAS", "price": 2250, "category": "rifles", "teams": [2], "kind": "weapon"},
	"aug": {"name": "AUG", "price": 3500, "category": "rifles", "teams": [2], "kind": "weapon"},
	"sg552": {"name": "SG 552", "price": 3500, "category": "rifles", "teams": [1], "kind": "weapon"},
	"awp": {"name": "AWP", "price": 4750, "category": "rifles", "teams": [1, 2], "kind": "weapon"},
	"scout": {"name": "Scout", "price": 2750, "category": "rifles", "teams": [1, 2], "kind": "weapon"},
	"g3sg1": {"name": "G3SG1", "price": 5000, "category": "rifles", "teams": [1], "kind": "weapon"},
	"sg550": {"name": "SG 550", "price": 4200, "category": "rifles", "teams": [2], "kind": "weapon"},
	"kevlar": {"name": "Kevlar", "price": 650, "category": "equipment", "teams": [1, 2], "kind": "armor"},
	"vesthelm": {"name": "Kevlar + Helmet", "price": 1000, "category": "equipment", "teams": [1, 2], "kind": "helmet"},
	"defuser": {"name": "Defuse Kit", "price": 200, "category": "equipment", "teams": [2], "kind": "defuser"},
	"hegrenade": {"name": "HE Grenade", "price": 300, "category": "equipment", "teams": [1, 2], "kind": "grenade"},
	"flashbang": {"name": "Flashbang", "price": 200, "category": "equipment", "teams": [1, 2], "kind": "grenade"},
	"smokegrenade": {"name": "Smoke Grenade", "price": 300, "category": "equipment", "teams": [1, 2], "kind": "grenade"},
	"primary_ammo": {"name": "Primary Ammo", "price": 60, "category": "primary_ammo", "teams": [1, 2], "kind": "primary_ammo"},
	"secondary_ammo": {"name": "Secondary Ammo", "price": 20, "category": "secondary_ammo", "teams": [1, 2], "kind": "secondary_ammo"}
}

var defuse_kit_owned := false
var in_buy_zone := false
var buy_zone_team := 0


func set_buy_zone(team_value: int, inside: bool) -> void:
	if inside:
		buy_zone_team = team_value
		in_buy_zone = true
	else:
		in_buy_zone = false
		buy_zone_team = 0


func get_price(item_id: String, weapon_controller: CS16WeaponController,
		damageable: CS16Damageable) -> int:
	if not ITEMS.has(item_id):
		return 0
	var price := int(ITEMS[item_id].price)
	if item_id == "vesthelm" and damageable.armor >= 100.0 and not damageable.has_helmet:
		price = 350
	return price


func can_purchase(item_id: String, team_value: int, match_state: CS16MatchState,
		weapon_controller: CS16WeaponController = null,
		damageable: CS16Damageable = null, grenade_controller = null) -> bool:
	if not ITEMS.has(item_id) or not in_buy_zone or buy_zone_team != team_value:
		return false
	if not match_state.can_buy() or team_value not in ITEMS[item_id].teams:
		return false
	if weapon_controller == null or damageable == null:
		return false
	if not match_state.can_afford(get_price(item_id, weapon_controller, damageable)):
		return false
	match str(ITEMS[item_id].kind):
		"armor":
			if damageable.armor >= 100.0:
				return false
		"helmet":
			if damageable.has_helmet:
				return false
		"defuser":
			if defuse_kit_owned:
				return false
		"primary_ammo":
			if not weapon_controller.can_buy_ammo_for_slot("primary"):
				return false
		"secondary_ammo":
			if not weapon_controller.can_buy_ammo_for_slot("secondary"):
				return false
		"grenade":
			if grenade_controller == null or not grenade_controller.can_add_grenade(item_id):
				return false
	return true


func purchase(item_id: String, team_value: int, match_state: CS16MatchState,
		weapon_controller: CS16WeaponController, damageable: CS16Damageable, grenade_controller = null) -> bool:
	if not can_purchase(item_id, team_value, match_state, weapon_controller, damageable, grenade_controller):
		return false
	var item: Dictionary = ITEMS[item_id]
	var purchase_price := get_price(item_id, weapon_controller, damageable)
	var succeeded := false
	match str(item.kind):
		"weapon":
			succeeded = weapon_controller.purchase_weapon(item_id)
		"armor":
			damageable.armor = 100.0
			succeeded = true
		"helmet":
			damageable.armor = 100.0
			damageable.has_helmet = true
			succeeded = true
		"defuser":
			defuse_kit_owned = true
			succeeded = true
		"primary_ammo":
			succeeded = weapon_controller.buy_ammo_for_slot("primary") > 0
		"secondary_ammo":
			succeeded = weapon_controller.buy_ammo_for_slot("secondary") > 0
		"grenade":
			succeeded = grenade_controller.add_grenade(item_id)
	if not succeeded:
		return false
	return match_state.spend_money(purchase_price)

func reset_for_new_round() -> void:
	defuse_kit_owned = false
	set_buy_zone(0, false)


func get_items_for_category(category: String, team_value: int) -> Array[String]:
	var result: Array[String] = []
	var ordered_items: Array = CATEGORY_ITEM_ORDER.get(category, [])
	for item_id in ordered_items:
		var item: Dictionary = ITEMS.get(item_id, {})
		if not item.is_empty() and str(item.category) == category and team_value in item.teams:
			result.append(item_id)
	return result


func get_item(item_id: String) -> Dictionary:
	return ITEMS.get(item_id, {}).duplicate(true)
