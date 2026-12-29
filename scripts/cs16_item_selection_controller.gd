extends RefCounted
class_name CS16ItemSelectionController
## Keeps only the current firearm and the previous available firearm for Q.
## Grenades and C4 are temporary selections and never enter this pair.

var active_item := ""
var last_item := ""
var round_number := -1

var _current_weapon_selection: Callable
var _is_available: Callable


func configure(current_weapon_selection: Callable, is_available: Callable, current_round: int) -> void:
	_current_weapon_selection = current_weapon_selection
	_is_available = is_available
	round_number = current_round
	active_item = _read_current_weapon()
	last_item = ""


## Call only after a deliberate firearm/knife selection.
func commit_selection(_selected_item: String = "") -> void:
	var current := _read_current_weapon()
	if current == active_item:
		_prune_history(current)
		return
	if not active_item.is_empty() and _item_is_available(active_item):
		last_item = active_item
	active_item = current
	_prune_history(current)


## Inventory changes may invalidate either side of the pair. If the active
## weapon disappeared, adopt the automatic fallback without recording it.
func observe_inventory_change() -> void:
	var current := _read_current_weapon()
	if current != active_item:
		if not active_item.is_empty() and _item_is_available(active_item):
			last_item = active_item
		active_item = current
	_prune_history(current)


func get_last_item() -> String:
	observe_inventory_change()
	return last_item


func reset(current_round: int = -1) -> void:
	round_number = current_round
	active_item = _read_current_weapon()
	last_item = ""


func sync_round(current_round: int) -> bool:
	if round_number == current_round:
		return false
	reset(current_round)
	return true


func _prune_history(current: String) -> void:
	if not last_item.is_empty() and (last_item == current or not _item_is_available(last_item)):
		last_item = ""
	active_item = current


func _read_current_weapon() -> String:
	if not _current_weapon_selection.is_valid():
		return ""
	return str(_current_weapon_selection.call())


func _item_is_available(item_name: String) -> bool:
	if item_name.is_empty() or not _is_available.is_valid():
		return false
	return bool(_is_available.call(item_name))
