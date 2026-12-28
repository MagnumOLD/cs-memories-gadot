extends Node
class_name CS16WeaponController
## Single-player CS 1.6 pistol gameplay. GoldSrc units are converted through UNIT_SCALE.

signal weapon_changed(weapon_name: String)
signal inventory_changed
signal ammo_changed(weapon_name: String, magazine: int, reserve: int)
signal shot_fired(weapon_name: String, hit: bool, damage: float)
signal target_damaged(target: Node, amount: float)
signal hit_registered(target: Node, hitgroup: int, health_damage: float, hit_position: Vector3)

const UNIT_SCALE := 0.025
const ITEM_CATALOG := preload("res://scripts/cs16_item_catalog.gd")
const AMMO_STATE_SCRIPT := preload("res://scripts/cs16_weapon_ammo.gd")
const SPREAD_SCRIPT := preload("res://scripts/cs16_weapon_spread.gd")
const RECOIL_SCRIPT := preload("res://scripts/cs16_weapon_recoil.gd")
const RELOAD_SCRIPT := preload("res://scripts/cs16_weapon_reload.gd")
const FIRE_SCRIPT := preload("res://scripts/cs16_weapon_fire.gd")
const MODE_SCRIPT := preload("res://scripts/cs16_weapon_mode_controller.gd")
const INVENTORY_SCRIPT := preload("res://scripts/cs16_weapon_inventory_controller.gd")
const AUTO_ACCURACY_WEAPONS := ITEM_CATALOG.AUTO_ACCURACY_WEAPONS
const SCOPED_WEAPONS := ITEM_CATALOG.SCOPED_WEAPONS
static var WEAPONS: Dictionary = {}


const PRIMARY_WEAPONS: Array[String] = ITEM_CATALOG.PRIMARY_WEAPONS
const PISTOL_WEAPONS: Array[String] = ITEM_CATALOG.PISTOL_WEAPONS
const WORLD_AND_HITBOX_MASK := 1 | 4
const WORLD_WEAPON_SCENE := preload("res://scenes/world_weapon.tscn")

var current_weapon := "usp"
var last_weapon := ""
var owned_weapons: Array[String] = ["usp", "glock18", "ak47", "m4a1", "galil", "famas", "aug", "sg552", "awp", "scout", "g3sg1", "sg550"]
var surface_query: CS16SurfaceQuery
var magazine := {"usp": 12, "glock18": 20, "p228": 13, "deagle": 7, "fiveseven": 20, "elite": 30, "m3": 8, "xm1014": 7, "mac10": 30, "tmp": 30, "mp5": 30, "ump45": 25, "p90": 50, "m249": 100, "ak47": 30, "m4a1": 30, "galil": 35, "famas": 25, "aug": 30, "sg552": 30, "awp": 10, "scout": 10, "g3sg1": 20, "sg550": 30, "knife": 0}
var reserve := {"usp": 24, "glock18": 40, "p228": 52, "deagle": 35, "fiveseven": 100, "elite": 120, "m3": 32, "xm1014": 32, "mac10": 100, "tmp": 120, "mp5": 120, "ump45": 100, "p90": 100, "m249": 200, "ak47": 90, "m4a1": 90, "galil": 90, "famas": 90, "aug": 90, "sg552": 90, "awp": 30, "scout": 90, "g3sg1": 90, "sg550": 90, "knife": 0}
var _mode_controller: CS16WeaponModeController
var _inventory_controller: CS16WeaponInventoryController
var burst_mode: bool:
	get:
		return _mode_controller.burst_mode if _mode_controller != null else false
	set(value):
		if _mode_controller != null:
			_mode_controller.burst_mode = value
var silenced: bool:
	get:
		return _mode_controller.silenced if _mode_controller != null else false
	set(value):
		if _mode_controller != null:
			_mode_controller.silenced = value
