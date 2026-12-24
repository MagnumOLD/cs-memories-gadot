extends SceneTree
## Regression vectors for the GoldSrc shared random float primitive.

const SharedRandom = preload("res://scripts/cs16_shared_random.gd")
var failures := 0


func _initialize() -> void:
	call_deferred("_run_audit")


func _run_audit() -> void:
	await process_frame
	_check(SharedRandom.shared_random_float(0, 0, 1), 0.86152648925781250, "unit")
	_check(SharedRandom.shared_random_float(1, -0.5, 0.5), -0.46449279785156250, "seed 1")
	_check(SharedRandom.shared_random_float(42, -0.5, 0.5), 0.39802551269531250, "seed 42")
	_check(SharedRandom.shared_random_float(12345, -0.5, 0.5), 0.11859130859375000, "seed 12345")
	_check(SharedRandom.shared_random_float(0, 3.25, 3.25), 3.25, "zero-width interval")
	_check(SharedRandom.shared_random_float(42, 1.25, 2.0), 1.25, "GoldSrc integer-truncated sub-unit range")
	_check(SharedRandom.shared_random_float(42, -1.0, 2.0), 1.6940765380859375, "GoldSrc integer range scaling")
	var fire_bullets3_spread := SharedRandom.fire_bullets3_spread(1337)
	_check(fire_bullets3_spread.x, 0.38565063476562500, "FireBullets3 horizontal seed offsets 0 and 1")
	_check(fire_bullets3_spread.y, 0.73825073242187500, "FireBullets3 vertical seed offsets 2 and 3")
	var first := SharedRandom.shared_random_float(9876, -0.5, 0.5)
	var second := SharedRandom.shared_random_float(9876, -0.5, 0.5)
	_check(first, second, "same seed is repeatable")
	if is_equal_approx(first, SharedRandom.shared_random_float(9877, -0.5, 0.5)):
		_fail("adjacent seeds unexpectedly produced the same sample")
	if failures > 0:
		push_error("GoldSrc shared random audit failed with %d error(s)." % failures)
		quit(1)
		return
	print("GoldSrc shared random audit passed.")
	quit(0)


func _check(actual: float, expected: float, label: String) -> void:
	if absf(actual - expected) > 0.0000001:
		_fail("%s: expected %.9f, got %.9f" % [label, expected, actual])


func _fail(message: String) -> void:
	failures += 1
	push_error(message)
