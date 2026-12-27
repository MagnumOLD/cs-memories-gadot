extends SceneTree
## Headless integration audit for grenade purchases, inventory, throwing and effects.

const PLAYER_SCENE := preload("res://scenes/player.tscn")
const GRENADE_PROJECTILE := preload("res://scripts/cs16_grenade_projectile.gd")
const MATCH_STATE := preload("res://scripts/cs16_match_state.gd")
const BUY_SYSTEM := preload("res://scripts/cs16_buy_system.gd")
const INVENTORY_SELECTION := preload("res://scripts/cs16_weapon_selection_controller.gd")


func _initialize() -> void:
	call_deferred("_run_audit")


func _run_audit() -> void:
	await process_frame
	var player := PLAYER_SCENE.instantiate() as CharacterBody3D
	var target := PLAYER_SCENE.instantiate() as CharacterBody3D
	if player == null or target == null:
		_fail("Could not instantiate players for grenade audit.")
		return
	player.add_to_group("cs16_players")
	target.add_to_group("cs16_players")
	player.position = Vector3.ZERO
	target.position = Vector3(0.0, 0.0, -1.0)
	get_root().add_child(player)
	get_root().add_child(target)
	var controller := CS16GrenadeController.new()
	controller.name = "GrenadeController"
	player.add_child(controller)
	controller.configure_world(get_root())
	for _frame in range(4):
		await physics_frame

	var weapon_controller := player.get_node("WeaponController") as CS16WeaponController
	var viewmodel := player.get_node("Camera3D/ViewModel") as CS16ViewModel
	var damageable := player.get_node("CS16Damageable") as CS16Damageable
	var state := MATCH_STATE.new()
	var purchases := BUY_SYSTEM.new()
	if not state.select_team(MATCH_STATE.Team.COUNTER_TERRORISTS) or not state.start_round():
		_fail("Could not initialize CT round for grenade purchases.")
		return
	purchases.set_buy_zone(MATCH_STATE.Team.COUNTER_TERRORISTS, true)
	if not purchases.purchase("hegrenade", state.team, state, weapon_controller, damageable, controller):
		_fail("HE grenade purchase failed.")
		return
	if not purchases.purchase("flashbang", state.team, state, weapon_controller, damageable, controller):
		_fail("Flashbang purchase failed.")
		return
	if not purchases.purchase("flashbang", state.team, state, weapon_controller, damageable, controller):
		_fail("Second flashbang purchase failed.")
		return
	if purchases.purchase("flashbang", state.team, state, weapon_controller, damageable, controller):
		_fail("Flashbang inventory exceeded its two-grenade limit.")
		return
	if not purchases.purchase("smokegrenade", state.team, state, weapon_controller, damageable, controller):
		_fail("Smoke grenade purchase failed.")
		return
	if controller.get_grenade_count("hegrenade") != 1 or controller.get_grenade_count("flashbang") != 2 or controller.get_grenade_count("smokegrenade") != 1:
		_fail("Purchased grenade inventory counts are incorrect.")
		return
	if state.money != 15000:
		_fail("Grenade purchases did not deduct the exact $1000 total.")
		return

	if controller.has_selected_grenade():
		_fail("Purchasing a grenade must not silently equip it; the player must select slot 4 or cycle to it.")
		return
	if not controller.select_grenade("hegrenade") or not controller.has_selected_grenade():
		_fail("Selecting an owned HE grenade did not equip it.")
		return
	if viewmodel == null or not viewmodel.set_equipment("hegrenade") or viewmodel.equipment_name != "hegrenade":
		_fail("Selecting an HE grenade did not load the original first-person viewmodel.")
		return
	if viewmodel.animation_player == null or not viewmodel.animation_player.has_animation("pullpin") or not viewmodel.animation_player.has_animation("throw"):
		_fail("Original HE grenade viewmodel is missing its pull-pin or throw animation.")
		return
	controller.clear_selection()
	if controller.has_selected_grenade():
		_fail("Clearing the grenade selection left a grenade equipped.")
		return
	var inventory_selection := INVENTORY_SELECTION.new() as CS16WeaponSelectionController
	player.add_child(inventory_selection)
	inventory_selection.configure(weapon_controller, controller, null, state, null, null, player, player.get_node("Camera3D") as Camera3D)
	if not inventory_selection.select_inventory_item(weapon_controller.current_weapon):
		_fail("Could not establish the starting firearm for the last-item toggle audit.")
		return
	if not inventory_selection.select_inventory_item("grenade:hegrenade"):
		_fail("Could not select the HE grenade through the unified inventory controller.")
		return
	var q_event := InputEventKey.new()
	q_event.pressed = true
	q_event.physical_keycode = KEY_Q
	if not inventory_selection.handle_weapon_selection_key(q_event):
		_fail("Q did not trigger the original last-inventory-item action.")
		return
	if controller.has_selected_grenade() or weapon_controller.current_weapon != "usp":
		_fail("Q did not return from the selected grenade to the previous firearm.")
		return
	if not inventory_selection.handle_weapon_selection_key(q_event):
		_fail("Second Q press was not handled.")
		return
	if not controller.has_selected_grenade() or controller.selected_grenade != "hegrenade":
		_fail("Repeated Q presses did not toggle between the last firearm and grenade.")
		return
	if not inventory_selection.cycle_grenade_selection() or controller.selected_grenade != "flashbang":
		_fail("V-style grenade cycling did not update the last-inventory history.")
		return
	if not inventory_selection.handle_weapon_selection_key(q_event) or controller.selected_grenade != "hegrenade":
		_fail("Q did not return to the grenade selected immediately before cycling.")
		return
	controller.clear_selection()
	if not inventory_selection.select_inventory_item("usp"):
		_fail("Could not restore the USP before testing direct weapon changes.")
		return
	inventory_selection.reset_inventory_history()
	if not weapon_controller.switch_weapon("knife"):
		_fail("Could not directly switch to the knife for the lastinv signal audit.")
		return
	if not inventory_selection.handle_weapon_selection_key(q_event) or weapon_controller.current_weapon != "usp":
		_fail("Q did not track a firearm change made outside the inventory selection controller.")
		return
	if not controller.cycle_grenade() or not controller.has_selected_grenade():
		_fail("Grenade cycling did not select an owned grenade.")
		return
	var selected_before_throw: String = controller.selected_grenade
	var count_before_throw := controller.get_grenade_count(selected_before_throw)
	if not viewmodel.set_equipment(selected_before_throw):
		_fail("Selected grenade did not load its original first-person model.")
		return
	var throw_release_count := [0]
	viewmodel.equipment_throw_released.connect(controller.throw_selected)
	viewmodel.equipment_throw_released.connect(func() -> void:
		throw_release_count[0] += 1
	)
	if not viewmodel.play_equipment_throw():
		_fail("Original grenade pull-pin animation did not start.")
		return
	await create_timer(1.2).timeout
	if throw_release_count[0] != 1:
		_fail("Original grenade pull-pin animation did not release exactly one throw event.")
		return
	if controller.get_grenade_count(selected_before_throw) != count_before_throw - 1:
		_fail("Throwing a grenade did not consume exactly one item.")
		return
	var thrown := get_root().find_child("CS16_" + selected_before_throw, true, false)
	if thrown == null or not (thrown is RigidBody3D):
		_fail("Throwing did not create a physical grenade projectile.")
		return

	viewmodel.set_weapon(weapon_controller.current_weapon)
	var target_damageable := target.get_node("CS16Damageable") as CS16Damageable
	var health_before := target_damageable.health
	var he := RigidBody3D.new()
	he.set_script(GRENADE_PROJECTILE)
	he.call("configure", "hegrenade", player)
	get_root().add_child(he)
	he.global_position = target.global_position + Vector3.UP * 0.85 + Vector3(0.0, 0.0, 0.1)
	await physics_frame
	he.call("_detonate_he")
	if target_damageable.health >= health_before:
		_fail("HE detonation did not damage a nearby visible player.")
		return
	var flash := RigidBody3D.new()
	flash.set_script(GRENADE_PROJECTILE)
	flash.call("configure", "flashbang", player)
	get_root().add_child(flash)
	flash.global_position = (target.get_node("Camera3D") as Camera3D).global_position + Vector3(0.0, 0.0, -0.5)
	await physics_frame
	flash.call("_detonate_flash")
	if target.get_node_or_null("CS16FlashOverlay") == null:
		_fail("Flashbang did not create a screen flash overlay for a nearby player.")
		return
	flash.queue_free()

	var smoke := RigidBody3D.new()
	smoke.set_script(GRENADE_PROJECTILE)
	smoke.call("configure", "smokegrenade", player)
	get_root().add_child(smoke)
	smoke.global_position = Vector3(0.0, 0.0, -0.5)
	await physics_frame
	smoke.call("_detonate_smoke")
	if get_root().find_child("CS16SmokeCloud", true, false) == null:
		_fail("Smoke grenade did not create its smoke cloud.")
		return
	smoke.queue_free()

	player.queue_free()
	target.queue_free()
	await process_frame
	print("CS16 grenade audit passed: CT purchases, inventory limits, throw/ammo consumption, HE damage, flash overlay and smoke cloud.")
	quit(0)


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
