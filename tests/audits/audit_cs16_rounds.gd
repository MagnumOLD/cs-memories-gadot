extends SceneTree
## Headless integration audit for round timer, scores, elimination and automatic respawn.

const PREVIEW_SCENE := preload("res://scenes/de_dust2_preview.tscn")


func _initialize() -> void:
	call_deferred("_run_audit")


func _run_audit() -> void:
	await process_frame
	var preview := PREVIEW_SCENE.instantiate()
	get_root().add_child(preview)
	for _frame in range(5):
		await physics_frame
	var player := preview.get_node("Player") as CharacterBody3D
	var movement_state: Variant = player.get("state") if player != null else null
	var state := preview.get_node("CS16MatchState") as CS16MatchState
	var buy_system := preview.get_node("CS16BuySystem") as CS16BuySystem
	var bomb := preview.get_node("BombController") as CS16BombController
	var grenades := player.get_node("GrenadeController") as CS16GrenadeController
	var rounds := preview.get_node("RoundController") as CS16RoundController
	var weapons := player.get_node("WeaponController") as CS16WeaponController
	var damageable := player.get_node("CS16Damageable") as CS16Damageable
	var menu := preview.get_node("CS16BuyMenu")
	if player == null or movement_state == null or state == null or bomb == null or rounds == null or damageable == null:
		_fail("Round prototype nodes were not initialized.")
		return

	menu.call("_select_team", CS16MatchState.Team.TERRORISTS)
	menu.call("_select_model", "leet")
	var player_visual := player.get_node("CharacterVisual") as CS16PlayerVisual
	if not state.round_active or not bomb.has_bomb or not player.is_in_group("cs16_team_t"):
		_fail("T round did not start with the correct team group and C4.")
		return
	if weapons.current_weapon != "glock18" or player_visual.model_name != "leet":
		_fail("Initial T selection must equip the original Glock-18 and a classic T player model.")
		return
	menu.call("_select_team", CS16MatchState.Team.COUNTER_TERRORISTS)
	menu.call("_select_model", "urban")
	if weapons.current_weapon != "usp" or player_visual.model_name != "urban" or not player.is_in_group("cs16_team_ct"):
		_fail("CT selection must equip the original USP and a classic CT player model.")
		return
	menu.call("_select_team", CS16MatchState.Team.TERRORISTS)
	menu.call("_select_model", "leet")
	if weapons.current_weapon != "glock18" or player_visual.model_name != "leet" or not bomb.has_bomb:
		_fail("Returning to T must restore the Glock-18, T model and C4.")
		return
	state.money = 1000
	grenades.add_grenade("hegrenade")
	buy_system.defuse_kit_owned = true
	weapons.purchase_weapon("ak47")
	state.round_started_at_msec = Time.get_ticks_msec() - int(CS16MatchState.ROUND_TIME_SECONDS * 1000.0)
	rounds._process(0.0)
	if state.round_active or state.round_winner != CS16MatchState.Team.COUNTER_TERRORISTS:
		_fail("Round timeout without a planted bomb did not award CT the round.")
		return
	if int(state.team_wins[CS16MatchState.Team.COUNTER_TERRORISTS]) != 1 or state.money != 2400:
		_fail("Timeout result did not update the team score and loss bonus.")
		return

	var completed_round_number := state.round_number
	rounds._restart_remaining = 0.0
	rounds._process(0.0)
	if not state.round_active or state.round_number != completed_round_number + 1 or not bomb.has_bomb:
		_fail("Automatic next round did not restart T with C4. team=%s round=%d active=%s has_bomb=%s" % [
			state.team, state.round_number, state.round_active, bomb.has_bomb
		])
		return
	if damageable.health != 100.0 or not damageable.is_alive or damageable.armor != 0.0:
		_fail("Player health and armor were not reset at round start.")
		return
	if weapons.current_weapon != "glock18" or grenades.get_grenade_count("hegrenade") != 0 or buy_system.defuse_kit_owned:
		_fail("Weapon, grenade and defuse-kit inventories were not reset.")
		return

	var enemy := CharacterBody3D.new()
	enemy.name = "AuditCT"
	enemy.add_to_group("cs16_players")
	enemy.add_to_group("cs16_team_ct")
	var enemy_damageable := CS16Damageable.new()
	enemy_damageable.name = "CS16Damageable"
	enemy.add_child(enemy_damageable)
	preview.add_child(enemy)
	enemy_damageable.health = 0.0
	enemy_damageable.is_alive = false
	rounds._process(0.0)
	if state.round_active or state.round_winner != CS16MatchState.Team.TERRORISTS:
		_fail("Eliminating all CT players did not award the round to T.")
		return
	if int(state.team_wins[CS16MatchState.Team.TERRORISTS]) != 1:
		_fail("Elimination result did not update the T score.")
		return
	enemy.queue_free()
	await process_frame

	# Finish the custom best-of-three test on the next T win.
	state.rounds_to_win = 2
	rounds._restart_remaining = 0.0
	rounds._process(0.0)
	enemy = CharacterBody3D.new()
	enemy.name = "AuditCTAlive"
	enemy.add_to_group("cs16_players")
	enemy.add_to_group("cs16_team_ct")
	enemy_damageable = CS16Damageable.new()
	enemy_damageable.name = "CS16Damageable"
	enemy.add_child(enemy_damageable)
	preview.add_child(enemy)
	enemy.global_position = player.global_position
	movement_state.on_floor = true
	bomb.set_bomb_zone("A", true)
	bomb.toggle_selection()
	if not bomb.begin_plant():
		_fail("Could not plant C4 for the planted-bomb round exception test.")
		return
	bomb._complete_plant()
	damageable.health = 0.0
	damageable.is_alive = false
	state.round_started_at_msec = Time.get_ticks_msec() - int(CS16MatchState.ROUND_TIME_SECONDS * 1000.0)
	rounds._process(0.0)
	if not state.round_active:
		_fail("A planted C4 did not override timeout and eliminated-T round checks.")
		return
	bomb._planted_at_msec = Time.get_ticks_msec() - int(CS16BombController.BOMB_FUSE_SECONDS * 1000.0)
	bomb._process(0.0)
	if state.round_active or state.round_winner != CS16MatchState.Team.TERRORISTS:
		_fail("C4 explosion did not win the round for T after the team was eliminated.")
		return
	if not state.match_finished or rounds._restart_remaining >= 0.0 or rounds.get_hud_text().find("МАТЧ ЗАВЕРШЁН") < 0:
		_fail("Round controller did not stop automatic restarts and show the final match result.")
		return
	if state.start_round():
		_fail("A completed match accepted another round.")
		return

	preview.queue_free()
	await process_frame
	print("CS16 round audit passed: timeout, rewards, score, team elimination, planted-C4 exception and automatic respawn.")
	quit(0)


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