var accuracy := 0.92
var _last_shot_spread := 0.0
var _burst_spread := 0.0
var _m_b_delay_fire := false
var _primary_attack_held := false
var _shots_decrease_at := 0.0
var last_fire_time := -1.0
var _last_fire_times := {
	"usp": -1.0, "glock18": -1.0, "p228": -1.0, "deagle": -1.0, "fiveseven": -1.0, "elite": -1.0, "m3": -1.0, "xm1014": -1.0, "mac10": -1.0, "tmp": -1.0, "mp5": -1.0, "ump45": -1.0, "p90": -1.0, "m249": -1.0, "ak47": -1.0, "m4a1": -1.0,
	"galil": -1.0, "famas": -1.0, "aug": -1.0, "sg552": -1.0,
	"awp": -1.0, "scout": -1.0, "g3sg1": -1.0, "sg550": -1.0
}
var next_fire_time := 0.0
var action_lock_until := 0.0
var reload_finishes_at := -1.0
var burst_shots_remaining := 0
var burst_next_shot_at := 0.0
var _recoil_pitch := 0.0
var _recoil_yaw_degrees := 0.0
var _rifle_shots_fired := {"ak47": 0, "m4a1": 0, "galil": 0, "famas": 0, "aug": 0, "sg552": 0, "awp": 0, "scout": 0, "g3sg1": 0, "sg550": 0, "mac10": 0, "tmp": 0, "mp5": 0, "ump45": 0, "p90": 0, "m249": 0}
var _rifle_recoil_direction := {"ak47": 1, "m4a1": 1, "galil": 1, "famas": 1, "aug": 1, "sg552": 1, "awp": 1, "scout": 1, "g3sg1": 1, "sg550": 1, "mac10": 1, "tmp": 1, "mp5": 1, "ump45": 1, "p90": 1, "m249": 1}
var _scope_enabled: bool:
	get:
		return _mode_controller.scope_enabled if _mode_controller != null else false
	set(value):
		if _mode_controller != null:
			_mode_controller.scope_enabled = value
var _scope_level: int:
	get:
		return _mode_controller.scope_level if _mode_controller != null else 0
	set(value):
		if _mode_controller != null:
			_mode_controller.scope_level = value
var _scope_resume_at: float:
	get:
		return _mode_controller.scope_resume_at if _mode_controller != null else -1.0
	set(value):
		if _mode_controller != null:
			_mode_controller.scope_resume_at = value
var _scope_resume_fov: float:
	get:
		return _mode_controller.scope_resume_fov if _mode_controller != null else 0.0
	set(value):
		if _mode_controller != null:
			_mode_controller.scope_resume_fov = value
var _default_camera_fov: float:
	get:
		return _mode_controller.default_camera_fov if _mode_controller != null else 90.0
	set(value):
		if _mode_controller != null:
			_mode_controller.default_camera_fov = value
var _ammo_state
var _spread_calculator
var _recoil_state
var _reload_controller: CS16WeaponReload
var _fire_controller: CS16WeaponFire
var _audio_controller: CS16WeaponAudio
var _effects: CS16WeaponEffects
var _scope_overlay: CS16ScopeOverlay

var _player: CharacterBody3D
var _camera: Camera3D
var _viewmodel: CS16ViewModel
var _rng := RandomNumberGenerator.new()
var _shotgun_reload_stage := ""
var _bullet_solver := CS16BulletPenetration.new()



static func _static_init() -> void:
	WEAPONS = ITEM_CATALOG.WEAPONS

func _ready() -> void:
	_ensure_ammo_state()
	_ensure_spread_calculator()
	_player = get_parent() as CharacterBody3D
	if _player == null:
		push_error("CS16WeaponController must be a child of the player CharacterBody3D.")
		return
	_camera = _player.get_node_or_null("Camera3D") as Camera3D
	if _camera == null:
		push_error("CS16WeaponController requires the player's Camera3D.")
		return
	_viewmodel = _camera.get_node_or_null("ViewModel") as CS16ViewModel
	if _viewmodel == null:
		push_error("CS16WeaponController requires the existing CS16ViewModel.")
		return
	_rng.randomize()
	_audio_controller = CS16WeaponAudio.new()
	_audio_controller.name = "WeaponAudioController"
	add_child(_audio_controller)
	_reload_controller = RELOAD_SCRIPT.new() as CS16WeaponReload
	_reload_controller.configure(self)
	_fire_controller = FIRE_SCRIPT.new() as CS16WeaponFire
	_fire_controller.configure(self)
	_effects = CS16WeaponEffects.new()
	_effects.name = "WeaponEffects"
	add_child(_effects)
	var overlay_layer := CanvasLayer.new()
	overlay_layer.name = "ScopeOverlayLayer"
	overlay_layer.layer = 20
	add_child(overlay_layer)
	_scope_overlay = CS16ScopeOverlay.new()
	_scope_overlay.name = "ScopeOverlay"
	_scope_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay_layer.add_child(_scope_overlay)
	_mode_controller = MODE_SCRIPT.new() as CS16WeaponModeController
	_mode_controller.configure(self)
	_inventory_controller = INVENTORY_SCRIPT.new() as CS16WeaponInventoryController
	_inventory_controller.configure(self)
	accuracy = float(WEAPONS[current_weapon].accuracy_start)
	_default_camera_fov = _camera.fov
	_emit_ammo()


func _process(delta: float) -> void:
	_process_at(_now(), delta)


