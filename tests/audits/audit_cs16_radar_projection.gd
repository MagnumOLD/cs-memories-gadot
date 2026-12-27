extends SceneTree
## Verifies that player markers use the radar camera's square orthographic projection.

const RADAR_SCRIPT := preload("res://scripts/cs16_radar.gd")


func _initialize() -> void:
	call_deferred("_run_audit")


func _run_audit() -> void:
	var radar := RADAR_SCRIPT.new()
	radar.map_bounds = AABB(Vector3(-100.0, 0.0, -200.0), Vector3(200.0, 20.0, 400.0))
	var camera := Camera3D.new()
	camera.size = 432.0
	radar._camera = camera

	var center := radar._world_to_radar(Vector3.ZERO)
	if center.distance_to(Vector2(120.0, 120.0)) > 0.01:
		_fail("Map center did not map to the center of the radar texture.")
		return
	var horizontal := radar._world_to_radar(Vector3(100.0, 0.0, 0.0))
	var expected_x := 120.0 + 100.0 / 432.0 * 240.0
	if absf(horizontal.x - expected_x) > 0.01 or absf(horizontal.y - 120.0) > 0.01:
		_fail("Horizontal player position was stretched to the rectangular map bounds instead of the square camera projection.")
		return
	var vertical := radar._world_to_radar(Vector3(0.0, 0.0, 200.0))
	var expected_y := 120.0 + 200.0 / 432.0 * 240.0
	if absf(vertical.y - expected_y) > 0.01 or absf(vertical.x - 120.0) > 0.01:
		_fail("Vertical player position was stretched to the rectangular map bounds instead of the square camera projection.")
		return

	camera.free()
	radar.free()
	print("CS16 radar projection audit passed: marker coordinates match the square orthographic map capture.")
	quit(0)


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
