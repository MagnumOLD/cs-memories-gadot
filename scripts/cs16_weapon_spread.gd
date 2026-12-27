extends RefCounted
class_name CS16WeaponSpread
## Stateless GoldSrc-compatible spread calculation and random direction sampling.

func calculate(
	weapon_name: String,
	horizontal_speed: float,
	on_floor: bool,
	crouched: bool,
	accuracy: float,
	burst_mode: bool,
	silenced: bool,
	scope_enabled: bool,
	weapon_data: Dictionary
) -> float:
	var airborne := not on_floor
	var moving := horizontal_speed > 140.0

	if weapon_name in ["m3", "xm1014"]:
		return float(weapon_data.pellet_spread)
	if weapon_name in ["p228", "deagle", "fiveseven", "elite"]:
		var pistol_air := 1.5 if weapon_name != "elite" else 1.3
		var pistol_move := 0.255 if weapon_name != "elite" else 0.175
		var pistol_crouch := 0.075 if weapon_name != "elite" else 0.08
		var pistol_stand := 0.15 if weapon_name != "elite" else 0.1
		if airborne:
			return pistol_air * (1.0 - accuracy)
		if horizontal_speed > 0.0:
			return pistol_move * (1.0 - accuracy)
		if crouched:
			return pistol_crouch * (1.0 - accuracy)
		return pistol_stand * (1.0 - accuracy)
	if weapon_name in ["mac10", "tmp", "mp5", "ump45", "p90", "m249"]:
		if airborne:
			return 0.04 + 0.3 * accuracy
		if moving:
			return 0.03 + 0.07 * accuracy
		if crouched:
			return 0.01 * accuracy
		return 0.02 * accuracy
	if weapon_name == "awp":
		var awp_spread := 0.0
		if airborne:
			awp_spread = 0.85
		elif horizontal_speed > 140.0:
			awp_spread = 0.25
		elif horizontal_speed > 10.0:
			awp_spread = 0.1
		elif crouched:
			awp_spread = 0.0
		else:
			awp_spread = 0.001
		return awp_spread + (0.0 if scope_enabled else 0.08)
	if weapon_name == "scout":
		var scout_spread := 0.007
		if airborne:
			scout_spread = 0.2
		elif horizontal_speed > 170.0:
			scout_spread = 0.075
		elif crouched:
			scout_spread = 0.0
		return scout_spread + (0.0 if scope_enabled else 0.025)
	if weapon_name == "g3sg1":
		var g3_spread := 0.055
		if airborne:
			g3_spread = 0.45
		elif horizontal_speed > 0.0:
			g3_spread = 0.15
		elif crouched:
			g3_spread = 0.035
		return (1.0 - accuracy) * g3_spread + (0.0 if scope_enabled else 0.025)
	if weapon_name == "sg550":
		var unscoped_bonus := 0.0 if scope_enabled else 0.025
		if airborne:
			return (1.0 - accuracy) * 0.45 + unscoped_bonus
		if horizontal_speed > 0.0:
			return 0.15 + unscoped_bonus
		if crouched:
			return (1.0 - accuracy) * 0.04 + unscoped_bonus
		return (1.0 - accuracy) * 0.05 + unscoped_bonus
	if weapon_name in ["galil", "famas", "aug", "sg552"]:
		var weapon_spread := 0.0375
		var air_spread := 0.3
		var move_spread := 0.07
		var burst_spread_bonus := 0.0 if weapon_name == "famas" and burst_mode else (0.01 if weapon_name == "famas" else 0.0)
		if weapon_name == "famas":
			weapon_spread = 0.02
			air_spread = 0.3
		elif weapon_name == "aug":
			weapon_spread = 0.02
			air_spread = 0.4
		elif weapon_name == "sg552":
			weapon_spread = 0.02
			air_spread = 0.45
			move_spread = 0.075
		if airborne:
			return (0.03 if weapon_name == "famas" else 0.035 if weapon_name in ["aug", "sg552"] else 0.04) + air_spread * accuracy + burst_spread_bonus
		if moving:
			return (0.03 if weapon_name == "famas" else 0.035 if weapon_name in ["aug", "sg552"] else 0.04) + move_spread * accuracy + burst_spread_bonus
		return weapon_spread * accuracy + burst_spread_bonus
	if weapon_name == "ak47":
		if airborne:
			return 0.04 + (0.4 * accuracy)
		if moving:
			return 0.04 + (0.07 * accuracy)
		return 0.0275 * accuracy

	if weapon_name == "m4a1":
		if airborne:
			return 0.035 + (0.4 * accuracy)
		if moving:
			return 0.035 + (0.07 * accuracy)
		return (0.025 if silenced else 0.02) * accuracy

	if weapon_name == "usp":
		if airborne:
			return (1.3 if silenced else 1.2) * (1.0 - accuracy)
		if horizontal_speed > 0.0:
			return (0.25 if silenced else 0.225) * (1.0 - accuracy)
		if crouched:
			return (0.125 if silenced else 0.08) * (1.0 - accuracy)
		return (0.15 if silenced else 0.1) * (1.0 - accuracy)

	if airborne:
		return (1.2 if burst_mode else 1.0) * (1.0 - accuracy)
	if horizontal_speed > 0.0:
		return (0.185 if burst_mode else 0.165) * (1.0 - accuracy)
	if crouched:
		return (0.095 if burst_mode else 0.075) * (1.0 - accuracy)
	return (0.3 if burst_mode else 0.1) * (1.0 - accuracy)


func direction(camera: Camera3D, rng: RandomNumberGenerator, spread: float) -> Vector3:
	# FireBullets3 uses the sum of two uniform samples per axis (a triangular spread).
	var horizontal := rng.randf_range(-0.5, 0.5) + rng.randf_range(-0.5, 0.5)
	var vertical := rng.randf_range(-0.5, 0.5) + rng.randf_range(-0.5, 0.5)
	var right := camera.global_basis.x
	var up := camera.global_basis.y
	# GoldSrc FireBullets3 adds the random spread axes without normalizing the result.
	return -camera.global_basis.z + right * horizontal * spread + up * vertical * spread