# Kept separate from the engine callback so timer behavior can be audited at
# deterministic frame intervals without tying gameplay state to animation frames.
func _process_at(now: float, delta: float) -> void:
	if _camera != null and _player != null:
		_camera.rotation.x = clampf(float(_player.get("pitch")) + _recoil_pitch, deg_to_rad(-89.0), deg_to_rad(89.0))
		_camera.rotation.y = -deg_to_rad(_recoil_yaw_degrees)
	_decay_recoil(delta)
	if _scope_resume_at >= 0.0 and now >= _scope_resume_at:
		_resume_scope_after_shot()
	if _m_b_delay_fire and not _primary_attack_held:
		release_primary_attack()
	_decrease_rifle_shots(now)
	_audio_controller.process_reload_audio_events(now)
	if reload_finishes_at >= 0.0 and now >= reload_finishes_at:
		_finish_reload()
	while burst_shots_remaining > 0 and now >= burst_next_shot_at and now >= action_lock_until:
		if int(magazine[current_weapon]) <= 0:
			burst_shots_remaining = 0
			burst_next_shot_at = 0.0
			break
		var scheduled_shot_time := burst_next_shot_at
		_fire_one(scheduled_shot_time, true)
		burst_shots_remaining -= 1
		if burst_shots_remaining > 0:
			burst_next_shot_at = scheduled_shot_time + float(WEAPONS[current_weapon].get("burst_shot_interval", 0.1))
		else:
			burst_next_shot_at = 0.0

	if burst_shots_remaining == 0 and bool(WEAPONS[current_weapon].get("automatic", false)) and _primary_attack_held:
		if now >= next_fire_time:
			try_fire()


func try_fire() -> bool:
	return _fire_controller.try_fire() if _fire_controller != null else false

func _try_knife_attack(stab: bool) -> bool:
	return _fire_controller.try_knife_attack(stab) if _fire_controller != null else false

func try_reload() -> bool:
	return _reload_controller.try_reload() if _reload_controller != null else false

func switch_weapon(value: String) -> bool:
	return _inventory_controller.switch_weapon(value) if _inventory_controller != null else false

func switch_to_slot(slot: int) -> bool:
	return _inventory_controller.switch_to_slot(slot) if _inventory_controller != null else false

func cycle_owned_weapon(direction: int) -> bool:
	return _inventory_controller.cycle_owned_weapon(direction) if _inventory_controller != null else false

func switch_to_last_weapon() -> bool:
	return _inventory_controller.switch_to_last_weapon() if _inventory_controller != null else false

func set_starting_weapon(weapon_name: String) -> bool:
	return _inventory_controller.set_starting_weapon(weapon_name) if _inventory_controller != null else false

func purchase_weapon(weapon_name: String) -> bool:
	return _inventory_controller.purchase_weapon(weapon_name) if _inventory_controller != null else false

func _get_ammo_weapon_for_slot(slot: String) -> String:
	return _inventory_controller.get_ammo_weapon_for_slot(slot) if _inventory_controller != null else ""

func can_buy_ammo_for_slot(slot: String) -> bool:
	return _inventory_controller.can_buy_ammo_for_slot(slot) if _inventory_controller != null else false

func buy_ammo_for_slot(slot: String) -> int:
	return _inventory_controller.buy_ammo_for_slot(slot) if _inventory_controller != null else 0

func buy_ammo() -> int:
	return _inventory_controller.buy_ammo() if _inventory_controller != null else 0

func try_secondary() -> bool:
	return _mode_controller.try_secondary() if _mode_controller != null else false

func _begin_scope_resume(now: float) -> void:
	if _mode_controller != null:
		_mode_controller.begin_scope_resume(now)

func _resume_scope_after_shot() -> void:
	if _mode_controller != null:
		_mode_controller.resume_scope_after_shot()

func _update_scope_overlay() -> void:
	if _mode_controller != null:
		_mode_controller.update_scope_overlay()

func set_surface_query(value: CS16SurfaceQuery) -> void:
	surface_query = value
	_bullet_solver.surface_query = value


func drop_current_weapon() -> bool:
	return _inventory_controller.drop_current_weapon() if _inventory_controller != null else false

func drop_primary_on_death() -> bool:
	return _inventory_controller.drop_primary_on_death() if _inventory_controller != null else false

func pickup_weapon(value: String, magazine_ammo: int, reserve_ammo: int, auto_switch: bool = true) -> bool:
	return _inventory_controller.pickup_weapon(value, magazine_ammo, reserve_ammo, auto_switch) if _inventory_controller != null else false

func try_pickup_nearby() -> bool:
	return _inventory_controller.try_pickup_nearby() if _inventory_controller != null else false

func get_magazine() -> int:
	_ensure_ammo_state()
	return _ammo_state.get_magazine(current_weapon)


func get_reserve() -> int:
	_ensure_ammo_state()
	return _ammo_state.get_reserve(current_weapon)


func get_recoil_pitch() -> float:
	return _recoil_pitch


func is_scope_enabled() -> bool:
	return _scope_enabled


