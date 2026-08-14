extends SceneTree

const MAIN_SCENE := preload("res://scenes/game/main.tscn")
const Tuning = preload("res://data/combat_tuning.gd")

var failures: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures.append(message)
		push_error("FAIL: " + message)

func clear_enemies(game) -> void:
	for enemy in game.enemy_manager.active_enemies.duplicate():
		game.enemy_manager.remove_enemy_without_result_for_test(enemy)

func reset_player(game, position: Vector2) -> void:
	game.player.global_position = position
	game.player.health = 100.0
	game.player._invulnerability_remaining = 0.0

func _run() -> void:
	seed(8008)
	var game = MAIN_SCENE.instantiate()
	root.add_child(game)
	await process_frame
	game.jingwei_build.select_route(0)
	game.battle_running = false
	game.enemy_manager.spawning_enabled = false
	clear_enemies(game)

	for index in 4:
		game.pickup_manager.spawn_dao_yun(Vector2(500.0 + index * 30.0, 0.0), 3.0)
	game.enemy_manager.elapsed_time = Tuning.BOSS_START_TIME
	game.enemy_manager._process_boss_sequence(0.01)
	check(game.enemy_manager.boss_sequence_started(), "10:00 starts the boss sequence")
	check(is_equal_approx(game.enemy_manager.current_spawn_rate(), 0.0), "ordinary spawning stops at 10:00")
	check(game.enemy_manager.boss_prepare_remaining() == Tuning.BOSS_PREPARE_TIME, "boss sequence provides a three-second preparation window")
	var condensed_total := 0.0
	for pickup in game.pickup_manager.active_pickups:
		condensed_total += pickup.value
	check(is_equal_approx(condensed_total, 12.0) and game.pickup_manager.active_pickups.size() <= 5, "low-value dust is consolidated near the player without losing value")
	check(game.hud.get_node("BossAnnouncement").visible, "HUD announces the boss during preparation")

	game.enemy_manager._process_boss_sequence(Tuning.BOSS_PREPARE_TIME)
	var boss = game.enemy_manager.active_boss()
	check(is_instance_valid(boss), "Drowned Colossus spawns after preparation")
	check(is_equal_approx(boss.max_health, 12000.0) and boss.phase == 1, "boss begins phase one with 12000 health")
	var spawn_distance: float = boss.global_position.distance_to(game.player.global_position)
	check(spawn_distance >= 750.0 and spawn_distance <= 900.0, "boss spawns 750 to 900 pixels from the player")
	check(game.hud.get_node("BossPanel").visible and not game.hud.get_node("BossAnnouncement").visible, "boss health bar replaces the announcement")

	boss.global_position = Vector2.ZERO
	reset_player(game, Vector2(200.0, 0.0))
	boss.force_skill(&"fan")
	boss._physics_process(Tuning.BOSS_FAN_WARNING_PHASE_ONE - 0.01)
	check(is_equal_approx(game.player.health, 100.0), "Oversea Palm warning deals no early damage")
	boss._physics_process(0.02)
	check(is_equal_approx(game.player.health, 78.0), "phase-one Oversea Palm deals 22 damage inside its fan")

	boss.state = boss.State.CHASE
	boss.global_position = Vector2.ZERO
	reset_player(game, Vector2(300.0, 0.0))
	boss.force_skill(&"charge")
	boss._physics_process(Tuning.BOSS_CHARGE_WARNING_PHASE_ONE - 0.01)
	check(is_equal_approx(game.player.health, 100.0), "Tidal Charge warning deals no early damage")
	boss._physics_process(0.02)
	boss._physics_process(1.6)
	check(is_equal_approx(game.player.health, 72.0), "phase-one Tidal Charge deals 28 damage once along the locked path")

	boss.state = boss.State.CHASE
	boss.global_position = Vector2.ZERO
	reset_player(game, Vector2(700.0, 0.0))
	boss.health = boss.max_health * Tuning.BOSS_PHASE_TWO_RATIO + 1.0
	boss.take_damage(2.0)
	check(boss.phase == 2 and is_equal_approx(boss.move_speed, 72.0), "boss enters phase two at 60 percent health")
	check(boss.state_name() == &"summon_warning" and boss.summon_points.size() == 16, "phase two immediately warns twelve spirits and four beasts")
	var clearance_valid := true
	for point in boss.summon_points:
		clearance_valid = clearance_valid and point.distance_to(game.player.global_position) >= Tuning.BOSS_SUMMON_PLAYER_CLEARANCE - 0.01
	check(clearance_valid, "summon warnings never appear within 140 pixels of the player")
	boss._physics_process(Tuning.BOSS_SUMMON_WARNING + 0.01)
	check(game.enemy_manager.boss_summon_count() == 16, "first Drowned-Soul Surge creates sixteen minions")
	var summon = game.enemy_manager.active_enemies.filter(func(enemy): return enemy.is_boss_summon)[0]
	var expected_summon_health := Tuning.WANDERING_SPIRIT_MAX_HEALTH * 1.42 * 0.80
	check(not summon.drops_rewards and is_equal_approx(summon.max_health, expected_summon_health), "boss summons are rewardless and use 80 percent of minute-ten health")
	var pickups_before_summon_kill: int = game.pickup_manager.active_pickups.size()
	summon.take_damage(summon.health + 1.0)
	check(game.pickup_manager.active_pickups.size() == pickups_before_summon_kill, "boss summons drop no Dao-yun")
	for wave in 3:
		var points = game.enemy_manager.build_boss_summon_points(Vector2.ZERO, 16)
		game.enemy_manager.spawn_boss_minions(points)
	check(game.enemy_manager.boss_summon_count() == 48, "boss summon population stops at 48")
	check(game.enemy_manager.build_boss_summon_points(Vector2.ZERO, 16).is_empty(), "summoning pauses while the 48-minion cap is full")

	boss.battle_elapsed = Tuning.BOSS_ENRAGE_TIME - 0.1
	boss.state = boss.State.CHASE
	boss._physics_process(0.2)
	check(boss.enraged and is_equal_approx(boss._scaled_cooldown(10.0), 8.0), "boss enrages after 150 seconds and shortens cooldowns by 20 percent")
	boss.status_effects.clear()
	for index in 3:
		boss.add_element_status(&"frost", 4.5, 0.0, 3, 0, 0.12)
	check(boss.movement_multiplier() >= 0.85, "boss frost slow is capped at 15 percent")

	boss.take_damage(boss.health + 1.0)
	check(not game.battle_running, "boss death ends combat")
	check(game.hud.get_node("DefeatPanel").visible, "boss death opens the result panel")
	check("远征胜利" in game.hud.get_node("DefeatPanel/Center/Content/EndTitle").text, "result panel reports victory")

	game.queue_free()
	await process_frame
	paused = false
	if failures.is_empty():
		print("STAGE_EIGHT_SMOKE: ALL CHECKS PASSED")
		quit(0)
	else:
		print("STAGE_EIGHT_SMOKE: %d CHECK(S) FAILED" % failures.size())
		quit(1)
