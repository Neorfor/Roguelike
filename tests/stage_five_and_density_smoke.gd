extends SceneTree

const MAIN_SCENE := preload("res://scenes/game/main.tscn")
const GeneralCatalog = preload("res://data/general_upgrade_catalog.gd")
const Tuning = preload("res://data/combat_tuning.gd")

var _failures: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		_failures.append(message)
		push_error("FAIL: " + message)

func _general_count(options: Array[Dictionary]) -> int:
	var count := 0
	for option in options:
		if option["kind"] == &"general":
			count += 1
	return count

func _clear_enemies(game) -> void:
	for enemy in game.enemy_manager.active_enemies.duplicate():
		game.enemy_manager.remove_enemy_without_result_for_test(enemy)

func _run() -> void:
	seed(5050)
	var game = MAIN_SCENE.instantiate()
	root.add_child(game)
	await process_frame
	game.jingwei_build.select_route(0)
	game.battle_running = false
	game.enemy_manager.spawning_enabled = false

	_check(GeneralCatalog.cards().size() == 6, "the greybox general pool contains six cards")
	for card in GeneralCatalog.cards():
		_check((card["levels"] as Array).size() == 4, "%s contains four levels" % card["name"])

	var consecutive_without_general := 0
	for meditation in range(1, 25):
		var options: Array[Dictionary] = game.jingwei_build.build_options(meditation)
		var general_count := _general_count(options)
		_check(general_count <= 1, "meditation %d contains at most one general card" % meditation)
		if general_count == 0:
			consecutive_without_general += 1
		else:
			consecutive_without_general = 0
		_check(consecutive_without_general <= 2, "general-card absence never exceeds two meditations")

	var route_count_before: int = game.jingwei_build.route_upgrade_count
	var first_general: Dictionary = game.jingwei_build._general_candidates()[0]
	game.jingwei_build.apply_option(first_general)
	var second_general: Dictionary = game.jingwei_build._general_candidates()[0]
	game.jingwei_build.apply_option(second_general)
	_check(game.jingwei_build.route_upgrade_count == route_count_before, "general choices do not advance route awakening progress")
	var suppressed_options: Array[Dictionary] = game.jingwei_build.build_options(30)
	_check(_general_count(suppressed_options) == 0, "two consecutive general choices force a route-only meditation")

	game.jingwei_build.set_general_level_for_test(&"general_move", 4)
	game.jingwei_build.set_general_level_for_test(&"general_pickup", 4)
	game.jingwei_build.set_general_level_for_test(&"general_health", 4)
	_check(is_equal_approx(game.player.movement_speed_multiplier, 1.22), "御风 level four grants 22 percent movement speed")
	_check(is_equal_approx(game.player.pickup_radius, 207.0), "摄物 level four expands the 90-pixel radius by 130 percent")
	_check(is_equal_approx(game.player.pickup_speed_multiplier, 1.25), "摄物 level three and above accelerates attraction")
	_check(is_equal_approx(game.player.max_health, 150.0) and is_equal_approx(game.player.health, 150.0), "锻体 level four raises maximum health and heals the increase")

	game.jingwei_build.set_general_level_for_test(&"general_dao", 4)
	var dao_before: float = game.progression.current_dao_yun
	game._on_dao_yun_collected(3.0)
	_check(is_equal_approx(game.progression.current_dao_yun - dao_before, 4.05), "纳蕴 level four preserves fractional 35-percent dao-yun gain")

	game.jingwei_build.set_general_level_for_test(&"general_haste", 4)
	_check(is_equal_approx(game.feather_skill.attack_interval(), Tuning.FEATHER_ATTACK_INTERVAL / 1.20), "疾势 level four uses the documented attack-speed division")
	game.jingwei_build.set_general_level_for_test(&"general_damage", 4)
	var damage_target = game.enemy_manager.active_enemies[0]
	damage_target.max_health = 1000.0
	damage_target.health = 1000.0
	_check(is_equal_approx(game.feather_skill._general_damage(20.0, damage_target), 27.5), "破军 level four includes the full-health bonus without exponential stacking")

	game.jingwei_build.set_card_level_for_test(&"calamity_reaction", 1)
	damage_target.status_effects.clear()
	damage_target.add_element_status(&"lightning", 4.5, 0.0)
	damage_target.add_element_status(&"frost", 4.5, 0.0)
	var before_reaction: float = damage_target.health
	game.feather_skill.reaction_cooldowns.clear()
	game.feather_skill._try_element_reaction(damage_target)
	_check(is_equal_approx(before_reaction - damage_target.health, 16.5), "small elemental reaction uses 60 percent base damage, then the active general multiplier")

	for card in GeneralCatalog.cards():
		game.jingwei_build.set_general_level_for_test(card["id"] as StringName, 4)
	_check(game.jingwei_build._general_candidates().is_empty(), "all maxed general cards leave the candidate pool")

	var manager = game.enemy_manager
	manager.elapsed_time = 0.0
	manager._surge_active = false
	manager._recent_kill_times.clear()
	_check(is_equal_approx(manager.current_spawn_rate(), 1.40), "opening generation is 1.40 enemies per second")
	_check(manager.current_enemy_cap() == 80 and manager.current_edge_reserve() == 6, "opening density uses cap eighty and six edge reserves")
	manager.elapsed_time = 130.0
	_check(manager.current_enemy_cap() == 112 and is_equal_approx(manager.current_spawn_rate(), 2.20), "after two minutes cap and base rate rise together")
	manager.elapsed_time = 490.0
	_check(manager.current_enemy_cap() == 208 and manager.current_edge_reserve() == 14, "late combat reaches cap 208 and fourteen reserves per edge")

	manager.elapsed_time = 200.0
	manager._surge_active = false
	manager._recent_kill_times.clear()
	for index in 20:
		manager._recent_kill_times.append(196.0 + float(index) * 0.2)
	_check(is_equal_approx(manager.current_spawn_rate(), 4.40), "recent four-per-second clearing raises replacement rate to 4.4")

	_clear_enemies(game)
	manager.elapsed_time = 200.0
	manager._recent_kill_times.clear()
	manager._surge_active = false
	manager.spawning_enabled = true
	manager._physics_process(0.01)
	_check(manager._surge_active and manager.current_spawn_rate() >= 16.0, "a late full clear activates the sixteen-per-second refill surge")

	manager.elapsed_time = 500.0
	var scaled_enemy = manager.spawn_enemy(&"wandering_spirit", 0.0, true)
	_check(is_equal_approx(scaled_enemy.max_health, Tuning.WANDERING_SPIRIT_MAX_HEALTH * 1.36), "minute-eight enemies receive six steps of health growth")
	_check(scaled_enemy.approach_waypoint_offset.length() >= Tuning.ENEMY_APPROACH_WAYPOINT_MIN, "enemies approach through a wide waypoint before taking a contact slot")

	game.queue_free()
	await process_frame
	paused = false
	if _failures.is_empty():
		print("STAGE_FIVE_AND_DENSITY_SMOKE: ALL CHECKS PASSED")
		quit(0)
	else:
		print("STAGE_FIVE_AND_DENSITY_SMOKE: %d CHECK(S) FAILED" % _failures.size())
		for failure in _failures:
			print(" - ", failure)
		quit(1)
