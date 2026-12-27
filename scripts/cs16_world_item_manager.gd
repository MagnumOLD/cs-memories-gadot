extends Node
class_name CS16WorldItemManager
## Owns world pickup discovery and round-scoped dropped-item cleanup.

var world_root: Node
var player: CharacterBody3D

func configure(world: Node, controlled_player: CharacterBody3D) -> void:
	world_root = world
	player = controlled_player

func try_pickup_world_items() -> bool:
	if not is_player_alive():
		return false
	for candidate in get_tree().get_nodes_in_group("cs16_world_items"):
		if is_instance_valid(candidate) and candidate.has_method("try_pickup"):
			if bool(candidate.call("try_pickup", player)):
				return true
	return false

func clear_round_drops() -> void:
	for group_name in ["cs16_world_weapons", "cs16_world_items"]:
		for item in get_tree().get_nodes_in_group(group_name):
			if is_instance_valid(item):
				item.queue_free()

func is_player_alive() -> bool:
	if player == null or not is_instance_valid(player):
		return false
	var damageable := player.get_node_or_null("CS16Damageable") as CS16Damageable
	return damageable != null and damageable.is_alive
