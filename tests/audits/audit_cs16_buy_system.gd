extends SceneTree
## Runtime integration audit for team-specific CS16 purchases.

const PLAYER_SCENE := preload("res://scenes/player.tscn")
const MATCH_STATE := preload("res://scripts/cs16_match_state.gd")
const BUY_SYSTEM := preload("res://scripts/cs16_buy_system.gd")


func _initialize() -> void:
	call_deferred("_run_audit")


func _run_audit() -> void:
	await process_frame
	var player := PLAYER_SCENE.instantiate() as CharacterBody3D
	if player == null:
		_fail("Could not instantiate player for buy-system audit.")
		return
	get_root().add_child(player)
	for _frame in range(3):
		await process_frame
	var controller := player.get_node("WeaponController") as CS16WeaponController
	var damageable := player.get_node("CS16Damageable") as CS16Damageable
	var state := MATCH_STATE.new()
	var purchases := BUY_SYSTEM.new()
	if state.money != 16000:
		_fail("Default starting money must be $16000.")
		return
	var expected_new_items := {
		"p228": [600, "pistols", [1, 2]],
		"deagle": [650, "pistols", [1, 2]],
		"fiveseven": [750, "pistols", [2]],
		"elite": [800, "pistols", [1]],
		"m3": [1700, "shotguns", [1, 2]],
		"xm1014": [3000, "shotguns", [1, 2]],
		"mac10": [1400, "smgs", [1]],
		"tmp": [1250, "smgs", [2]],
		"mp5": [1500, "smgs", [1, 2]],
		"ump45": [1700, "smgs", [1, 2]],
		"p90": [2350, "smgs", [1, 2]],
		"m249": [5750, "machine_guns", [1, 2]],
		"primary_ammo": [60, "primary_ammo", [1, 2]],
		"secondary_ammo": [20, "secondary_ammo", [1, 2]],
		"nightvision": [1250, "equipment", [1, 2]],
	}
	for item_id in expected_new_items:
		if not BUY_SYSTEM.ITEMS.has(item_id):
			_fail("Missing buy-menu item: " + item_id)
			return
		var item: Dictionary = BUY_SYSTEM.ITEMS[item_id]
		var expected: Array = expected_new_items[item_id]
		if int(item.price) != int(expected[0]) or str(item.category) != str(expected[1]) or item.teams != expected[2]:
			_fail(item_id + " buy price, category or team restriction is incorrect.")
			return
	for weapon_id in CS16WeaponController.WEAPONS:
		if weapon_id == "knife":
			continue
		if not BUY_SYSTEM.ITEMS.has(weapon_id):
			_fail("Weapon behavior data has no corresponding buy item: " + weapon_id)
			return
	for item_id in BUY_SYSTEM.ITEMS:
		var catalog_item: Dictionary = BUY_SYSTEM.ITEMS[item_id]
		if str(catalog_item.kind) == "weapon" and not CS16WeaponController.WEAPONS.has(item_id):
			_fail("Buy catalog exposes a weapon without weapon behavior data: " + item_id)
			return
		var item_category := str(catalog_item.category)
		if not CS16BuySystem.CATEGORY_ITEM_ORDER.get(item_category, []).has(item_id):
			_fail("Buy catalog item is missing from its category order: " + item_id)
			return
	# Keep purchase-accounting checks independent from the default starting balance.
	state.money = 800
	if controller == null or damageable == null:
		_fail("Player is missing weapon controller or damageable.")
		return
	if not state.select_team(MATCH_STATE.Team.COUNTER_TERRORISTS) or not state.start_round():
		_fail("Could not initialize CT round.")
		return
	controller.set_starting_weapon("usp")
	state.add_money(5000)
	purchases.set_buy_zone(MATCH_STATE.Team.COUNTER_TERRORISTS, true)
	if not purchases.purchase("m4a1", state.team, state, controller, damageable):
		_fail("CT could not buy an affordable M4A1 in its buy zone.")
		return
	if state.money != 2700 or controller.current_weapon != "m4a1":
		_fail("M4A1 purchase did not equip weapon and deduct $3100.")
		return
	if controller.owned_weapons != ["usp", "m4a1"]:
		_fail("Primary purchase did not preserve the pistol and equip one primary slot.")
		return
	if purchases.purchase("ak47", state.team, state, controller, damageable):
		_fail("CT was allowed to buy the T-only AK-47.")
		return
	if purchases.purchase("defuser", MATCH_STATE.Team.TERRORISTS, state, controller, damageable):
		_fail("Defuse kit was allowed for the T team.")
		return
	if not purchases.purchase("kevlar", state.team, state, controller, damageable):
		_fail("CT could not buy Kevlar.")
		return
	if damageable.armor != 100.0 or state.money != 2050:
		_fail("Kevlar purchase did not apply 100 armor and deduct $650.")
		return
	if purchases.get_price("vesthelm", controller, damageable) != 350:
		_fail("Helmet upgrade price must be $350 when Kevlar is already owned.")
		return
	if not purchases.purchase("vesthelm", state.team, state, controller, damageable):
		_fail("CT could not upgrade Kevlar to a helmet.")
		return
	if not damageable.has_helmet or state.money != 1700:
		_fail("Helmet upgrade did not apply the helmet and deduct $350.")
		return
	if not purchases.purchase("defuser", state.team, state, controller, damageable):
		_fail("CT could not buy a defuse kit.")
		return
	if purchases.purchase("defuser", state.team, state, controller, damageable):
		_fail("A second defuse kit purchase was allowed.")
		return
	controller.reserve["m4a1"] = 0
	if purchases.get_price("primary_ammo", controller, damageable) != 60 or not purchases.purchase("primary_ammo", state.team, state, controller, damageable) or controller.reserve["m4a1"] != 90:
		_fail("Primary ammunition purchase failed, did not refill the owned rifle or used an incorrect price.")
		return
	controller.set_starting_weapon("usp")
	controller.reserve["usp"] = 0
	if purchases.get_price("secondary_ammo", controller, damageable) != 20 or not purchases.purchase("secondary_ammo", state.team, state, controller, damageable) or controller.reserve["usp"] != 100:
		_fail("Secondary ammunition purchase failed, did not refill the owned pistol or used an incorrect price.")
		return
	purchases.set_buy_zone(MATCH_STATE.Team.COUNTER_TERRORISTS, true)
	if not purchases.purchase("nightvision", state.team, state, controller, damageable):
		_fail("CT could not buy Night Vision in the buy zone.")
		return
	if not purchases.nightvision_owned or purchases.nightvision_active:
		_fail("Night Vision purchase did not grant owned-but-disabled equipment state.")
		return
	if not purchases.toggle_night_vision() or purchases.toggle_night_vision():
		_fail("Night Vision toggle did not switch on and off correctly.")
		return
	purchases.reset_for_new_round()
	if purchases.nightvision_owned or purchases.nightvision_active:
		_fail("Night Vision did not reset at the start of a new round.")
		return
	purchases.set_buy_zone(MATCH_STATE.Team.TERRORISTS, true)
	if purchases.purchase("m4a1", state.team, state, controller, damageable):
		_fail("Purchase was allowed from the opposing team's buy zone.")
		return
	purchases.set_buy_zone(MATCH_STATE.Team.COUNTER_TERRORISTS, false)
	if purchases.purchase("awp", state.team, state, controller, damageable):
		_fail("Purchase was allowed outside a buy zone.")
		return
	state.finish_round(MATCH_STATE.Team.COUNTER_TERRORISTS)
	if purchases.purchase("awp", state.team, state, controller, damageable):
		_fail("Purchase was allowed after the round ended.")
		return
	print("CS16 buy-system audit passed: CT/T restrictions, buy zone, round buy time, money deduction, primary slot replacement and Kevlar.")
	player.queue_free()
	await process_frame
	quit(0)


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
