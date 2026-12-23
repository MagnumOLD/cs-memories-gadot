extends Node
class_name CS16Damageable
## Minimal damage receiver for weapon prototyping. Attach as a child named CS16Damageable
## to a physics collider. Hitgroups and animated MDL hitboxes are intentionally not guessed.

signal damaged(amount: float, remaining_health: float, source: Node)
signal died(source: Node)

@export_range(1.0, 10000.0, 1.0) var max_health := 100.0
@export_range(0.0, 1000.0, 1.0) var armor := 0.0
@export_range(0.0, 1.0, 0.01) var armor_ratio := 0.5

var health := 100.0
var is_alive := true


func _ready() -> void:
	health = max_health


func apply_damage(amount: float, hit_position: Vector3 = Vector3.ZERO,
		hit_direction: Vector3 = Vector3.ZERO, source: Node = null) -> float:
	if not is_alive or amount <= 0.0:
		return 0.0

	var health_damage := amount
	if armor > 0.0:
		var armor_damage := amount * armor_ratio
		if armor >= armor_damage:
			armor -= armor_damage
			health_damage = amount - armor_damage
		else:
			health_damage = amount - armor * 2.0
			armor = 0.0

	health = maxf(0.0, health - health_damage)
	damaged.emit(health_damage, health, source)
	if health <= 0.0:
		is_alive = false
		died.emit(source)
	return health_damage
