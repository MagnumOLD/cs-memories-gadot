extends SceneTree
## Verifies representative CS16 spread values independently from the player controller.

const SPREAD_SCRIPT := preload("res://scripts/cs16_weapon_spread.gd")


func _initialize() -> void:
	call_deferred("_run_audit")


func _run_audit() -> void:
	var spread = SPREAD_SCRIPT.new()
	var weapon_data := {"pellet_spread": 0.0675}
	var m3_spread := spread.calculate("m3", 0.0, true, false, 0.5, false, false, false, weapon_data)
	if not is_equal_approx(m3_spread, 0.0675):
		_fail("Shotgun pellet spread did not use its weapon definition.")
		return

	var ak47_standing := spread.calculate("ak47", 0.0, true, false, 0.5, false, false, false, {})
	var ak47_moving := spread.calculate("ak47", 160.0, true, false, 0.5, false, false, false, {})
	var ak47_airborne := spread.calculate("ak47", 0.0, false, false, 0.5, false, false, false, {})
	if not is_equal_approx(ak47_standing, 0.01375) or not is_equal_approx(ak47_moving, 0.075) or not is_equal_approx(ak47_airborne, 0.24):
		_fail("AK-47 standing, moving or airborne spread diverged from the expected CS16 values.")
		return

	var m4a1_normal := spread.calculate("m4a1", 0.0, true, false, 0.5, false, false, false, {})
	var m4a1_silenced := spread.calculate("m4a1", 0.0, true, false, 0.5, false, true, false, {})
	if not is_equal_approx(m4a1_normal, 0.01) or not is_equal_approx(m4a1_silenced, 0.0125):
		_fail("M4A1 silencer spread modifier was not preserved.")
		return

	var famas_burst := spread.calculate("famas", 0.0, true, false, 0.5, true, false, false, {})
	if not is_equal_approx(famas_burst, 0.01):
		_fail("FAMAS burst-mode spread bonus was not preserved.")
		return

	print("CS16 weapon spread audit passed: shotgun pellets, AK-47 movement states, M4A1 silencer and FAMAS burst.")
	quit(0)


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
