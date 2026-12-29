extends Node
class_name CS16WeaponSelectionController
## Owns GoldSrc inventory-slot selection and primary-attack dispatch.

const MATCH_STATE_SCRIPT := preload("res://scripts/cs16_match_state.gd")
const ITEM_SELECTION_SCRIPT := preload("res://scripts/cs16_item_selection_controller.gd")
var weapon_controller: CS16WeaponController
var grenade_controller: CS16GrenadeController
var bomb_controller: CS16BombController
var match_state: CS16MatchState
var buy_menu: CS16BuyMenu
var main_menu: CS16MainMenu
var player: CharacterBody3D
var player_camera: Camera3D
var weapon_selection_slot := 0
var weapon_selection_candidates: Array[String] = []
var weapon_selection_index := 0
var weapon_selection_hide_at := -1.0
var item_selection_controller: CS16ItemSelectionController
var _selection_change_in_progress := false

func configure(weapons: CS16WeaponController, grenades: CS16GrenadeController, bomb: CS16BombController, state: CS16MatchState, menu: CS16BuyMenu, settings: CS16MainMenu, controlled_player: CharacterBody3D, controlled_camera: Camera3D) -> void:
	weapon_controller = weapons
	grenade_controller = grenades
	bomb_controller = bomb
	match_state = state
	buy_menu = menu
	main_menu = settings
	player = controlled_player
	player_camera = controlled_camera
	item_selection_controller = ITEM_SELECTION_SCRIPT.new() as CS16ItemSelectionController
	item_selection_controller.configure(Callable(self, "_current_weapon_selection"), Callable(self, "_is_inventory_item_available"), state.round_number if state != null else -1)
	if weapon_controller != null:
		var callback := Callable(self, "_on_weapon_changed")
		if not weapon_controller.weapon_changed.is_connected(callback):
			weapon_controller.weapon_changed.connect(callback)
		var inventory_callback := Callable(self, "_on_weapon_inventory_changed")
		if not weapon_controller.inventory_changed.is_connected(inventory_callback):
			weapon_controller.inventory_changed.connect(inventory_callback)
	if grenade_controller != null:
		var grenade_callback := Callable(self, "_on_grenade_selection_changed")
		if not grenade_controller.selected_grenade_changed.is_connected(grenade_callback):
			grenade_controller.selected_grenade_changed.connect(grenade_callback)
		var grenade_inventory_callback := Callable(self, "_on_grenade_inventory_changed")
		if not grenade_controller.inventory_changed.is_connected(grenade_inventory_callback):
			grenade_controller.inventory_changed.connect(grenade_inventory_callback)
	if bomb_controller != null:
		var bomb_callback := Callable(self, "_on_bomb_state_changed")
		if not bomb_controller.bomb_state_changed.is_connected(bomb_callback):
			bomb_controller.bomb_state_changed.connect(bomb_callback)

func get_inventory_selection_candidates() -> Array[String]:
	var candidates: Array[String] = []
	if weapon_controller != null:
		for weapon_name in CS16WeaponController.PRIMARY_WEAPONS:
			if weapon_controller.owned_weapons.has(weapon_name):
				candidates.append(weapon_name)
		for weapon_name in CS16WeaponController.PISTOL_WEAPONS:
			if weapon_controller.owned_weapons.has(weapon_name):
				candidates.append(weapon_name)
		candidates.append("knife")
	if grenade_controller != null:
		for grenade_name in CS16GrenadeController.GRENADE_ORDER:
			if grenade_controller.get_grenade_count(grenade_name) > 0:
				candidates.append("grenade:" + grenade_name)
	if bomb_controller != null and bomb_controller.has_bomb:
		candidates.append("c4")
	return candidates

func current_inventory_selection() -> String:
	if bomb_controller != null and bomb_controller.has_bomb and bomb_controller.bomb_selected and bomb_controller.bomb_state in [CS16BombController.BombState.CARRIED, CS16BombController.BombState.PLANTING]:
		return "c4"
	if grenade_controller != null and grenade_controller.has_selected_grenade():
		return "grenade:" + grenade_controller.selected_grenade
	return weapon_controller.current_weapon if weapon_controller != null else ""

func _current_weapon_selection() -> String:
	return weapon_controller.current_weapon if weapon_controller != null else ""


func show_weapon_selection(slot: int, candidates: Array[String], selected_index: int) -> void:
	weapon_selection_slot = slot
	weapon_selection_candidates = candidates.duplicate()
	weapon_selection_index = clampi(selected_index, 0, maxi(candidates.size() - 1, 0))
	if buy_menu != null:
		buy_menu.show_weapon_selection(slot, weapon_selection_candidates, weapon_selection_index)

