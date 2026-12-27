extends Node
class_name CS16BuySystem
## Purchase rules for the implemented CS16 armory and equipment.

const CATEGORY_ITEM_ORDER_BY_TEAM := {
	1: {
		"pistols": ["glock18", "p228", "deagle", "elite"],
		"shotguns": ["m3", "xm1014"],
		"smgs": ["mac10", "mp5", "ump45", "p90"],
		"rifles": ["galil", "ak47", "scout", "sg552", "awp", "g3sg1"],
		"machine_guns": ["m249"],
		"primary_ammo": ["primary_ammo"],
		"secondary_ammo": ["secondary_ammo"],
		"equipment": ["kevlar", "vesthelm", "flashbang", "hegrenade", "smokegrenade", "nightvision"],
	},
	2: {
		"pistols": ["glock18", "usp", "p228", "deagle", "fiveseven"],
		"shotguns": ["m3", "xm1014"],
		"smgs": ["tmp", "mp5", "ump45", "p90"],
		"rifles": ["famas", "scout", "m4a1", "aug", "sg550", "awp"],
		"machine_guns": ["m249"],
		"primary_ammo": ["primary_ammo"],
		"secondary_ammo": ["secondary_ammo"],
		"equipment": ["kevlar", "vesthelm", "flashbang", "hegrenade", "smokegrenade", "defuser", "nightvision"],
	},
}
const AUTOBUY_ITEM_MAP := {
	"m4a1": "m4a1", "ak47": "ak47", "famas": "famas", "galil": "galil", "p90": "p90", "mp5": "mp5",
	"primammo": "primary_ammo", "secammo": "secondary_ammo", "defuser": "defuser",
	"vesthelm": "vesthelm", "vest": "kevlar", "nightvision": "nightvision",
}
const REBUY_ORDER := ["primaryweapon", "primaryammo", "defuser", "armor", "hegrenade", "flashbang", "smokegrenade", "secondaryweapon", "secondaryammo", "nightvision"]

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
	"nightvision": {"name": "Night Vision", "price": 1250, "category": "equipment", "teams": [1, 2], "kind": "nightvision"},
	"primary_ammo": {"name": "Primary Ammo", "price": 60, "category": "primary_ammo", "teams": [1, 2], "kind": "primary_ammo"},
	"secondary_ammo": {"name": "Secondary Ammo", "price": 20, "category": "secondary_ammo", "teams": [1, 2], "kind": "secondary_ammo"}
}

var defuse_kit_owned := false
var nightvision_owned := false
var nightvision_active := false
var in_buy_zone := false
var buy_zone_team := 0
var _rebuy_snapshot: Dictionary = {}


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
		"nightvision":
			if nightvision_owned:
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
		"nightvision":
			nightvision_owned = true
			nightvision_active = false
			succeeded = true
		"primary_ammo":
			succeeded = weapon_controller.buy_ammo_for_slot("primary") > 0
		"secondary_ammo":
			succeeded = weapon_controller.buy_ammo_for_slot("secondary") > 0
		"grenade":
			succeeded = grenade_controller.add_grenade(item_id)
	if not succeeded:
		return false
	if not match_state.spend_money(purchase_price):
		return false
	_capture_rebuy_snapshot(weapon_controller, damageable, grenade_controller)
	return true

func toggle_night_vision() -> bool:
	if not nightvision_owned:
		return false
	nightvision_active = not nightvision_active
	return nightvision_active


func reset_for_new_round() -> void:
	defuse_kit_owned = false
	nightvision_owned = false
	nightvision_active = false
	set_buy_zone(0, false)


func get_items_for_category(category: String, team_value: int) -> Array[String]:
	var result: Array[String] = []
	var team_order: Dictionary = CATEGORY_ITEM_ORDER_BY_TEAM.get(team_value, {})
	var ordered_items: Array = team_order.get(category, [])
	for item_id in ordered_items:
		var item: Dictionary = ITEMS.get(item_id, {})
		if not item.is_empty() and str(item.category) == category and team_value in item.teams:
			result.append(item_id)
	return result


func get_item(item_id: String) -> Dictionary:
	return ITEMS.get(item_id, {}).duplicate(true)

func has_rebuy_snapshot() -> bool:
	return not _rebuy_snapshot.is_empty()


func autobuy(team_value: int, match_state: CS16MatchState,
		weapon_controller: CS16WeaponController, damageable: CS16Damageable,
		grenade_controller = null) -> Array[String]:
	var purchased: Array[String] = []
	var has_primary := _owned_slot_weapon(weapon_controller, CS16WeaponController.PRIMARY_WEAPONS) != ""
	for alias in _read_buy_config("res://data/cs16_original_ui/autobuy.txt"):
		var item_id: String = str(AUTOBUY_ITEM_MAP.get(alias, ""))
		if item_id.is_empty():
			continue
		if item_id in CS16WeaponController.PRIMARY_WEAPONS:
			if has_primary:
				continue
			if purchase(item_id, team_value, match_state, weapon_controller, damageable, grenade_controller):
				purchased.append(item_id)
				has_primary = true
		elif purchase(item_id, team_value, match_state, weapon_controller, damageable, grenade_controller):
			purchased.append(item_id)
	return purchased


