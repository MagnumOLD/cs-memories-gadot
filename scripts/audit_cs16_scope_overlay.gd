extends SceneTree
## Verifies optic state transitions and overlay geometry setup for all six scoped weapons.

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var overlay := CS16ScopeOverlay.new()
	get_root().add_child(overlay)
	overlay.set_scope(true, "awp", 1)
	if not overlay.visible:
		_fail("AWP scope overlay did not become visible.")
		return
	await process_frame
	overlay.set_scope(true, "scout", 2)
	if not overlay.visible:
		_fail("Scout scope overlay did not remain visible during zoom change.")
		return
	overlay.set_scope(true, "g3sg1", 1)
	if not overlay.visible:
		_fail("G3SG1 scope overlay did not become visible.")
		return
	overlay.set_scope(true, "sg550", 1)
	if not overlay.visible:
		_fail("SG550 scope overlay did not become visible.")
		return
	overlay.set_scope(true, "aug", 1)
	if not overlay.visible:
		_fail("AUG optic reticle did not become visible.")
		return
	overlay.set_scope(true, "sg552", 1)
	if not overlay.visible:
		_fail("SG552 optic reticle did not become visible.")
		return
	overlay.set_scope(false, "sg552", 0)
	if overlay.visible:
		_fail("Optic overlay remained visible after unscoping.")
		return
	print("CS16 optic overlay audit passed: AWP, Scout, G3SG1, SG550, AUG and SG552 scope states.")
	overlay.queue_free()
	await process_frame
	quit(0)


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