func hide_weapon_selection() -> void:
	weapon_selection_hide_at = -1.0
	weapon_selection_slot = 0
	weapon_selection_candidates.clear()
	weapon_selection_index = 0
	if buy_menu != null:
		buy_menu.hide_weapon_selection()

func open_weapon_slot(slot: int) -> bool:
	var candidates: Array[String] = []
	if slot == 1 and weapon_controller != null:
		for name in CS16WeaponController.PRIMARY_WEAPONS:
			if weapon_controller.owned_weapons.has(name): candidates.append(name)
	elif slot == 2 and weapon_controller != null:
		for name in CS16WeaponController.PISTOL_WEAPONS:
			if weapon_controller.owned_weapons.has(name): candidates.append(name)
	elif slot == 3:
		candidates.append("knife")
	elif slot == 4 and grenade_controller != null:
		for name in CS16GrenadeController.GRENADE_ORDER:
			if grenade_controller.get_grenade_count(name) > 0: candidates.append("grenade:" + name)
	elif slot == 5 and bomb_controller != null and bomb_controller.has_bomb:
		candidates.append("c4")
	if candidates.is_empty():
		hide_weapon_selection()
		return true
	var current_index := candidates.find(current_inventory_selection())
	if current_index < 0: current_index = 0
	if main_menu != null and main_menu.weapon_switch_mode > 0 and candidates.size() == 1:
		select_inventory_item(candidates[current_index])
		hide_weapon_selection()
	else:
		show_weapon_selection(slot, candidates, current_index)
	return true

func select_inventory_item(item_name: String) -> bool:
	_sync_inventory_history_round()
	var previous_selection := current_inventory_selection()
	if item_name != previous_selection and not _can_holster_current_item():
		return false
	if not _is_inventory_item_available(item_name):
		return false
	var viewmodel := get_viewmodel()
	if item_name == "c4":
		_selection_change_in_progress = true
		if grenade_controller != null: grenade_controller.clear_selection()
		var selected := bomb_controller != null and bomb_controller.select_bomb()
		_selection_change_in_progress = false
		if selected:
			if viewmodel != null: viewmodel.set_equipment("c4")
			_record_inventory_selection(previous_selection, item_name)
		return selected
	if item_name.begins_with("grenade:"):
		_selection_change_in_progress = true
		if bomb_controller != null: bomb_controller.clear_selection()
		var grenade_type := item_name.trim_prefix("grenade:")
		var selected := grenade_controller != null and grenade_controller.select_grenade(grenade_type)
		_selection_change_in_progress = false
		if selected:
			if viewmodel != null: viewmodel.set_equipment(grenade_type)
			_record_inventory_selection(previous_selection, item_name)
		return selected
	if weapon_controller == null: return false
	_selection_change_in_progress = true
	clear_special_item_selection()
	var selected := false
	if item_name == "knife" and weapon_controller.current_weapon == "knife":
		if viewmodel != null and not viewmodel.equipment_name.is_empty(): viewmodel.set_weapon("knife")
		selected = true
	else:
		# Selecting the already-held gun after a grenade must still clear the
		# equipment viewmodel even though weapon_controller.switch_weapon rejects redundant switches.
		selected = item_name == weapon_controller.current_weapon or weapon_controller.switch_weapon(item_name)
	_selection_change_in_progress = false
	if selected and viewmodel != null and not viewmodel.equipment_name.is_empty():
		viewmodel.set_weapon(weapon_controller.current_weapon)
	if selected:
		_record_inventory_selection(previous_selection, item_name)
	return selected


func cycle_grenade_selection() -> bool:
	_sync_inventory_history_round()
	var previous_selection := current_inventory_selection()
	_selection_change_in_progress = true
	if bomb_controller != null:
		bomb_controller.clear_selection()
	var cycled := grenade_controller != null and grenade_controller.cycle_grenade()
	_selection_change_in_progress = false
	if not cycled:
		_reconcile_inventory_history()
		return false
	var selected_grenade := grenade_controller.selected_grenade
	var viewmodel := get_viewmodel()
	if viewmodel != null:
		viewmodel.set_equipment(selected_grenade)
	_record_inventory_selection(previous_selection, "grenade:" + selected_grenade)
	return true


