extends RefCounted
class_name CS16WeaponRecoil
## Owns GoldSrc-compatible punch angle, rifle kickback and recoil decay.

var player: CharacterBody3D
var camera: Camera3D
var rng: RandomNumberGenerator
var rifle_shots_fired: Dictionary
var rifle_recoil_direction: Dictionary
var unit_scale := 1.0
var recoil_pitch := 0.0
var recoil_yaw_degrees := 0.0


func configure(
	player_node: CharacterBody3D,
	player_camera: Camera3D,
	random_generator: RandomNumberGenerator,
	shots_fired: Dictionary,
	recoil_directions: Dictionary,
	scale_factor: float,
	initial_pitch: float,
	initial_yaw: float
) -> void:
	player = player_node
	camera = player_camera
	rng = random_generator
	rifle_shots_fired = shots_fired
	rifle_recoil_direction = recoil_directions
	unit_scale = scale_factor
	recoil_pitch = initial_pitch
	recoil_yaw_degrees = initial_yaw


func apply_recoil(weapon_name: String, degrees: float, is_burst_round: bool) -> void:
	# ReGameDLL applies KickBack once when FAMAS starts a burst; FireRemaining's
	# two scheduled rounds consume ammo and fire without applying another kick.
	if weapon_name == "famas" and is_burst_round:
		return
	if rifle_shots_fired.has(weapon_name):
		apply_rifle_kickback(weapon_name)
		return
	# GoldSrc applies an unbounded 2-degree vertical punch to USP, AWP and Scout.
	if weapon_name in ["usp", "awp", "scout", "deagle", "m3", "xm1014"]:
		recoil_pitch += deg_to_rad(degrees)
		camera.rotation.x = clampf(float(player.get("pitch")) + recoil_pitch, deg_to_rad(-89.0), deg_to_rad(89.0))


