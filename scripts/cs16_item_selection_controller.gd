extends RefCounted
class_name CS16ItemSelectionController
## Minimal Q state: the selected item, its one toggle target, and one firearm
## fallback retained while temporary equipment is active.

var active_item := ""
var last_item := ""
var active_weapon := ""
var previous_weapon := ""
var round_number := -1

var _current_selection: Callable
var _current_weapon_selection: Callable
var _is_available: Callable


func configure(current_selection: Callable, current_weapon_selection: Callable, is_available: Callable, current_round: int) -> void:
	_current_selection = current_selection
	_current_weapon_selection = current_weapon_selection
	_is_available = is_available
	round_number = current_round
	active_item = _read_current_selection()
	active_weapon = _read_current_weapon()
	last_item = ""
	previous_weapon = ""


## Records an intentional selection, including a grenade or C4. This makes Q
## toggle between the temporary item and the item that was just held.
func commit_selection(_selected_item: String = "") -> void:
	var current := _read_current_selection()
	if current != active_item and not active_item.is_empty() and _item_is_available(active_item):
		last_item = active_item
	active_item = current
	_update_weapon_pair()
	_prune_history()


## Reconcile automatic inventory changes without treating them as a manual
## selection. If temporary equipment disappears, restore the previous firearm
## as Q's target. If another grenade type is auto-selected, keep the firearm
## as the toggle target.
func observe_inventory_change() -> void:
	var current := _read_current_selection()
	if current != active_item:
		if not active_item.is_empty() and _item_is_available(active_item):
			last_item = active_item
		elif _is_temporary_item(active_item):
			if _is_temporary_item(current):
				last_item = active_weapon if _item_is_available(active_weapon) else ""
			else:
				last_item = previous_weapon if _item_is_available(previous_weapon) else ""
		active_item = current
	_update_weapon_pair()
	_prune_history()


func get_last_item() -> String:
	observe_inventory_change()
	return last_item


func reset(current_round: int = -1) -> void:
	round_number = current_round
	active_item = _read_current_selection()
	active_weapon = _read_current_weapon()
	last_item = ""
	previous_weapon = ""


func sync_round(current_round: int) -> bool:
	if round_number == current_round:
		return false
	reset(current_round)
	return true


func _update_weapon_pair() -> void:
	var current_weapon := _read_current_weapon()
	if current_weapon == active_weapon:
		return
	if not active_weapon.is_empty() and _item_is_available(active_weapon):
		previous_weapon = active_weapon
	active_weapon = current_weapon
	if previous_weapon == active_weapon or not _item_is_available(previous_weapon):
		previous_weapon = ""


func _prune_history() -> void:
	if not last_item.is_empty() and (last_item == active_item or not _item_is_available(last_item)):
		last_item = ""
	if not previous_weapon.is_empty() and (previous_weapon == active_weapon or not _item_is_available(previous_weapon)):
		previous_weapon = ""


func _read_current_selection() -> String:
	if not _current_selection.is_valid():
		return ""
	return str(_current_selection.call())


func _read_current_weapon() -> String:
	if not _current_weapon_selection.is_valid():
		return ""
	return str(_current_weapon_selection.call())


func _item_is_available(item_name: String) -> bool:
	if item_name.is_empty() or not _is_available.is_valid():
		return false
	return bool(_is_available.call(item_name))


func _is_temporary_item(item_name: String) -> bool:
	return item_name == "c4" or item_name.begins_with("grenade:")
