extends RefCounted
class_name CS16WeaponAmmo
## Owns magazine/reserve mutations while the weapon controller keeps compatibility views.

var magazine: Dictionary = {}
var reserve: Dictionary = {}


func configure(magazine_values: Dictionary, reserve_values: Dictionary) -> void:
	# Keep the original dictionaries as shared compatibility views for existing UI/audits.
	magazine = magazine_values
	reserve = reserve_values


func get_magazine(weapon_name: String) -> int:
	return int(magazine.get(weapon_name, 0))


func get_reserve(weapon_name: String) -> int:
	return int(reserve.get(weapon_name, 0))


func consume_round(weapon_name: String) -> bool:
	var available := get_magazine(weapon_name)
	if available <= 0:
		return false
	magazine[weapon_name] = available - 1
	return true


func fill_reserve(weapon_name: String, maximum: int) -> int:
	var previous := get_reserve(weapon_name)
	reserve[weapon_name] = maxi(previous, maximum)
	return get_reserve(weapon_name) - previous


func insert_shell(weapon_name: String, magazine_capacity: int) -> bool:
	if get_magazine(weapon_name) >= magazine_capacity or get_reserve(weapon_name) <= 0:
		return false
	magazine[weapon_name] = get_magazine(weapon_name) + 1
	reserve[weapon_name] = get_reserve(weapon_name) - 1
	return true


func transfer_to_magazine(weapon_name: String, magazine_capacity: int) -> int:
	var needed := maxi(magazine_capacity - get_magazine(weapon_name), 0)
	var transferred := mini(needed, get_reserve(weapon_name))
	if transferred <= 0:
		return 0
	magazine[weapon_name] = get_magazine(weapon_name) + transferred
	reserve[weapon_name] = get_reserve(weapon_name) - transferred
	return transferred
