extends SceneTree
## Exercises Q against the real inventory signals and grenade viewmodel release path.

const PREVIEW_SCENE := preload("res://scenes/de_dust2_preview.tscn")
const MATCH_STATE := preload("res://scripts/cs16_match_state.gd")


func _initialize() -> void:
	call_deferred("_run_audit")


func _run_audit() -> void:
	await process_frame
	var preview := PREVIEW_SCENE.instantiate()
	root.add_child(preview)
	for _frame in range(6):
		await physics_frame

	var state := preview.get_node("CS16MatchState") as CS16MatchState
	var player := preview.get_node("Player") as CharacterBody3D
	var weapons := player.get_node("WeaponController") as CS16WeaponController if player != null else null
	var grenades := player.get_node("GrenadeController") as CS16GrenadeController if player != null else null
	var bomb := preview.get_node("BombController") as CS16BombController
	var inventory := preview.get("weapon_selection_controller") as CS16WeaponSelectionController
	if state == null or player == null or weapons == null or grenades == null or bomb == null or inventory == null:
		_fail("lastinv audit could not initialize the match inventory.")
		return
	if not state.select_team(MATCH_STATE.Team.TERRORISTS) or not state.start_round():
		_fail("Could not start a Terrorist round for lastinv audit.")
		return
	preview.call("_on_team_selected", MATCH_STATE.Team.TERRORISTS)
	if not weapons.owned_weapons.has("ak47"):
		weapons.owned_weapons.append("ak47")
	if not weapons.owned_weapons.has("glock18"):
		weapons.owned_weapons.append("glock18")
	weapons.action_lock_until = 0.0
	weapons.next_fire_time = 0.0
	weapons.reload_finishes_at = -1.0
	if not weapons.switch_weapon("ak47") or not weapons.switch_weapon("glock18"):
		_fail("Could not establish AK-47/Glock pair.")
		return
	if inventory.item_selection_controller.active_item != "glock18" or inventory.item_selection_controller.last_item != "ak47":
		_fail("Manual firearm selection did not create the expected two-item pair.")
		return

	var q_event := InputEventKey.new()
	q_event.physical_keycode = KEY_Q
	q_event.pressed = true
	weapons.reload_finishes_at = weapons._now() + 5.0
	weapons.action_lock_until = weapons.reload_finishes_at
	preview.call("_handle_weapon_selection_key", q_event)
	if weapons.current_weapon != "ak47" or weapons.reload_finishes_at >= 0.0:
		_fail("Q did not switch to the previous firearm while cancelling reload.")
		return
	preview.call("_handle_weapon_selection_key", q_event)
	if weapons.current_weapon != "glock18":
		_fail("Repeated Q did not toggle back to the current firearm.")
		return

	# Two flashbangs: the actual viewmodel animation signal must consume one,
	# keep the second selected, and leave the firearm pair untouched.
	if not grenades.add_grenade("flashbang") or not grenades.add_grenade("flashbang"):
		_fail("Could not add two flashbangs.")
		return
	if not inventory.select_inventory_item("grenade:flashbang"):
		_fail("Could not select the flashbang.")
		return
	if not (await _throw_through_viewmodel(inventory)):
		_fail("The real viewmodel pull-pin/release signal did not throw the first flashbang.")
		return
	if grenades.get_grenade_count("flashbang") != 1 or grenades.selected_grenade != "flashbang":
		_fail("Throwing the first flashbang did not keep the second flashbang selected.")
		return
	if inventory.item_selection_controller.active_item != "glock18" or inventory.item_selection_controller.last_item != "ak47":
		_fail("Partial grenade consumption changed the firearm pair.")
		return
	preview.call("_handle_weapon_selection_key", q_event)
	if weapons.current_weapon != "ak47" or grenades.has_selected_grenade():
		_fail("Q from the remaining flashbang did not select the previous firearm.")
		return
	preview.call("_handle_weapon_selection_key", q_event)
	if weapons.current_weapon != "glock18":
		_fail("Q did not toggle back after leaving the remaining flashbang.")
		return

	# Re-select and throw the final flashbang through the same animation signal.
	if not inventory.select_inventory_item("grenade:flashbang"):
		_fail("Could not reselect the remaining flashbang.")
		return
	if not (await _throw_through_viewmodel(inventory)):
		_fail("The real viewmodel signal did not throw the final flashbang.")
		return
	if grenades.has_selected_grenade() or weapons.current_weapon != "glock18":
		_fail("Using the final flashbang did not automatically restore the held firearm.")
		return
	if inventory.item_selection_controller.active_item != "glock18" or inventory.item_selection_controller.last_item != "ak47":
		_fail("Automatic firearm fallback after the final grenade corrupted Q history.")
		return
	preview.call("_handle_weapon_selection_key", q_event)
	if weapons.current_weapon != "ak47":
		_fail("Q after the final grenade did not select the firearm held before the current one.")
		return
	preview.call("_handle_weapon_selection_key", q_event)
	if weapons.current_weapon != "glock18":
		_fail("Q did not toggle back after the final grenade.")
		return

	# A different final grenade type follows the same automatic-return rule.
	if not grenades.add_grenade("smokegrenade") or not inventory.select_inventory_item("grenade:smokegrenade"):
		_fail("Could not select a smoke grenade.")
		return
	if not (await _throw_through_viewmodel(inventory)):
		_fail("The real viewmodel signal did not throw the smoke grenade.")
		return
	if grenades.has_selected_grenade() or weapons.current_weapon != "glock18":
		_fail("Final smoke grenade did not restore the firearm.")
		return
	if not inventory.switch_to_last_inventory_item() or weapons.current_weapon != "ak47":
		_fail("Q after smoke grenade did not select the previous firearm.")
		return
	if not inventory.switch_to_last_inventory_item() or weapons.current_weapon != "glock18":
		_fail("Q did not toggle back after smoke grenade.")
		return

	# C4 is temporary equipment too: selecting/planting it must not overwrite
	# the previous firearm. Plant completion restores the firearm automatically.
	if not bomb.has_bomb or not inventory.select_inventory_item("c4"):
		_fail("Could not select carried C4.")
		return
	if not inventory.switch_to_last_inventory_item() or weapons.current_weapon != "ak47":
		_fail("Q from C4 did not select the previous firearm.")
		return
	if not inventory.switch_to_last_inventory_item() or weapons.current_weapon != "glock18":
		_fail("Q did not toggle back after leaving C4.")
		return
	if not inventory.select_inventory_item("c4"):
		_fail("Could not reselect C4 before plant completion.")
		return
	bomb.has_bomb = false
	bomb.bomb_selected = false
	bomb._set_state(CS16BombController.BombState.PLANTED)
	if inventory.current_inventory_selection() != "glock18":
		_fail("C4 plant completion did not resolve to the held firearm.")
		return
	if not inventory.switch_to_last_inventory_item() or weapons.current_weapon != "ak47":
		_fail("Q after C4 plant completion did not preserve the previous firearm.")
		return
	if not inventory.switch_to_last_inventory_item() or weapons.current_weapon != "glock18":
		_fail("Q did not toggle back after C4 plant completion.")
		return

	# Dropping the active primary removes it from the pair. A still-owned
	# previous pistol remains a valid Q target after automatic fallback.
	if not weapons.owned_weapons.has("usp"):
		weapons.owned_weapons.append("usp")
	if not inventory.select_inventory_item("ak47"):
		_fail("Could not select AK-47 before dropping it.")
		return
	weapons.action_lock_until = 0.0
	weapons.next_fire_time = 0.0
	weapons.reload_finishes_at = -1.0
	if not weapons._inventory_controller.drop_current_weapon():
		_fail("Could not drop the active AK-47.")
		return
	if weapons.current_weapon != "usp" or weapons.owned_weapons.has("ak47"):
		_fail("Dropping AK-47 did not choose the available USP fallback.")
		return
	if inventory.item_selection_controller.last_item != "glock18":
		_fail("Dropping the active primary discarded the still-available previous firearm.")
		return
	if not inventory.switch_to_last_inventory_item() or weapons.current_weapon != "glock18":
		_fail("Q did not select the previous available firearm after dropping the primary.")
		return
	if not inventory.switch_to_last_inventory_item() or weapons.current_weapon != "usp":
		_fail("Q did not toggle back to the automatic fallback after dropping the primary.")
		return

	# Removed/consumed inventory entries and round transitions cannot remain in Q.
	if not inventory.select_inventory_item("glock18"):
		_fail("Could not restore Glock before the inventory invalidation test.")
		return
	if not weapons.owned_weapons.has("ak47"):
		weapons.owned_weapons.append("ak47")
	if not weapons._inventory_controller.drop_primary_on_death():
		_fail("Could not remove the non-active primary during death-drop testing.")
		return
	if inventory.item_selection_controller.last_item == "ak47":
		_fail("Death-drop left an unavailable primary in Q history.")
		return
	inventory.reset_inventory_history()
	if not inventory.item_selection_controller.last_item.is_empty():
		_fail("Round/player reset retained stale Q history.")
		return

	preview.queue_free()
	await process_frame
	print("CS16 lastinv audit passed: Q toggles only available firearms/knife; grenade stacks, final throws, C4 and drops preserve or prune the pair correctly.")
	quit(0)


func _throw_through_viewmodel(inventory: CS16WeaponSelectionController) -> bool:
	var viewmodel := inventory.get_viewmodel()
	if viewmodel == null or viewmodel.animation_player == null or not viewmodel.play_equipment_throw():
		return false
	# Advance the actual pull-pin animation so AnimationPlayer emits its finished
	# signal; map_preview then receives equipment_throw_released and throws it.
	viewmodel.animation_player.advance(10.0)
	await process_frame
	return true


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
