extends SceneTree
## Deterministic checks for CS 1.6 hitgroup and armor calculations.

const DAMAGEABLE_SCRIPT := preload("res://scripts/cs16_damageable.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var target := Node.new()
	target.set_script(DAMAGEABLE_SCRIPT)
	target.max_health = 1000.0
	target.health = 1000.0
	target.armor = 100.0
	target.has_helmet = false
	var head_damage := float(target.call("apply_damage", 34.0, Vector3.ZERO, Vector3.FORWARD, null,
			CS16Damageable.HITGROUP_HEAD))
	if not _near(head_damage, 136.0) or not _near(target.health, 864.0) or not _near(target.armor, 100.0):
		_fail("Unhelmeted headshot must deal 4x damage and bypass vest armor.")
		return

	target.health = 1000.0
	target.armor = 100.0
	var chest_damage := float(target.call("apply_damage", 34.0, Vector3.ZERO, Vector3.FORWARD, null,
			CS16Damageable.HITGROUP_CHEST))
	if not _near(chest_damage, 17.0) or not _near(target.armor, 91.5):
		_fail("Kevlar chest damage must split 50/50 and consume 25% of incoming damage as armor.")
		return

	target.health = 1000.0
	target.armor = 100.0
	var arm_damage := float(target.call("apply_damage", 34.0, Vector3.ZERO, Vector3.FORWARD, null,
			CS16Damageable.HITGROUP_LEFT_ARM))
	if not _near(arm_damage, 17.0) or not _near(target.armor, 91.5):
		_fail("Kevlar must protect the arms with the standard 50% damage ratio.")
		return

	target.health = 1000.0
	target.armor = 100.0
	var generic_damage := float(target.call("apply_damage", 34.0, Vector3.ZERO, Vector3.FORWARD, null,
			CS16Damageable.HITGROUP_GENERIC))
	if not _near(generic_damage, 17.0) or not _near(target.armor, 91.5):
		_fail("Generic hitgroup damage must use the original kevlar armor path.")
		return

	target.health = 1000.0
	target.armor = 100.0
	var stomach_damage := float(target.call("apply_damage", 34.0, Vector3.ZERO, Vector3.FORWARD, null,
			CS16Damageable.HITGROUP_STOMACH))
	if not _near(stomach_damage, 21.0) or not _near(target.armor, 89.375):
		_fail("Stomach hitgroup must apply the original 1.25 damage multiplier before armor.")
		return

	target.health = 1000.0
	target.armor = 100.0
	var leg_damage := float(target.call("apply_damage", 34.0, Vector3.ZERO, Vector3.FORWARD, null,
			CS16Damageable.HITGROUP_LEFT_LEG))
	if not _near(leg_damage, 25.0) or not _near(target.armor, 100.0):
		_fail("Leg damage must use 0.75 multiplier and bypass kevlar.")
		return

	target.health = 1000.0
	target.armor = 100.0
	target.has_helmet = true
	var helmet_damage := float(target.call("apply_damage", 34.0, Vector3.ZERO, Vector3.FORWARD, null,
			CS16Damageable.HITGROUP_HEAD))
	if not _near(helmet_damage, 68.0) or not _near(target.armor, 66.0):
		_fail("Helmet headshot must apply 4x head multiplier followed by 50% armor ratio.")
		return

	target.health = 1000.0
	target.armor = 4.0
	var depleted_damage := float(target.call("apply_damage", 34.0, Vector3.ZERO, Vector3.FORWARD, null,
			CS16Damageable.HITGROUP_CHEST))
	if not _near(depleted_damage, 30.0) or not _near(target.armor, 0.0):
		_fail("Insufficient armor must convert remaining armor capacity using ARMOR_BONUS.")
		return

	target.health = 1000.0
	target.armor = 100.0
	target.has_helmet = false
	target.has_shield = false
	target.shield_drawn = false
	var exposed_shield_hit := float(target.call("apply_damage", 34.0, Vector3.ZERO, Vector3.FORWARD, null,
			CS16Damageable.HITGROUP_SHIELD))
	if not _near(exposed_shield_hit, 34.0) or not _near(target.armor, 100.0):
		_fail("Shield hitgroup without an equipped, drawn shield must not absorb damage.")
		return

	target.health = 1000.0
	target.armor = 100.0
	target.has_shield = true
	target.shield_drawn = true
	var blocked_shield_hit := float(target.call("apply_damage", 34.0, Vector3.ZERO, Vector3.FORWARD, null,
			CS16Damageable.HITGROUP_SHIELD))
	if not _near(blocked_shield_hit, 0.0) or not _near(target.health, 1000.0) or not _near(target.armor, 100.0):
		_fail("A drawn CS16 shield must block hits registered on the shield hitgroup.")
		return

	print("CS16 hitgroup and armor audit passed: head, chest, stomach, arms, legs, generic, helmet, depleted armor and shield.")
	target.free()
	quit(0)


func _near(actual: float, expected: float) -> bool:
	return absf(actual - expected) <= 0.001


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
