extends SceneTree
## Verifies that first- and third-person weapon model instances are reused after switching.

const PLAYER_SCENE := preload("res://scenes/player.tscn")


func _initialize() -> void:
	call_deferred("_run_audit")


func _run_audit() -> void:
	var player := PLAYER_SCENE.instantiate() as PmoveCharacter3D
	if player == null:
		_fail("Could not instantiate player for viewmodel cache audit.")
		return
	player.set_physics_process(false)
	root.add_child(player)
	for _frame in range(8):
		await process_frame
		await physics_frame
	var weapons := player.get_node("WeaponController") as CS16WeaponController
	var viewmodel := player.get_node("Camera3D/ViewModel") as CS16ViewModel
	var visual := player.get_node("CharacterVisual") as CS16PlayerVisual
	if weapons == null or viewmodel == null or visual == null:
		_fail("Weapon, viewmodel or player visual component is missing.")
		return
	if not weapons.owned_weapons.has("ak47"):
		weapons.owned_weapons.append("ak47")
	if not weapons.owned_weapons.has("glock18"):
		weapons.owned_weapons.append("glock18")
	if not weapons.switch_weapon("ak47"):
		_fail("Could not equip AK-47 for viewmodel cache audit.")
		return
	var ak_viewmodel := viewmodel.model_instance
	var ak_third_person := visual.third_person_weapon_instance
	if not weapons.switch_weapon("glock18") or not weapons.switch_weapon("ak47"):
		_fail("Could not switch away from and back to AK-47.")
		return
	if viewmodel.model_instance != ak_viewmodel:
		_fail("First-person AK-47 model instance was recreated instead of reused.")
		return
	if visual.third_person_weapon_instance != ak_third_person:
		_fail("Third-person AK-47 model instance was recreated instead of reused.")
		return
	for _iteration in range(12):
		if not weapons.switch_weapon("glock18") or not weapons.switch_weapon("ak47"):
			_fail("Repeated cached weapon switching failed.")
			return
		if viewmodel.model_instance != ak_viewmodel or visual.third_person_weapon_instance != ak_third_person:
			_fail("Repeated switching replaced a cached AK-47 model instance.")
			return
	player.queue_free()
	await process_frame
	print("CS16 weapon model cache audit passed: first- and third-person instances are reused across repeated switches.")
	quit(0)


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
