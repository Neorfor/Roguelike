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

func test_first_event(game) -> void:
	var manager = game.enemy_manager
	manager.elapsed_time = Tuning.BONE_DEMON_FIRST_EVENT_TIME
	manager._process_elite_events()
	var elite = manager.active_elite()
	check(is_instance_valid(elite), "first Bone-Sinking Demon spawns at 2:30")
	check(is_equal_approx(elite.max_health, 1200.0), "first elite has 1200 health")
	check(elite.is_persistent and is_equal_approx(elite.control_duration_multiplier, 0.5), "elite cannot be recycled by distance and has 50 percent control duration")
	manager._surge_active = false
	manager._recent_kill_times.clear()
	check(is_equal_approx(manager.current_spawn_rate(), 2.64), "elite presence increases the minute-two ordinary spawn rate by 20 percent")

func test_quake(game) -> void:
	var elite = game.enemy_manager.active_elite()
	elite.global_position = Vector2.ZERO
	game.player.global_position = Vector2(70.0, 0.0)
	game.player.health = 100.0
	game.player._invulnerability_remaining = 0.0
	elite.force_quake_ready()
	elite._physics_process(0.01)
	check(elite.state_name() == &"warning", "elite stops and enters the 0.85-second quake warning")
	var warning_health: float = game.player.health
	elite._physics_process(Tuning.BONE_DEMON_QUAKE_WARNING - 0.01)
	check(is_equal_approx(game.player.health, warning_health), "warning circle deals no early damage")
	elite._physics_process(0.02)
	check(is_equal_approx(game.player.health, 76.0), "inner quake deals exactly 24 damage")
	game.player._invulnerability_remaining = 0.0
	elite._physics_process(Tuning.BONE_DEMON_QUAKE_EXPANSION)
	check(is_equal_approx(game.player.health, 76.0), "inner and outer portions of one quake cannot damage twice")

func test_outer_wave(game) -> void:
	var elite = game.enemy_manager.active_elite()
	elite.state = elite.State.WARNING
	elite._state_remaining = 0.0
	elite._quake_hit_done = false
	game.player.global_position = Vector2(180.0, 0.0)
	game.player.health = 100.0
	game.player._invulnerability_remaining = 0.0
	elite._physics_process(0.01)
	check(is_equal_approx(game.player.health, 100.0), "player outside inner radius avoids the center explosion")
	elite._physics_process(Tuning.BONE_DEMON_QUAKE_EXPANSION)
	check(is_equal_approx(game.player.health, 76.0), "expanding outer wave damages a player in its path")

func test_delayed_second_event(game) -> void:
	var manager = game.enemy_manager
	var first = manager.active_elite()
	manager.elapsed_time = Tuning.BONE_DEMON_SECOND_EVENT_TIME
	manager._process_elite_events()
	check(manager.elite_event_index() == 1 and manager.active_elite() == first, "second event waits while the first elite remains alive")
	first.take_damage(first.health + 1.0)
	check(not manager.has_active_elite(), "first elite death clears the active elite slot")
	var pickup = game.pickup_manager.active_pickups.back()
	check(is_equal_approx(pickup.value, 75.0), "elite death drops one 75-point Dao-yun essence")
	var ready_time: float = manager._second_elite_ready_time
	check(is_equal_approx(ready_time, 310.0), "delayed second event is scheduled ten seconds after the first elite dies")
	manager.elapsed_time = ready_time - 0.1
	manager._process_elite_events()
	check(not manager.has_active_elite(), "enhanced elite does not spawn before the ten-second delay")
	manager.elapsed_time = ready_time
	manager._process_elite_events()
	var enhanced = manager.active_elite()
	check(is_instance_valid(enhanced) and enhanced.enhanced, "second event spawns the enhanced elite")
	check(is_equal_approx(enhanced.max_health, 1500.0), "enhanced elite has 25 percent more health")
	check(is_equal_approx(enhanced.quake_cooldown(), 4.5), "enhanced elite uses the 4.5-second quake cooldown")
	check(manager.elite_event_index() == 2, "both elite events are marked complete")

func _run() -> void:
	seed(6006)
	var game = MAIN_SCENE.instantiate()
	root.add_child(game)
	await process_frame
	game.jingwei_build.select_route(0)
	game.battle_running = false
	game.enemy_manager.spawning_enabled = false
	clear_enemies(game)
	await test_first_event(game)
	await test_quake(game)
	await test_outer_wave(game)
	await test_delayed_second_event(game)
	game.queue_free()
	await process_frame
	paused = false
	if failures.is_empty():
		print("STAGE_SIX_SMOKE: ALL CHECKS PASSED")
		quit(0)
	else:
		print("STAGE_SIX_SMOKE: %d CHECK(S) FAILED" % failures.size())
		quit(1)
