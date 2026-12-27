extends SceneTree
## Verifies every playable weapon's movement cap and scoped speed against the pinned CS16 reference.

const PLAYER_SCENE := preload("res://scenes/player.tscn")
const CONFIG_FACTORY := preload("res://scripts/cs16_movement_config.gd")
const MOVEMENT := preload("res://addons/pmove/movement.gd")
const INPUT_COMMAND := preload("res://addons/pmove/input_command.gd")
const UNIT_SCALE := 0.025

var _audit_failed := false

const EXPECTED_SPEEDS := {
	"usp": 250.0,
	"glock18": 250.0,
	"p228": 250.0,
	"deagle": 250.0,
	"fiveseven": 250.0,
	"elite": 250.0,
	"m3": 230.0,
	"xm1014": 240.0,
	"mac10": 250.0,
	"tmp": 250.0,
	"mp5": 250.0,
	"ump45": 250.0,
	"p90": 245.0,
	"m249": 220.0,
	"ak47": 221.0,
	"m4a1": 230.0,
	"galil": 240.0,
	"famas": 240.0,
	"aug": 240.0,
	"sg552": 235.0,
	"awp": 210.0,
	"scout": 260.0,
	"g3sg1": 210.0,
	"sg550": 210.0,
	"knife": 250.0,
}
const EXPECTED_SCOPED_SPEEDS := {
	"aug": 240.0,
	"sg552": 200.0,
	"awp": 150.0,
	"scout": 220.0,
	"g3sg1": 150.0,
	"sg550": 150.0,
}
const SCOPE_STEPS := {
	"aug": 2,
	"sg552": 2,
	"awp": 3,
	"scout": 3,
	"g3sg1": 3,
	"sg550": 3,
}


func _initialize() -> void:
	call_deferred("_run_audit")


func _run_audit() -> void:
	await process_frame
	var player := PLAYER_SCENE.instantiate() as CharacterBody3D
	if player == null:
		_fail("Could not instantiate the live CS16 player.")
		return
	root.add_child(player)
	for _frame in range(3):
		await process_frame
	player.set_physics_process(false)

	var controller := player.get_node_or_null("WeaponController") as CS16WeaponController
	if controller == null:
		_fail("Live player is missing its CS16 weapon controller.")
		return
	if not controller.set_starting_weapon("usp"):
		_fail("Could not initialize the live player with its original USP starting loadout.")
		return
	controller.owned_weapons.clear()
	for weapon_name in EXPECTED_SPEEDS:
		controller.owned_weapons.append(weapon_name)

	var simulation = MOVEMENT.Simulation.new(CONFIG_FACTORY.create())
	var state = MOVEMENT.MovementState.new()
	var command = INPUT_COMMAND.new()
	state.on_floor = true
	command.move_input = Vector2(1.0, 0.0)

	for weapon in EXPECTED_SPEEDS:
		controller.set("action_lock_until", 0.0)
		controller.set("next_fire_time", 0.0)
		if controller.current_weapon != weapon and not controller.switch_weapon(weapon):
			_fail("Could not equip " + weapon + " for movement-speed verification.")
			return
		controller.set("action_lock_until", 0.0)
		var stats: Dictionary = controller.get_weapon_stats(weapon)
		var expected_speed := float(EXPECTED_SPEEDS[weapon])
		if stats.is_empty() or absf(float(stats.get("max_speed", -1.0)) - expected_speed) > 0.001:
			_fail(weapon + " base maxspeed differs from the pinned CS16 reference.")
			return
		if absf(float(player.game_speed_scale) - expected_speed / 320.0) > 0.0001:
			_fail(weapon + " did not apply its base maxspeed to the live movement controller.")
			return

		state.speed_scale = expected_speed / 320.0
		state.duck_command_active = false
		command.walk = false
		command.move_input = Vector2(1.0, 0.0)
		_check(simulation.get_max_speed(state, command) / UNIT_SCALE, expected_speed, weapon + " run cap")
		_check(simulation.get_wish_speed(state, command) / UNIT_SCALE, expected_speed, weapon + " forward run")
		command.walk = true
		_check(simulation.get_wish_speed(state, command) / UNIT_SCALE, 120.0, weapon + " forward walk")
		command.move_input = Vector2(1.0, 1.0)
		_check(simulation.get_wish_speed(state, command) / UNIT_SCALE, 120.0, weapon + " diagonal walk")
		command.walk = false
		state.duck_command_active = true
		command.move_input = Vector2(1.0, 0.0)
		_check(simulation.get_wish_speed(state, command) / UNIT_SCALE, 133.2, weapon + " crouched run")
		command.walk = true
		_check(simulation.get_wish_speed(state, command) / UNIT_SCALE, 39.96, weapon + " crouched walk")
		state.duck_command_active = false
		command.walk = false

		if EXPECTED_SCOPED_SPEEDS.has(weapon):
			controller.set("next_fire_time", 0.0)
			if not controller.try_secondary():
				_fail(weapon + " refused its first scope level.")
				return
			var expected_scoped_speed := float(EXPECTED_SCOPED_SPEEDS[weapon])
			if absf(float(player.game_speed_scale) - expected_scoped_speed / 320.0) > 0.0001:
				_fail(weapon + " scoped maxspeed differs from the pinned CS16 reference.")
				return
			for _step in range(1, int(SCOPE_STEPS[weapon])):
				controller.set("action_lock_until", 0.0)
				controller.set("next_fire_time", 0.0)
				if not controller.try_secondary():
					_fail(weapon + " scope level transition was rejected.")
					return
			if absf(float(player.game_speed_scale) - expected_speed / 320.0) > 0.0001:
				_fail(weapon + " base movement speed was not restored after leaving the scope.")
				return

	if _audit_failed:
		player.queue_free()
		await process_frame
		quit(1)
		return
	print("CS16 weapon movement audit passed: all 24 firearms plus knife, base speeds, scoped speeds, run/walk/diagonal/crouch command caps.")
	player.queue_free()
	await process_frame
	quit(0)


func _check(actual: float, expected: float, label: String) -> void:
	if absf(actual - expected) > 0.05:
		_audit_failed = true
		push_error("%s: expected %.4f, got %.4f" % [label, expected, actual])


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