func switch_to_last_inventory_item() -> bool:
	_sync_inventory_history_round()
	var target := item_selection_controller.get_last_item()
	if target.is_empty() or target == current_inventory_selection():
		return false
	if not _can_holster_current_item():
		return false
	if not _is_inventory_item_available(target):
		item_selection_controller.last_item = ""
		return false
	return select_inventory_item(target)


func reset_inventory_history() -> void:
	if item_selection_controller != null:
		item_selection_controller.reset(match_state.round_number if match_state != null else -1)


func _sync_inventory_history_round() -> bool:
	if item_selection_controller == null or match_state == null:
		return false
	return item_selection_controller.sync_round(match_state.round_number)


func _on_weapon_changed(_weapon_name: String) -> void:
	if _selection_change_in_progress:
		return
	_sync_inventory_history_round()
	_selection_change_in_progress = true
	if grenade_controller != null:
		grenade_controller.clear_selection()
	if bomb_controller != null:
		bomb_controller.clear_selection()
	_selection_change_in_progress = false
	var current_selection := current_inventory_selection()
	var viewmodel := get_viewmodel()
	if viewmodel != null and not viewmodel.equipment_name.is_empty():
		viewmodel.set_weapon(current_selection)
	_reconcile_inventory_history()


func _on_weapon_inventory_changed() -> void:
	_reconcile_inventory_history()


func _on_grenade_selection_changed(_grenade_type: String) -> void:
	if _selection_change_in_progress:
		return
	_reconcile_inventory_history()


func _on_grenade_inventory_changed(_grenade_type: String, _count: int) -> void:
	if _selection_change_in_progress:
		return
	_reconcile_inventory_history()


func _on_bomb_state_changed(_state: int) -> void:
	if _selection_change_in_progress:
		return
	_reconcile_inventory_history()


func _reconcile_inventory_history() -> void:
	if item_selection_controller == null:
		return
	if _sync_inventory_history_round():
		return
	item_selection_controller.observe_inventory_change()


func _can_holster_current_item() -> bool:
	if bomb_controller != null and bomb_controller.bomb_state in [CS16BombController.BombState.PLANTING, CS16BombController.BombState.DEFUSING]:
		return false
	var viewmodel := get_viewmodel()
	return viewmodel == null or viewmodel.can_holster()


func _is_inventory_item_available(item_name: String) -> bool:
	if item_name == "c4":
		return bomb_controller != null and bomb_controller.has_bomb
	if item_name.begins_with("grenade:"):
		return grenade_controller != null and grenade_controller.get_grenade_count(item_name.trim_prefix("grenade:")) > 0
	if item_name == "knife":
		return weapon_controller != null
	return weapon_controller != null and weapon_controller.owned_weapons.has(item_name)


func _record_inventory_selection(_previous_selection: String, selected_item: String) -> void:
	# Grenades and C4 are temporary equipment. Q remembers firearms/knife only.
	if item_selection_controller == null or selected_item == "c4" or selected_item.begins_with("grenade:"):
		return
	item_selection_controller.commit_selection(selected_item)

func confirm_weapon_selection() -> bool:
	if weapon_selection_candidates.is_empty():
		hide_weapon_selection()
		return false
	var changed := select_inventory_item(weapon_selection_candidates[weapon_selection_index])
	hide_weapon_selection()
	return changed

func cycle_weapon_selection(direction: int) -> bool:
	if direction == 0: return false
	if weapon_selection_candidates.is_empty():
		var candidates := get_inventory_selection_candidates()
		if candidates.size() < 2: return false
		var current_index := candidates.find(current_inventory_selection())
		if current_index < 0: current_index = 0
		weapon_selection_index = posmod(current_index + signi(direction), candidates.size())
		show_weapon_selection(0, candidates, weapon_selection_index)
		return true
	weapon_selection_index = posmod(weapon_selection_index + signi(direction), weapon_selection_candidates.size())
	if buy_menu != null:
		buy_menu.show_weapon_selection(weapon_selection_slot, weapon_selection_candidates, weapon_selection_index)
	return true

func cycle_inventory_selection(direction: int) -> bool:
	var candidates := get_inventory_selection_candidates()
	if candidates.size() < 2: return false
	var current_index := candidates.find(current_inventory_selection())
	if current_index < 0: current_index = 0
	var next_index := posmod(current_index + signi(direction), candidates.size())
	show_weapon_selection(0, candidates, next_index)
	var selected := select_inventory_item(candidates[next_index])
	weapon_selection_hide_at = _now_seconds() + 0.65
	return selected

