extends Node
class_name CS16MapGameplayZones
## Owns map-authored buy-zone and bombsite trigger registration for one game session.

const MATCH_STATE_SCRIPT := preload("res://scripts/cs16_match_state.gd")

var player: CharacterBody3D
var map_definition: CS16MapDefinition
var buy_system: CS16BuySystem
var buy_menu: CS16BuyMenu
var bomb_controller: CS16BombController
var buy_zone_areas: Array[Area3D] = []


func configure(
		player_node: CharacterBody3D,
		definition: CS16MapDefinition,
		purchases: CS16BuySystem,
		purchase_menu: CS16BuyMenu,
		bomb: CS16BombController
) -> void:
	player = player_node
	map_definition = definition
	buy_system = purchases
	buy_menu = purchase_menu
	bomb_controller = bomb


func configure_map_zones(map_root: Node) -> void:
	if map_root == null or map_definition == null:
		push_error("Cannot configure map gameplay zones without a map and definition.")
		return
	_setup_buy_zones(map_root)
	_setup_bomb_zones(map_root)


func sync_player_buy_zone_membership() -> void:
	if player == null or buy_system == null or not is_instance_valid(player):
		return
	await get_tree().physics_frame
	for volume in buy_zone_areas:
		if not is_instance_valid(volume) or not volume.monitoring:
			continue
		if volume.get_overlapping_bodies().has(player):
			var entity: Dictionary = volume.get_parent().get_meta("entity", {})
			var team_value := int(entity.get("team", "0"))
			if team_value in [MATCH_STATE_SCRIPT.Team.TERRORISTS, MATCH_STATE_SCRIPT.Team.COUNTER_TERRORISTS]:
				buy_system.set_buy_zone(team_value, true)
				_refresh_buy_menu()
				return
	buy_system.set_buy_zone(0, false)
	_refresh_buy_menu()


func _setup_buy_zones(node: Node) -> void:
	if node.name.begins_with(map_definition.buy_zone_node_prefix):
		var entity: Dictionary = node.get_meta("entity", {})
		var team_value := int(entity.get("team", "0"))
		var volume := node.get_node_or_null("Volume") as Area3D
		if volume != null and team_value in [MATCH_STATE_SCRIPT.Team.TERRORISTS, MATCH_STATE_SCRIPT.Team.COUNTER_TERRORISTS]:
			volume.collision_layer = 0
			volume.collision_mask = player.collision_layer if player != null else 0
			volume.monitoring = true
			volume.monitorable = true
			volume.body_entered.connect(_on_buy_zone_entered.bind(team_value))
			volume.body_exited.connect(_on_buy_zone_exited.bind(team_value))
			buy_zone_areas.append(volume)
			print("Enabled original buy zone: ", node.name, " team=", team_value, " player_layer=", player.collision_layer if player != null else 0)
	for child in node.get_children():
		_setup_buy_zones(child)


func _on_buy_zone_entered(body: Node3D, team_value: int) -> void:
	if body == player and buy_system != null:
		buy_system.set_buy_zone(team_value, true)
		_refresh_buy_menu()


func _on_buy_zone_exited(body: Node3D, team_value: int) -> void:
	if body == player and buy_system != null and buy_system.buy_zone_team == team_value:
		buy_system.set_buy_zone(team_value, false)
		_refresh_buy_menu()


func _setup_bomb_zones(node: Node) -> void:
	var entity: Dictionary = node.get_meta("entity", {})
	if String(entity.get("classname", "")) == "func_illusionary":
		# GoldSrc func_illusionary brushes are explicitly non-solid; imported AnimatableBody3D nodes otherwise default to collision layer 1.
		var illusionary_brush := node as CollisionObject3D
		if illusionary_brush != null:
			illusionary_brush.collision_layer = 0
			illusionary_brush.collision_mask = 0
	if node.name.begins_with(map_definition.bomb_target_node_prefix):
		var target_name := str(entity.get("target", ""))
		var site := str(map_definition.bomb_target_sites.get(target_name, ""))
		# GoldSrc func_bomb_target brushes are triggers, not solid world geometry.
		# The imported BSP scene contains a solid AnimatableBody3D collision shape
		# as well as the separate Area3D volume; leaving its default layer enabled
		# blocks the player from entering the bombsite.
		var bomb_brush := node as CollisionObject3D
		if bomb_brush != null:
			bomb_brush.collision_layer = 0
			bomb_brush.collision_mask = 0
		var volume := node.get_node_or_null("Volume") as Area3D
		if volume != null and not site.is_empty():
			volume.collision_layer = 0
			volume.collision_mask = 2
			volume.monitoring = true
			volume.monitorable = true
			volume.body_entered.connect(_on_bomb_zone_entered.bind(site))
			volume.body_exited.connect(_on_bomb_zone_exited.bind(site))
			print("Enabled original C4 bombsite ", site, ": ", node.name)
	for child in node.get_children():
		_setup_bomb_zones(child)


func _on_bomb_zone_entered(body: Node3D, site: String) -> void:
	if body == player and bomb_controller != null:
		bomb_controller.set_bomb_zone(site, true)


func _on_bomb_zone_exited(body: Node3D, site: String) -> void:
	if body == player and bomb_controller != null:
		bomb_controller.set_bomb_zone(site, false)


func _refresh_buy_menu() -> void:
	if buy_menu != null and buy_menu.visible_menu:
		buy_menu.refresh_items()