func rebuy(team_value: int, match_state: CS16MatchState,
		weapon_controller: CS16WeaponController, damageable: CS16Damageable,
		grenade_controller = null) -> Array[String]:
	var purchased: Array[String] = []
	if _rebuy_snapshot.is_empty():
		return purchased
	var snapshot := _rebuy_snapshot.duplicate(true)
	for category in REBUY_ORDER:
		match category:
			"primaryweapon":
				var primary: String = str(snapshot.get("primary_weapon", ""))
				if not primary.is_empty() and not weapon_controller.owned_weapons.has(primary):
					if purchase(primary, team_value, match_state, weapon_controller, damageable, grenade_controller):
						purchased.append(primary)
			"primaryammo":
				var primary_weapon: String = str(snapshot.get("primary_weapon", ""))
				if not primary_weapon.is_empty() and int(weapon_controller.reserve.get(primary_weapon, 0)) < int(snapshot.get("primary_reserve", 0)):
					if purchase("primary_ammo", team_value, match_state, weapon_controller, damageable, grenade_controller):
						purchased.append("primary_ammo")
			"defuser":
				if bool(snapshot.get("defuser", false)) and not defuse_kit_owned:
					if purchase("defuser", team_value, match_state, weapon_controller, damageable, grenade_controller):
						purchased.append("defuser")
			"armor":
				var armor_item: String = str(snapshot.get("armor", ""))
				if armor_item == "vesthelm" and not damageable.has_helmet:
					if purchase("vesthelm", team_value, match_state, weapon_controller, damageable, grenade_controller):
						purchased.append("vesthelm")
				elif armor_item == "kevlar" and damageable.armor < 100.0:
					if purchase("kevlar", team_value, match_state, weapon_controller, damageable, grenade_controller):
						purchased.append("kevlar")
			"hegrenade", "flashbang", "smokegrenade":
				if grenade_controller != null:
					var target_count := int(snapshot.get("grenades", {}).get(category, 0))
					var missing_count := maxi(0, target_count - grenade_controller.get_grenade_count(category))
					for _grenade_index in range(missing_count):
						if not purchase(category, team_value, match_state, weapon_controller, damageable, grenade_controller):
							break
						purchased.append(category)
			"secondaryweapon":
				var secondary: String = str(snapshot.get("secondary_weapon", ""))
				if not secondary.is_empty() and not weapon_controller.owned_weapons.has(secondary):
					if purchase(secondary, team_value, match_state, weapon_controller, damageable, grenade_controller):
						purchased.append(secondary)
			"secondaryammo":
				var secondary_weapon: String = str(snapshot.get("secondary_weapon", ""))
				if not secondary_weapon.is_empty() and int(weapon_controller.reserve.get(secondary_weapon, 0)) < int(snapshot.get("secondary_reserve", 0)):
					if purchase("secondary_ammo", team_value, match_state, weapon_controller, damageable, grenade_controller):
						purchased.append("secondary_ammo")
			"nightvision":
				if bool(snapshot.get("nightvision", false)) and not nightvision_owned:
					if purchase("nightvision", team_value, match_state, weapon_controller, damageable, grenade_controller):
						purchased.append("nightvision")
	return purchased


func _capture_rebuy_snapshot(weapon_controller: CS16WeaponController,
		damageable: CS16Damageable, grenade_controller = null) -> void:
	var primary := _owned_slot_weapon(weapon_controller, CS16WeaponController.PRIMARY_WEAPONS)
	var secondary := _owned_slot_weapon(weapon_controller, CS16WeaponController.PISTOL_WEAPONS)
	var grenade_counts := {}
	for grenade_id in ["hegrenade", "flashbang", "smokegrenade"]:
		grenade_counts[grenade_id] = grenade_controller.get_grenade_count(grenade_id) if grenade_controller != null else 0
	var armor_item := "vesthelm" if damageable.has_helmet else "kevlar" if damageable.armor > 0.0 else ""
	_rebuy_snapshot = {
		"primary_weapon": primary,
		"primary_reserve": int(weapon_controller.reserve.get(primary, 0)),
		"secondary_weapon": secondary,
		"secondary_reserve": int(weapon_controller.reserve.get(secondary, 0)),
		"defuser": defuse_kit_owned,
		"nightvision": nightvision_owned,
		"armor": armor_item,
		"grenades": grenade_counts,
	}


func _owned_slot_weapon(weapon_controller: CS16WeaponController, slot_weapons: Array[String]) -> String:
	for weapon_name in weapon_controller.owned_weapons:
		if weapon_name in slot_weapons:
			return weapon_name
	return ""


func _read_buy_config(path: String) -> Array[String]:
	var result: Array[String] = []
	if not FileAccess.file_exists(path):
		return result
	for raw_line in FileAccess.get_file_as_string(path).split("\n"):
		var line := str(raw_line).strip_edges().to_lower()
		if line.is_empty() or line.begins_with("//") or line.begins_with("#"):
			continue
		result.append(line)
	return result
