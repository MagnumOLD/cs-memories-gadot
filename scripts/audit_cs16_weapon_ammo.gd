extends SceneTree
## Verifies ammo ownership operations used by the CS16 weapon controller.

const AMMO_SCRIPT := preload("res://scripts/cs16_weapon_ammo.gd")


func _initialize() -> void:
	call_deferred("_run_audit")


func _run_audit() -> void:
	var magazine := {"usp": 12, "m3": 8, "ak47": 30}
	var reserve := {"usp": 24, "m3": 32, "ak47": 90}
	var ammo = AMMO_SCRIPT.new()
	ammo.configure(magazine, reserve)

	if ammo.get_magazine("usp") != 12 or ammo.get_reserve("usp") != 24:
		_fail("Initial magazine/reserve values were not preserved.")
		return
	if not ammo.consume_round("ak47") or magazine["ak47"] != 29:
		_fail("A fired round did not update the shared magazine view.")
		return
	if ammo.consume_round("knife") or magazine["ak47"] != 29:
		_fail("Ammo consumption accepted a missing/empty weapon slot.")
		return
	if ammo.fill_reserve("usp", 100) != 76 or reserve["usp"] != 100:
		_fail("Ammo purchase did not fill reserve to the configured maximum.")
		return
	if ammo.fill_reserve("usp", 100) != 0:
		_fail("Repeated ammo purchase added ammunition beyond the maximum.")
		return
	if not ammo.insert_shell("m3", 8) or magazine["m3"] != 9 or reserve["m3"] != 31:
		_fail("Shotgun shell insertion did not consume exactly one reserve round.")
		return
	if ammo.insert_shell("m3", 9):
		_fail("Shotgun insertion exceeded magazine capacity.")
		return
	if ammo.transfer_to_magazine("ak47", 30) != 1 or magazine["ak47"] != 30 or reserve["ak47"] != 89:
		_fail("Magazine reload transfer produced an incorrect ammo balance.")
		return
	if ammo.transfer_to_magazine("usp", 12) != 0 or magazine["usp"] != 12:
		_fail("Full magazine reload should not transfer ammunition.")
		return

	print("CS16 weapon ammo audit passed: shared compatibility dictionaries, consumption, reserve caps, shotgun insertion and magazine transfer.")
	quit(0)


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
