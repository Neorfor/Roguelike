extends SceneTree

const MAIN_SCENE := preload("res://scenes/game/main.tscn")
const Tuning = preload("res://data/combat_tuning.gd")
const Catalog = preload("res://data/jingwei_upgrade_catalog.gd")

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

func dictionary_sum(values: Dictionary) -> float:
	var total := 0.0
	for value in values.values():
		total += float(value)
	return total

func _run() -> void:
	seed(7007)
	var game = MAIN_SCENE.instantiate()
	root.add_child(game)
	await process_frame
	game.jingwei_build.select_route(0)
	game.battle_running = false
	game.enemy_manager.spawning_enabled = false
	clear_enemies(game)

	var spirit = game.enemy_manager.spawn_enemy(&"wandering_spirit", 0.0, true)
	spirit.max_health = 100.0
	spirit.health = 100.0
	spirit.take_damage(20.0, &"stone_direct")
	check(is_equal_approx(game.combat_stats.total_damage, 20.0), "combat stats records actual enemy health lost")
	check(is_equal_approx(float(game.combat_stats.damage_by_target.get("ordinary", 0.0)), 20.0), "damage is classified by ordinary target")
	check(is_equal_approx(float(game.combat_stats.damage_by_source.get("stone_direct", 0.0)), 20.0), "damage is classified by source category")

	game.player.health = 100.0
	game.player._invulnerability_remaining = 0.0
	game.player.take_damage(18.0, Vector2.LEFT)
	check(game.combat_stats.player_hit_count == 1 and is_equal_approx(game.combat_stats.player_damage_taken, 18.0), "player hit count and actual damage taken are recorded")
	check(is_equal_approx(game.combat_stats.minimum_health, 82.0), "minimum player health is tracked")

	game.enemy_manager.elapsed_time = 123.0
	game.progression.option_chosen.emit({"id": &"stone_edge", "name": "石锐穿骨", "kind": &"card"}, 1)
	game.progression.option_chosen.emit(Catalog.awakening_option(Catalog.ROUTE_STONE), 2)
	check(game.combat_stats.meditations.size() == 2, "meditation history records every selected option")
	check(is_equal_approx(game.combat_stats.awakening_time, 123.0), "awakening time is recorded from combat time")

	var manager = game.enemy_manager
	manager.elapsed_time = 200.0
	manager._recent_kill_times.clear()
	for index in 30:
		manager._recent_kill_times.append(196.0 + float(index) * 0.1)
	game.player.health = game.player.max_health * 0.29
	manager._surge_active = true
	check(is_equal_approx(manager.current_spawn_rate(), 2.60), "below 30 percent health disables kill response and surge acceleration")
	check(manager.density_protection_state() == &"low_health", "HUD state reports low-health protection")

	game.player.health = game.player.max_health
	manager._recent_kill_times.clear()
	manager._surge_active = false
	manager._high_pressure_time = Tuning.SPAWN_HIGH_PRESSURE_TIME
	check(is_equal_approx(manager.current_spawn_rate(), 1.95), "eight seconds above 90 percent capacity reduces generation by 25 percent")
	check(manager.density_protection_state() == &"high_pressure", "HUD state reports high-pressure throttling")

	manager._high_pressure_time = 0.0
	manager._full_pressure_time = 0.0
	manager._spawn_paused_by_cap = false
	manager._update_density_protection(Tuning.SPAWN_FULL_PRESSURE_TIME, manager.current_enemy_cap())
	check(manager._spawn_paused_by_cap and is_equal_approx(manager.current_spawn_rate(), 0.0), "fifteen seconds at the cap pauses ordinary generation")
	manager._update_density_protection(0.1, floori(manager.current_enemy_cap() * Tuning.SPAWN_FULL_RECOVERY_RATIO))
	check(not manager._spawn_paused_by_cap, "generation resumes after population falls to 75 percent of the cap")

	game.combat_stats._physics_process(1.0 / 60.0)
	var live: Dictionary = game.combat_stats.live_summary()
	check(int(live["peak_ordinary_enemies"]) >= 1 and float(live["minimum_fps"]) > 0.0, "live stats track object peaks and frame rate")
	var final_summary: Dictionary = game.combat_stats.finalize_run(false)
	check(final_summary["result"] == "defeat" and not game.combat_stats.last_export_path.is_empty(), "finalizing a run produces a result and export path")
	check(FileAccess.file_exists(game.combat_stats.last_export_path), "combat statistics are exported to JSON")
	var json_text := FileAccess.get_file_as_string(game.combat_stats.last_export_path)
	var parsed = JSON.parse_string(json_text)
	check(parsed is Dictionary and parsed.has("damage_by_source") and parsed.has("meditation_history"), "exported JSON is readable and contains damage and progression data")
	check(is_equal_approx(dictionary_sum(game.combat_stats.damage_by_source), game.combat_stats.total_damage), "damage categories sum exactly to total damage")

	game.queue_free()
	await process_frame
	paused = false
	if failures.is_empty():
		print("STAGE_SEVEN_SMOKE: ALL CHECKS PASSED")
		quit(0)
	else:
		print("STAGE_SEVEN_SMOKE: %d CHECK(S) FAILED" % failures.size())
		quit(1)
