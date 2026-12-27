extends SceneTree
## Verifies CS16 recoil punch, automatic-rifle kickback and GoldSrc decay.

const RECOIL_SCRIPT := preload("res://scripts/cs16_weapon_recoil.gd")


class ProbeState:
	extends RefCounted
	var on_floor := true
	var is_crouched := false


class ProbePlayer:
	extends CharacterBody3D
	var pitch := 0.0
	var state = ProbeState.new()


func _initialize() -> void:
	call_deferred("_run_audit")


func _run_audit() -> void:
	var player := ProbePlayer.new()
	var camera := Camera3D.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var shots := {"ak47": 1}
	var directions := {"ak47": 1}
	var recoil = RECOIL_SCRIPT.new()
	recoil.configure(player, camera, rng, shots, directions, 0.0254, 0.0, 0.0)

	recoil.apply_recoil("usp", 2.0, false)
	if not is_equal_approx(rad_to_deg(recoil.recoil_pitch), 2.0) or not is_equal_approx(camera.rotation.x, recoil.recoil_pitch):
		_fail("USP vertical punch did not update recoil and camera state.")
		return

	recoil.recoil_pitch = 0.0
	recoil.recoil_yaw_degrees = 0.0
	recoil.apply_recoil("ak47", 2.0, false)
	if not is_equal_approx(rad_to_deg(recoil.recoil_pitch), 1.0) or not is_equal_approx(recoil.recoil_yaw_degrees, 0.375):
		_fail("AK-47 first-shot standing kickback did not match GoldSrc parameters.")
		return
	var before_decay := Vector2(rad_to_deg(recoil.recoil_pitch), recoil.recoil_yaw_degrees).length()
	recoil.decay(0.01)
	var after_decay := Vector2(rad_to_deg(recoil.recoil_pitch), recoil.recoil_yaw_degrees).length()
	if after_decay >= before_decay:
		_fail("GoldSrc punch decay did not reduce recoil magnitude.")
		return
	recoil.reset()
	if not is_zero_approx(recoil.recoil_pitch) or not is_zero_approx(recoil.recoil_yaw_degrees) or int(directions["ak47"]) != 1:
		_fail("Starting a new round did not reset the recoil punch and rifle direction state.")
		return

	player.free()
	camera.free()
	print("CS16 weapon recoil audit passed: USP punch, AK-47 kickback and vector-magnitude decay.")
	quit(0)


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
