extends SceneTree

const MAIN_SCENE := preload("res://scenes/game/main.tscn")
const Catalog = preload("res://data/jingwei_upgrade_catalog.gd")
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

func make_game(route_index: int):
	var game = MAIN_SCENE.instantiate()
	root.add_child(game)
	await process_frame
	game.jingwei_build.select_route(route_index)
	game.battle_running = false
	game.enemy_manager.spawning_enabled = false
	for enemy in game.enemy_manager.active_enemies.duplicate():
		game.enemy_manager.remove_enemy_without_result_for_test(enemy)
	return game

func spawn_test_enemy(game, position: Vector2, health := 1000.0):
	var enemy = game.enemy_manager.spawn_enemy(&"wandering_spirit", 0.0, true)
	enemy.global_position = position
	enemy.max_health = health
	enemy.health = health
	return enemy

func release_feathers(game) -> void:
	for feather in game.projectiles_root.get_children():
		if feather.is_active:
			feather._release()

func finish_game(game) -> void:
	release_feathers(game)
	game.queue_free()
	await process_frame
	paused = false

func test_stone() -> void:
	var game = await make_game(0)
	var primary = spawn_test_enemy(game, Vector2(180.0, 0.0))
	var second = spawn_test_enemy(game, Vector2(260.0, 0.0))
	var third = spawn_test_enemy(game, Vector2(340.0, 0.0))
	game.feather_skill.fire_round()
	var feather = game.projectiles_root.get_children().filter(func(value): return value.is_active)[0]
	game.feather_skill.on_feather_hit(feather, primary)
	feather.global_position = primary.global_position
	feather.direction = Vector2.RIGHT
	feather._begin_pierce(primary)
	feather._physics_process(0.12)
	check(feather.is_active, "stone feather remains active after losing its homing target and enters the pierce segment")
	feather._physics_process(0.12)
	check(second.health < second.max_health and third.health < third.max_health, "base stone pierce damages two aligned secondary targets")
	check(int(game.feather_skill._mark_for(second)["layers"]) == 0, "secondary pierce targets do not gain 填海印")
	var nearest = spawn_test_enemy(game, Vector2(100.0, 60.0))
	game.feather_skill.locked_target = third
	check(game.feather_skill._stone_target(520.0) == nearest, "stone route reacquires the nearest visible enemy on every attack")
	nearest.global_position = Vector2(2000.0, 0.0)
	check(game.feather_skill._stone_target(2500.0) != nearest, "offscreen stone target is dropped immediately instead of causing an attack pause")
	var f10_event := InputEventKey.new()
	f10_event.keycode = KEY_F10
	f10_event.pressed = true
	game.battle_running = true
	game._unhandled_input(f10_event)
	game.battle_running = false
	check(game.jingwei_build.awakening_eligible(), "F10 grants awakening eligibility")
	var forced_options = game.jingwei_build.build_options(1)
	check(forced_options.any(func(option): return option.get("kind", &"") == &"awakening"), "the meditation after F10 always offers awakening")
	check("觉醒就绪" in game.hud.get_node("Margin/BattleInfo/BuildLabel").text, "HUD confirms that the F10 shortcut took effect")
	await finish_game(game)

func test_calamity() -> void:
	var game = await make_game(2)
	var primary = spawn_test_enemy(game, Vector2(180.0, 0.0))
	var near_a = spawn_test_enemy(game, Vector2(220.0, 0.0))
	var near_b = spawn_test_enemy(game, Vector2(230.0, 15.0))
	game.feather_skill._apply_frost_ring(primary.global_position, 60.0, primary)
	check(near_a.status_layers(&"frost") == 1, "frost feather applies frost in a 60-pixel ring")
	game.feather_skill._apply_fire_burst(primary.global_position, 70.0, primary)
	check(near_a.health < near_a.max_health and near_a.status_layers(&"fire") == 1, "fire feather deals area damage and applies burn")
	game.feather_skill._create_poison_cloud(primary.global_position, primary)
	game.feather_skill._process_poison_clouds(0.1)
	check(near_b.status_layers(&"poison") == 1, "poison cloud applies one poison layer per target")
	game.feather_skill._process_poison_clouds(0.1)
	check(near_b.status_layers(&"poison") == 1, "the same poison cloud cannot stack poison twice")
	near_a.global_position = Vector2(1000.0, 0.0)
	near_b.global_position = Vector2(1000.0, 100.0)
	var contagion_target = spawn_test_enemy(game, primary.global_position + Vector2(160.0, 0.0))
	primary.status_effects.clear()
	primary.add_element_status(&"poison", 6.0, 1.0)
	game.jingwei_build.set_card_level_for_test(&"calamity_spread", 1)
	game.feather_skill._spread_statuses(primary)
	check(contagion_target.status_layers(&"poison") == 1, "level-one calamity contagion reaches 160 pixels after the 30-percent range increase")
	primary.status_effects.clear()
	primary.add_element_status(&"lightning", 4.5, 0.0)
	primary.add_element_status(&"frost", 4.5, 0.0)
	var before: float = primary.health
	game.feather_skill.reaction_cooldowns.clear()
	game.feather_skill._try_element_reaction(primary)
	check(is_equal_approx(before - primary.health, Tuning.FEATHER_DAMAGE * 0.50), "two elements trigger the base 50-percent small calamity without a card")
	game.jingwei_build.awakened[Catalog.ROUTE_CALAMITY] = true
	game.feather_skill.completed_cycles = 1
	game.feather_skill.element_index = 3
	game.feather_skill.fire_round()
	var special = game.projectiles_root.get_children().filter(func(value): return value.is_active)[0]
	check(bool(special.payload["special"]), "the second cycle's eighth feather is the awakening feather")
	check(game.feather_skill.completed_cycles == 0 and game.feather_skill.element_index == 0, "awakening restarts the cycle at lightning")
	await finish_game(game)

func _run() -> void:
	seed(20260812)
	await test_stone()
	await test_calamity()
	if failures.is_empty():
		print("ROUTE_REWORK_SMOKE: ALL CHECKS PASSED")
		quit(0)
	else:
		print("ROUTE_REWORK_SMOKE: %d CHECK(S) FAILED" % failures.size())
		quit(1)