func get_weapon_stats(value: String) -> Dictionary:
	return WEAPONS.get(value, {}).duplicate(true)


func _fire_one(now: float, is_burst_round: bool) -> void:
	if _fire_controller != null:
		_fire_controller.fire_one(now, is_burst_round)

func _calculate_spread() -> float:
	_ensure_spread_calculator()
	var horizontal_speed := Vector2(_player.velocity.x, _player.velocity.z).length() / UNIT_SCALE
	var movement_state: Variant = _player.get("state")
	var on_floor := bool(movement_state.on_floor) if movement_state != null else false
	var crouched := bool(movement_state.is_crouched) if movement_state != null else false
	return _spread_calculator.calculate(
		current_weapon,
		horizontal_speed,
		on_floor,
		crouched,
		accuracy,
		burst_mode,
		silenced,
		_scope_enabled,
		WEAPONS[current_weapon]
	)

func _spread_direction(spread: float) -> Vector3:
	_ensure_spread_calculator()
	return _spread_calculator.direction(_camera, _rng, spread)

func _apply_recoil(degrees: float, is_burst_round: bool) -> void:
	_ensure_recoil_state()
	_recoil_state.apply_recoil(current_weapon, degrees, is_burst_round)
	_sync_recoil_state()

func _apply_rifle_kickback() -> void:
	_ensure_recoil_state()
	_recoil_state.apply_rifle_kickback(current_weapon)
	_sync_recoil_state()

func _find_damageable(collider: Object) -> Node:
	return _fire_controller.find_damageable(collider) if _fire_controller != null else null

func _get_hitgroup(collider: Object) -> int:
	return _fire_controller.get_hitgroup(collider) if _fire_controller != null else CS16Damageable.HITGROUP_GENERIC

func _finish_reload() -> void:
	if _reload_controller != null:
		_reload_controller.finish_reload()

func _ready_for_action(now: float) -> bool:
	if _player == null or _viewmodel == null or reload_finishes_at >= 0.0 or now < action_lock_until:
		return false
	var damageable := _player.get_node_or_null("CS16Damageable") as CS16Damageable
	return damageable == null or damageable.is_alive


func _emit_ammo() -> void:
	if WEAPONS.has(current_weapon):
		ammo_changed.emit(current_weapon, get_magazine(), get_reserve())


func _cancel_scope_for_reload() -> void:
	if _mode_controller != null:
		_mode_controller.cancel_scope_for_reload()

func set_primary_attack_held(held: bool) -> void:
	_primary_attack_held = held
	if not held:
		release_primary_attack()


func release_primary_attack() -> void:
	_primary_attack_held = false
	if not _m_b_delay_fire:
		return
	_m_b_delay_fire = false
	if current_weapon in AUTO_ACCURACY_WEAPONS:
		var shots := int(_rifle_shots_fired[current_weapon])
		if shots > 15:
			_rifle_shots_fired[current_weapon] = 15
		_shots_decrease_at = _now() + 0.4


func _decrease_rifle_shots(now: float) -> void:
	if _m_b_delay_fire or current_weapon not in AUTO_ACCURACY_WEAPONS:
		return
	var shots := int(_rifle_shots_fired[current_weapon])
	if shots <= 0 or now <= _shots_decrease_at:
		return
	shots -= 1
	_rifle_shots_fired[current_weapon] = shots
	_shots_decrease_at = now + 0.0225
	# Vanilla CS leaves cached m_flAccuracy unchanged when m_iShotsFired reaches zero.
	# The next PrimaryAttack uses that value once; its Fire method then recalculates accuracy.


func _decay_recoil(delta: float) -> void:
	_ensure_recoil_state()
	_recoil_state.decay(delta)
	_sync_recoil_state()

func _ensure_recoil_state() -> void:
	if _recoil_state != null or _player == null or _camera == null:
		return
	_recoil_state = RECOIL_SCRIPT.new()
	_recoil_state.configure(
		_player,
		_camera,
		_rng,
		_rifle_shots_fired,
		_rifle_recoil_direction,
		UNIT_SCALE,
		_recoil_pitch,
		_recoil_yaw_degrees
	)


func _sync_recoil_state() -> void:
	if _recoil_state == null:
		return
	_recoil_pitch = _recoil_state.recoil_pitch
	_recoil_yaw_degrees = _recoil_state.recoil_yaw_degrees


func _ensure_spread_calculator() -> void:
	if _spread_calculator == null:
		_spread_calculator = SPREAD_SCRIPT.new()


func _ensure_ammo_state() -> void:
	if _ammo_state != null:
		return
	_ammo_state = AMMO_STATE_SCRIPT.new()
	_ammo_state.configure(magazine, reserve)


func _now() -> float:
	return float(Time.get_ticks_msec()) / 1000.0
