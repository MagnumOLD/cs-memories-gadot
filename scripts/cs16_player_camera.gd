extends Camera3D
class_name CS16PlayerCamera
## GoldSrc first-person camera placement and classic movement bob.
## The player movement node owns the authoritative eye height; this camera only presents it.

const GOLDSRC_UNIT_SCALE := 0.025
const CL_BOB_CYCLE := 0.8
const CL_BOB_UP := 0.5
const CL_BOB_AMOUNT := 0.01
const CL_ROLL_ANGLE := 0.65
const CL_ROLL_SPEED := 300.0

var _player: PmoveCharacter3D
var _bob_time := 0.0
var _bob_units := 0.0


func _ready() -> void:
	_player = get_parent() as PmoveCharacter3D
	if _player == null:
		push_error("CS16PlayerCamera must be a child of PmoveCharacter3D.")
		return

	keep_aspect = Camera3D.KEEP_WIDTH
	fov = 90.0
	position = Vector3(0.0, _player.eye_height, 0.0)


func _process(delta: float) -> void:
	if _player == null:
		return

	# GoldSrc V_CalcBob keeps the previous bob while airborne.
	if _player.on_floor and delta > 0.0:
		_bob_time += delta
		var cycle := fposmod(_bob_time, CL_BOB_CYCLE) / CL_BOB_CYCLE
		if cycle < CL_BOB_UP:
			cycle = PI * cycle / CL_BOB_UP
		else:
			cycle = PI + PI * (cycle - CL_BOB_UP) / (1.0 - CL_BOB_UP)

		var horizontal_speed := Vector2(_player.velocity.x, _player.velocity.z).length()
		var speed_goldsrc := horizontal_speed / GOLDSRC_UNIT_SCALE
		_bob_units = clampf(
			speed_goldsrc * CL_BOB_AMOUNT * (0.3 + 0.7 * sin(cycle)),
			-7.0,
			4.0
		)

	position = Vector3(0.0, _player.eye_height + _bob_units * GOLDSRC_UNIT_SCALE, 0.0)

	# GoldSrc V_CalcViewRoll: strafe velocity projected onto the player's right
	# vector, capped by cl_rollangle/cl_rollspeed. GoldSrc roll maps to -Godot Z.
	var side_speed_units := _player.velocity.dot(_player.global_basis.x) / GOLDSRC_UNIT_SCALE
	var roll_sign := -1.0 if side_speed_units < 0.0 else 1.0
	var roll_degrees := minf(absf(side_speed_units), CL_ROLL_SPEED) * CL_ROLL_ANGLE / CL_ROLL_SPEED
	rotation.z = -deg_to_rad(roll_sign * roll_degrees)


func get_bob_units() -> float:
	return _bob_units


func get_goldsrc_eye_height_units() -> float:
	if _player == null:
		return 0.0
	return _player.eye_height / GOLDSRC_UNIT_SCALE
