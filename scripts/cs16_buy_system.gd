extends Node
class_name CS16BuySystem
## Purchase rules for the implemented CS16 armory and equipment.

const ITEM_CATALOG := preload("res://scripts/cs16_item_catalog.gd")
const CATEGORY_ITEM_ORDER := ITEM_CATALOG.CATEGORY_ITEM_ORDER
const AUTOBUY_ITEM_MAP := ITEM_CATALOG.AUTOBUY_ITEM_MAP
const REBUY_ORDER := ITEM_CATALOG.REBUY_ORDER
static var ITEMS: Dictionary = {}



var defuse_kit_owned := false
var nightvision_owned := false
var nightvision_active := false
var in_buy_zone := false
var buy_zone_team := 0
var _rebuy_snapshot: Dictionary = {}



static func _static_init() -> void:
	ITEMS = ITEM_CATALOG.ITEMS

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
	var ordered_items: Array = CATEGORY_ITEM_ORDER.get(category, [])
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