func handle_weapon_selection_key(event: InputEventKey) -> bool:
	if match_state == null or match_state.team not in [MATCH_STATE_SCRIPT.Team.TERRORISTS, MATCH_STATE_SCRIPT.Team.COUNTER_TERRORISTS] or not is_player_alive():
		return false
	if buy_menu != null and (buy_menu.visible_menu or buy_menu.team_panel.visible or buy_menu.model_panel.visible):
		return false
	var key_code := event_keycode(event)
	var slot := 0
	if is_action_pressed(event, "cs_slot1", KEY_1): slot = 1
	elif is_action_pressed(event, "cs_slot2", KEY_2): slot = 2
	elif is_action_pressed(event, "cs_slot3", KEY_3): slot = 3
	elif is_action_pressed(event, "cs_slot4", KEY_4): slot = 4
	elif is_action_pressed(event, "cs_slot5", KEY_5): slot = 5
	if slot != 0:
		if weapon_selection_slot == slot and not weapon_selection_candidates.is_empty():
			cycle_weapon_selection(1)
		else:
			open_weapon_slot(slot)
		return true
	if not weapon_selection_candidates.is_empty():
		if key_code in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
			confirm_weapon_selection()
			return true
		if key_code == KEY_UP:
			cycle_weapon_selection(-1)
			return true
		if key_code == KEY_DOWN:
			cycle_weapon_selection(1)
			return true
		if key_code >= KEY_1 and key_code <= KEY_9:
			var index := key_code - KEY_1
			if index < weapon_selection_candidates.size():
				weapon_selection_index = index
				confirm_weapon_selection()
			return true
	if is_action_pressed(event, "cs_lastinv", KEY_Q):
		hide_weapon_selection()
		switch_to_last_inventory_item()
		return true
	return false

func handle_primary_attack() -> void:
	if not weapon_selection_candidates.is_empty():
		confirm_weapon_selection()
		return
	if bomb_controller != null and bomb_controller.has_selected_bomb():
		if not bomb_controller.begin_plant():
			print("C4 can only be planted at bombsite A or B.")
		else:
			var viewmodel := get_viewmodel()
			if viewmodel != null: viewmodel.play_equipment_plant()
	elif grenade_controller != null and grenade_controller.has_selected_grenade():
		var viewmodel := get_viewmodel()
		if viewmodel == null or not viewmodel.play_equipment_throw():
			if grenade_controller.throw_selected() and viewmodel != null:
				if grenade_controller.has_selected_grenade():
					viewmodel.set_equipment(grenade_controller.selected_grenade)
				else:
					viewmodel.set_weapon(weapon_controller.current_weapon if weapon_controller != null else "knife")
	elif weapon_controller != null:
		weapon_controller.set_primary_attack_held(true)
		weapon_controller.try_fire()

func clear_special_item_selection() -> void:
	if grenade_controller != null: grenade_controller.clear_selection()
	if bomb_controller != null: bomb_controller.clear_selection()

func get_viewmodel() -> CS16ViewModel:
	return player_camera.get_node_or_null("ViewModel") as CS16ViewModel if player_camera != null else null

func is_player_alive() -> bool:
	if player == null or not is_instance_valid(player): return false
	var damageable := player.get_node_or_null("CS16Damageable") as CS16Damageable
	return damageable != null and damageable.is_alive

func event_keycode(event: InputEvent) -> int:
	if not (event is InputEventKey): return KEY_NONE
	var key := event as InputEventKey
	return int(key.physical_keycode if key.physical_keycode != 0 else key.keycode)

func _matches_bound_key(event: InputEventKey, action: StringName) -> bool:
	if not InputMap.has_action(action): return false
	for binding in InputMap.action_get_events(action):
		if binding is InputEventKey:
			var key := binding as InputEventKey
			if key.physical_keycode != 0 and event.physical_keycode == key.physical_keycode: return true
			if key.keycode != 0 and event.keycode == key.keycode: return true
	return false

func is_action_pressed(event: InputEvent, action: StringName, default_keycode: int) -> bool:
	if not (event is InputEventKey): return false
	var key := event as InputEventKey
	if not key.pressed or key.echo: return false
	if InputMap.has_action(action):
		return key.is_action_pressed(action) or _matches_bound_key(key, action)
	return event_keycode(key) == default_keycode

func _process(_delta: float) -> void:
	if weapon_selection_hide_at >= 0.0 and _now_seconds() >= weapon_selection_hide_at:
		hide_weapon_selection()

func _now_seconds() -> float:
	return float(Time.get_ticks_msec()) / 1000.0
