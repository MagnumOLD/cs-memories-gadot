extends SceneTree
## Verifies GoldSrc lastinv history across weapons, grenades and C4, including reload interruption.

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
	var weapons := player.get_node("WeaponController") as CS16WeaponController
	var grenades := player.get_node("GrenadeController") as CS16GrenadeController
	var bomb := preview.get_node("BombController") as CS16BombController
	var inventory := preview.get("weapon_selection_controller") as CS16WeaponSelectionController
	if state == null or player == null or weapons == null or grenades == null or bomb == null or inventory == null:
		_fail("lastinv audit could not initialize the match inventory.")
		return
	if not state.select_team(MATCH_STATE.Team.TERRORISTS) or not state.start_round():
		_fail("Could not start a Terrorist round for lastinv audit.")
		return
	preview.call("_on_team_selected", MATCH_STATE.Team.TERRORISTS)
	var preview_camera := preview.get("preview_camera") as Camera3D
	var player_visual := player.get_node_or_null("CharacterVisual") as CS16PlayerVisual
	if preview_camera == null or (preview_camera.cull_mask & 8) == 0:
		_fail("The free inspection camera cannot render the local classic player model layer.")
		return
	if player_visual == null or not player_visual.animation_ready:
		_fail("The local classic player model is not initialized for the inspection camera.")
		return
	weapons.action_lock_until = 0.0
	weapons.next_fire_time = 0.0
	if not weapons.owned_weapons.has("ak47"):
		weapons.owned_weapons.append("ak47")
	if not weapons.switch_weapon("ak47") or not weapons.switch_weapon("glock18"):
		_fail("Could not establish two firearm selections for lastinv history.")
		return
	weapons.reload_finishes_at = weapons._now() + 5.0
	weapons.action_lock_until = weapons.reload_finishes_at
	var q_event := InputEventKey.new()
	q_event.physical_keycode = KEY_Q
	q_event.pressed = true
	preview.call("_handle_weapon_selection_key", q_event)
	if weapons.current_weapon != "ak47" or weapons.reload_finishes_at >= 0.0:
		_fail("Q did not switch to the last firearm while cancelling the current reload.")
		return
	preview.call("_handle_weapon_selection_key", q_event)
	if weapons.current_weapon != "glock18":
		_fail("Repeated Q did not toggle back to the firearm selected before lastinv.")
		return

	if not grenades.add_grenade("hegrenade"):
		_fail("Could not add a grenade for lastinv testing.")
		return
	if not inventory.select_inventory_item("grenade:hegrenade"):
		_fail("Could not select the grenade for lastinv testing.")
		return
	preview.call("_handle_weapon_selection_key", q_event)
	if weapons.current_weapon != "glock18" or grenades.has_selected_grenade():
		_fail("Q did not return from a selected grenade to the last firearm.")
		return
	preview.call("_handle_weapon_selection_key", q_event)
	if not grenades.has_selected_grenade() or inventory.current_inventory_selection() != "grenade:hegrenade":
		_fail("Q did not toggle back to the still-owned grenade.")
		return

	# Throwing the final grenade automatically restores the firearm without a
	# normal SelectItem call. lastinv must not retain that same firearm as target.
	preview.call("_on_equipment_throw_released")
	if grenades.has_selected_grenade() or weapons.current_weapon != "glock18":
		_fail("Throwing the final grenade did not restore the previously active firearm.")
		return
	if inventory.item_selection_controller.last_item == "glock18":
		_fail("lastinv retained the active firearm after the automatic grenade fallback.")
		return
	if inventory.switch_to_last_inventory_item() or weapons.current_weapon != "glock18":
		_fail("Q attempted to reselect the firearm already held after the final grenade was thrown.")
		return

	# Direct grenade consumption must reconcile selection even without the animation callback.
	if not grenades.add_grenade("flashbang") or not grenades.add_grenade("flashbang") or not grenades.add_grenade("smokegrenade"):
		_fail("Could not prepare multiple grenade types for automatic fallback testing.")
		return
	if not inventory.select_inventory_item("grenade:flashbang"):
		_fail("Could not select the flashbang for direct-throw testing.")
		return
	if not grenades.throw_selected() or grenades.selected_grenade != "flashbang":
		_fail("First flashbang throw did not preserve the remaining flashbang.")
		return
	if inventory.item_selection_controller.active_item != "grenade:flashbang" or inventory.item_selection_controller.last_item != "glock18":
		_fail("Partial grenade consumption corrupted the active/last item pair.")
		return
	if not grenades.throw_selected() or grenades.selected_grenade != "smokegrenade":
		_fail("Final flashbang throw did not auto-select the remaining smoke grenade.")
		return
	if inventory.item_selection_controller.active_item != "grenade:smokegrenade" or inventory.item_selection_controller.last_item != "glock18":
		_fail("Automatic grenade type fallback corrupted the active/last item pair.")
		return
	if not inventory.switch_to_last_inventory_item() or weapons.current_weapon != "glock18":
		_fail("Q did not return to the firearm after automatic grenade type fallback.")
		return
	if not inventory.switch_to_last_inventory_item() or inventory.current_inventory_selection() != "grenade:smokegrenade":
		_fail("Q did not toggle back to the still-owned smoke grenade.")
		return
	if not grenades.throw_selected() or grenades.has_selected_grenade():
		_fail("Direct final smoke grenade throw did not clear the selected grenade.")
		return
	if inventory.item_selection_controller.last_item == "glock18" or inventory.switch_to_last_inventory_item():
		_fail("Q retained the already-held firearm after the final direct grenade throw.")
		return

	# Repeatedly toggle two firearms to catch stale or self-referential history.
	for _cycle in range(40):
		if not inventory.select_inventory_item("ak47"):
			_fail("Repeated lastinv setup could not select the AK-47.")
			return
		if not inventory.switch_to_last_inventory_item() or weapons.current_weapon != "glock18":
			_fail("Q failed to return to the Glock during repeated toggle testing.")
			return
		if not inventory.switch_to_last_inventory_item() or weapons.current_weapon != "ak47":
			_fail("Q failed to toggle back to the AK-47 during repeated toggle testing.")
			return

	# Ensure the dropped primary has a valid secondary fallback.
	if not weapons.owned_weapons.has("usp"):
		weapons.owned_weapons.append("usp")
	weapons.action_lock_until = 0.0
	weapons.next_fire_time = 0.0
	weapons.reload_finishes_at = -1.0
	if not weapons._inventory_controller.drop_current_weapon():
		_fail("Could not drop the active AK-47 for lastinv testing.")
		return
	if weapons.current_weapon != "usp" or weapons.owned_weapons.has("ak47") or inventory.item_selection_controller.active_item != "usp":
		_fail("Dropping the active AK-47 did not atomically select USP and update active item state.")
		return
	if inventory.item_selection_controller.last_item == "ak47":
		_fail("lastinv retained the dropped AK-47 as a target.")
		return
	if not inventory.switch_to_last_inventory_item() or weapons.current_weapon != "glock18":
		_fail("Q did not continue to the valid previous firearm after dropping the AK-47.")
		return
	if not inventory.switch_to_last_inventory_item() or weapons.current_weapon != "usp":
		_fail("Q did not toggle back to the fallback firearm after the drop.")
		return

	# Removing a non-active primary during death must also invalidate lastinv.
	weapons.owned_weapons.append("ak47")
	if not inventory.select_inventory_item("ak47") or not inventory.select_inventory_item("glock18"):
		_fail("Could not establish a non-active primary for death-drop testing.")
		return
	if not weapons._inventory_controller.drop_primary_on_death():
		_fail("Could not drop the non-active primary during death-drop testing.")
		return
	if inventory.item_selection_controller.last_item == "ak47" or inventory.switch_to_last_inventory_item():
		_fail("Death-drop left an unavailable primary weapon in lastinv history.")
		return

	if not inventory.select_inventory_item("glock18"):
		_fail("Could not restore the Glock before the C4 lastinv test.")
		return
	if not bomb.has_bomb or not inventory.select_inventory_item("c4"):
		_fail("Could not select the carried C4 for lastinv testing.")
		return
	bomb._set_state(CS16BombController.BombState.PLANTING)
	if inventory.current_inventory_selection() != "c4" or inventory.item_selection_controller.last_item != "glock18":
		_fail("C4 planting state incorrectly discarded the active item history.")
		return
	bomb._set_state(CS16BombController.BombState.CARRIED)
	preview.call("_handle_weapon_selection_key", q_event)
	if bomb.has_selected_bomb() or inventory.current_inventory_selection() != "glock18":
		_fail("Q did not switch from C4 to the last firearm.")
		return
	preview.call("_handle_weapon_selection_key", q_event)
	if not bomb.has_selected_bomb() or inventory.current_inventory_selection() != "c4":
		_fail("Q did not toggle back to the carried C4.")
		return

	# Dropping selected C4 invalidates it and reconciles lastinv immediately.
	if not bomb.drop_carried_bomb():
		_fail("Could not drop the selected C4 for lastinv testing.")
		return
	if inventory.current_inventory_selection() != "glock18" or inventory.item_selection_controller.active_item != "glock18" or not inventory.item_selection_controller.last_item.is_empty():
		_fail("Dropping selected C4 did not reconcile active/last inventory state.")
		return
	if inventory.switch_to_last_inventory_item() or weapons.current_weapon != "glock18":
		_fail("Q attempted to reselect dropped C4.")
		return
	if not bomb.assign_bomb(player) or not inventory.select_inventory_item("c4"):
		_fail("Could not restore and select C4 before plant-completion testing.")
		return
	# Plant completion removes carried C4 and automatically restores the firearm.
	bomb.has_bomb = false
	bomb.bomb_selected = false
	bomb._set_state(CS16BombController.BombState.PLANTED)
	if inventory.current_inventory_selection() != "glock18":
		_fail("C4 completion did not resolve the active inventory to the firearm.")
		return
	if inventory.item_selection_controller.last_item == "glock18":
		_fail("lastinv retained the active firearm after C4 completion.")
		return
	if inventory.switch_to_last_inventory_item() or weapons.current_weapon != "glock18":
		_fail("Q attempted to reselect the firearm already held after C4 completion.")
		return

	# A round transition invalidates any remaining two-item history.
	inventory.item_selection_controller.last_item = "glock18"
	inventory.item_selection_controller.round_number = state.round_number
	state.round_number += 1
	if inventory.switch_to_last_inventory_item() or not inventory.item_selection_controller.last_item.is_empty():
		_fail("Q retained stale lastinv history across a round transition.")
		return

	# Death/team/respawn reset must discard even otherwise valid old history.
	inventory.item_selection_controller.last_item = "knife"
	inventory.reset_inventory_history()
	if not inventory.item_selection_controller.last_item.is_empty() or inventory.item_selection_controller.active_item != inventory.current_inventory_selection():
		_fail("Player reset retained stale lastinv history or active-item state.")
		return

	preview.queue_free()
	await process_frame
	print("CS16 lastinv audit passed: Q toggles firearms, grenades and C4, reconciles drops and automatic fallbacks, and interrupts reloads.")
	quit(0)


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