func apply_rifle_kickback(weapon_name: String) -> void:
	var state: Variant = player.get("state")
	var on_floor := bool(state.on_floor) if state != null else false
	var crouched := bool(state.is_crouched) if state != null else false
	var horizontal_speed := Vector2(player.velocity.x, player.velocity.z).length() / unit_scale
	var params: Array[float]

	if weapon_name == "ak47":
		if horizontal_speed > 0.0:
			params = [1.5, 0.45, 0.225, 0.05, 6.5, 2.5, 7.0]
		elif not on_floor:
			params = [2.0, 1.0, 0.5, 0.35, 9.0, 6.0, 5.0]
		elif crouched:
			params = [0.9, 0.35, 0.15, 0.025, 5.5, 1.5, 9.0]
		else:
			params = [1.0, 0.375, 0.175, 0.0375, 5.75, 1.75, 8.0]
	elif weapon_name in ["m4a1", "galil"]:
		if horizontal_speed > 0.0:
			params = [1.0, 0.45, 0.28, 0.045, 3.75, 3.0, 7.0]
		elif not on_floor:
			params = [1.2, 0.5, 0.23, 0.15, 5.5, 3.5, 6.0]
		elif crouched:
			params = [0.6, 0.3, 0.2, 0.0125, 3.25, 2.0, 7.0]
		else:
			params = [0.65, 0.35, 0.25, 0.015, 3.5, 2.25, 7.0]
	elif weapon_name in ["famas", "aug"]:
		if horizontal_speed > 0.0:
			params = [1.0, 0.45, 0.275, 0.05, 4.0, 2.5, 7.0]
		elif not on_floor:
			params = [1.25, 0.45, 0.22, 0.18, 5.5, 4.0, 5.0]
		elif crouched:
			params = [0.575, 0.325, 0.2, 0.011, 3.25, 2.0, 8.0]
		else:
			params = [0.625, 0.375, 0.25, 0.0125, 3.5, 2.25, 8.0]
	elif weapon_name == "sg552":
		if horizontal_speed > 0.0:
			params = [1.0, 0.45, 0.28, 0.04, 4.25, 2.5, 7.0]
		elif not on_floor:
			params = [1.25, 0.45, 0.22, 0.18, 6.0, 4.0, 5.0]
		elif crouched:
			params = [0.6, 0.35, 0.2, 0.0125, 3.7, 2.0, 10.0]
		else:
			params = [0.625, 0.375, 0.25, 0.0125, 4.0, 2.25, 9.0]
	elif weapon_name in ["awp", "scout"]:
		# Both weapons use a boundaryless, vertical 2-degree punch in CS 1.6.
		recoil_pitch += deg_to_rad(2.0)
		camera.rotation.x = clampf(float(player.get("pitch")) + recoil_pitch, deg_to_rad(-89.0), deg_to_rad(89.0))
		return
	elif weapon_name in ["mac10", "tmp", "mp5", "ump45", "p90", "m249"]:
		if horizontal_speed > 0.0:
			params = [0.8, 0.3, 0.2, 0.04, 4.0, 2.0, 7.0]
		elif not on_floor:
			params = [1.0, 0.45, 0.25, 0.08, 5.0, 3.0, 5.0]
		elif crouched:
			params = [0.4, 0.2, 0.15, 0.025, 2.5, 1.5, 8.0]
		else:
			params = [0.5, 0.25, 0.18, 0.03, 3.0, 2.0, 8.0]
	elif weapon_name in ["g3sg1", "sg550"]:
		# ReGameDLL fixes direction to positive and samples independent vertical/lateral kicks.
		var kick_up := rng.randf_range(0.75, 1.75) - rad_to_deg(recoil_pitch) * 0.25
		var kick_lateral := rng.randf_range(-0.75, 0.75)
		recoil_pitch += deg_to_rad(kick_up)
		recoil_yaw_degrees += kick_lateral
		camera.rotation.x = clampf(float(player.get("pitch")) + recoil_pitch, deg_to_rad(-89.0), deg_to_rad(89.0))
		camera.rotation.y = -deg_to_rad(recoil_yaw_degrees)
		return

	# KickBack uses m_iShotsFired directly for every automatic rifle's ramp.
	var shots := int(rifle_shots_fired[weapon_name])
	var kick_up := params[0] if shots == 1 else float(shots) * params[2] + params[0]
	var kick_lateral := params[1] if shots == 1 else float(shots) * params[3] + params[1]
	var up_max := params[4]
	var lateral_max := params[5]
	var direction := int(rifle_recoil_direction[weapon_name])
	if direction == 1:
		recoil_yaw_degrees = minf(recoil_yaw_degrees + kick_lateral, lateral_max)
	else:
		recoil_yaw_degrees = maxf(recoil_yaw_degrees - kick_lateral, -lateral_max)
	if rng.randi_range(0, int(params[6])) == 0:
		direction = 1 - direction
	rifle_recoil_direction[weapon_name] = direction
	recoil_pitch = minf(recoil_pitch + deg_to_rad(kick_up), deg_to_rad(up_max))
	camera.rotation.x = clampf(float(player.get("pitch")) + recoil_pitch, deg_to_rad(-89.0), deg_to_rad(89.0))
	camera.rotation.y = -deg_to_rad(recoil_yaw_degrees)


func reset() -> void:
	recoil_pitch = 0.0
	recoil_yaw_degrees = 0.0
	for weapon_name in rifle_recoil_direction:
		rifle_recoil_direction[weapon_name] = 1


func decay(delta: float) -> void:
	# Valve HLSDK V_DropPunchAngle: decay the punch vector by magnitude,
	# preserving its direction instead of applying weapon-specific linear rates.
	var recoil := Vector2(rad_to_deg(recoil_pitch), recoil_yaw_degrees)
	var length := recoil.length()
	if length <= 0.0:
		return
	length = maxf(length - (10.0 + length * 0.5) * delta, 0.0)
	recoil = recoil.normalized() * length
	recoil_pitch = deg_to_rad(recoil.x)
	recoil_yaw_degrees = recoil.y
