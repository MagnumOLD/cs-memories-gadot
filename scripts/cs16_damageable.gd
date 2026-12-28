extends Node
class_name CS16Damageable
## CS 1.6 player damage rules based on ReGameDLL_CS CBasePlayer::TraceAttack/TakeDamage.

signal damaged(health_damage: float, remaining_health: float, source: Node)
signal armor_damaged(armor_damage: float, remaining_armor: float, source: Node)
signal headshot(source: Node, helmet_hit: bool)
signal died(source: Node)
signal shield_blocked(source: Node)

const HITGROUP_GENERIC := 0
const HITGROUP_HEAD := 1
const HITGROUP_CHEST := 2
const HITGROUP_STOMACH := 3
const HITGROUP_LEFT_ARM := 4
const HITGROUP_RIGHT_ARM := 5
const HITGROUP_LEFT_LEG := 6
const HITGROUP_RIGHT_LEG := 7
const HITGROUP_SHIELD := 8

const ARMOR_RATIO := 0.5
const ARMOR_BONUS := 0.5
const HITGROUP_MULTIPLIERS := {
	HITGROUP_GENERIC: 1.0,
	HITGROUP_HEAD: 4.0,
	HITGROUP_CHEST: 1.0,
	HITGROUP_STOMACH: 1.25,
	HITGROUP_LEFT_ARM: 1.0,
	HITGROUP_RIGHT_ARM: 1.0,
	HITGROUP_LEFT_LEG: 0.75,
	HITGROUP_RIGHT_LEG: 0.75,
	HITGROUP_SHIELD: 1.0,
}

@export_range(1.0, 10000.0, 1.0) var max_health := 100.0
@export_range(0.0, 100.0, 1.0) var armor := 0.0
@export var has_helmet := false
@export var has_shield := false
@export var shield_drawn := false

var health := 100.0
var is_alive := true
var last_hitgroup := HITGROUP_GENERIC
var last_hit_direction := Vector3.ZERO
var last_health_damage := 0.0
var last_armor_damage := 0.0


func _ready() -> void:
	health = max_health


func apply_damage(amount: float, hit_position: Vector3 = Vector3.ZERO,
		hit_direction: Vector3 = Vector3.ZERO, source: Node = null,
		hitgroup: int = HITGROUP_GENERIC) -> float:
	if not is_alive or amount <= 0.0:
		return 0.0

	last_hitgroup = hitgroup if HITGROUP_MULTIPLIERS.has(hitgroup) else HITGROUP_GENERIC
	last_hit_direction = hit_direction.normalized() if hit_direction.length_squared() > 0.000001 else Vector3.ZERO
	if last_hitgroup == HITGROUP_SHIELD and has_shield and shield_drawn:
		last_health_damage = 0.0
		last_armor_damage = 0.0
		shield_blocked.emit(source)
		return 0.0
	var damage := amount * float(HITGROUP_MULTIPLIERS[last_hitgroup])
	var health_damage := damage
	var armor_damage := 0.0
	var helmet_hit := false

	if last_hitgroup == HITGROUP_HEAD and has_helmet and armor > 0.0:
		helmet_hit = true
	if _is_armored_hitgroup(last_hitgroup) and armor > 0.0:
		health_damage = damage * ARMOR_RATIO
		armor_damage = (damage - health_damage) * ARMOR_BONUS
		if armor_damage > armor:
			armor_damage = armor
			health_damage = damage - armor
			armor = 0.0
		else:
			armor = maxf(0.0, armor - armor_damage)

	health_damage = float(int(health_damage))
	last_health_damage = health_damage
	last_armor_damage = armor_damage
	health = maxf(0.0, health - health_damage)
	if armor_damage > 0.0:
		armor_damaged.emit(armor_damage, armor, source)
	if last_hitgroup == HITGROUP_HEAD:
		headshot.emit(source, helmet_hit)
	damaged.emit(health_damage, health, source)
	if health <= 0.0:
		is_alive = false
		died.emit(source)
	return health_damage


func _is_armored_hitgroup(hitgroup: int) -> bool:
	match hitgroup:
		HITGROUP_HEAD:
			return has_helmet
		HITGROUP_GENERIC, HITGROUP_CHEST, HITGROUP_STOMACH, HITGROUP_LEFT_ARM, HITGROUP_RIGHT_ARM:
			return true
		_:
			return false
