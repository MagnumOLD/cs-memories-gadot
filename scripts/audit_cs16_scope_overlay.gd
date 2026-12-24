extends SceneTree
## Verifies optic state transitions and overlay geometry setup for all six scoped weapons.

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var sniper_scope := load("res://sprites/original_scope/sniper_scope.tga") as Texture2D
	if sniper_scope == null or sniper_scope.get_width() != 256 or sniper_scope.get_height() != 256:
		_fail("Original CS16 sniper scope sprite did not convert/load at its source dimensions.")
		return
	var sniper_image := sniper_scope.get_image()
	if sniper_image == null or sniper_image.get_pixel(Vector2i(128, 128)).a <= 0.0 or sniper_image.get_pixel(Vector2i(0, 0)).a > 0.0:
		_fail("Original sniper scope sprite lost its transparent background or center reticle during conversion.")
		return
	for path in [
		"res://sprites/original_scope/scope_arc.tga",
		"res://sprites/original_scope/scope_arc_ne.tga",
		"res://sprites/original_scope/scope_arc_nw.tga",
		"res://sprites/original_scope/scope_arc_sw.tga",
	]:
		var arc_texture := load(path) as Texture2D
		if arc_texture == null or arc_texture.get_width() != 256 or arc_texture.get_height() != 256:
			_fail("Original CS16 scope arc texture failed to load: " + path)
			return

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
