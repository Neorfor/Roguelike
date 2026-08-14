extends SceneTree

const MAIN_SCENE := preload("res://scenes/game/main.tscn")
const Catalog = preload("res://data/jingwei_upgrade_catalog.gd")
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

func _clear_enemies(game) -> void:
	for enemy in game.enemy_manager.active_enemies.duplicate():
		game.enemy_manager.remove_enemy_without_result_for_test(enemy)

func _active_feathers(game) -> Array:
	var result: Array = []
	for feather in game.projectiles_root.get_children():
		if feather.is_active:
			result.append(feather)
	return result

func _release_feathers(game) -> void:
	for feather in _active_feathers(game):
		feather._release()

func _make_game(route_index: int):
	var game = MAIN_SCENE.instantiate()
	root.add_child(game)
	await process_frame
	_check(paused, "route picker pauses before route %d starts" % route_index)
	_check(game.jingwei_build.primary_route == &"", "no route is active before opening selection")
	_check(game.meditation_overlay.visible, "opening route picker is visible")
	game.jingwei_build.select_route(route_index)
	game.battle_running = false
	game.enemy_manager.spawning_enabled = false
	_clear_enemies(game)
	return game

func _finish_game(game) -> void:
	_release_feathers(game)
	game.queue_free()
	await process_frame
	paused = false

func _test_build_progression(game, route_id: StringName) -> void:
	var cards: Array = Catalog.cards_for(route_id)
	_check(cards.size() == 4, "%s contains exactly four route cards" % route_id)
	for card_value in cards:
		var card := card_value as Dictionary
		var card_id := card["id"] as StringName
		for expected_level in range(1, 5):
			game.jingwei_build.set_card_level_for_test(card_id, expected_level)
			_check(game.jingwei_build.level(card_id) == expected_level, "%s reaches level %d" % [card_id, expected_level])
	_check(game.jingwei_build.route_upgrade_count == 16, "%s records all sixteen route upgrades" % route_id)
	_check(game.jingwei_build.distinct_card_count() == 4, "%s records four distinct cards" % route_id)
	var options: Array[Dictionary] = game.jingwei_build.build_options(17)
	var awakening: Dictionary = {}
	for option in options:
		if option["kind"] == &"awakening":
			awakening = option
		_check(option["kind"] != &"card", "maxed route removes exhausted route cards")
	_check(not awakening.is_empty(), "maxed route still offers its awakening alongside eligible general cards")
	game.jingwei_build.apply_option(awakening)
	_check(game.jingwei_build.is_awakened(), "%s awakening applies" % route_id)
	var post_awakening: Array[Dictionary] = game.jingwei_build.build_options(18)
	var only_general := true
	for option in post_awakening:
		only_general = only_general and option["kind"] == &"general"
	_check(only_general and post_awakening.size() <= 1, "maxed awakened route leaves at most one general candidate")

func _test_awakening_guarantee() -> void:
	var game = await _make_game(0)
	game.jingwei_build.set_card_level_for_test(&"stone_edge", 4)
	game.jingwei_build.set_card_level_for_test(&"stone_will", 3)
	game.jingwei_build.set_card_level_for_test(&"stone_giant", 1)
	_check(game.jingwei_build.awakening_eligible(), "awakening unlocks at eight upgrades across at least three cards")
	var offered := false
	for meditation in range(1, 4):
		for option in game.jingwei_build.build_options(meditation):
			if option["kind"] == &"awakening":
				offered = true
	_check(offered, "eligible awakening is guaranteed within the next three meditations")
	await _finish_game(game)

func _test_stone_route() -> void:
	var game = await _make_game(0)
	_check(game.jingwei_build.primary_route == Catalog.ROUTE_STONE, "opening option one activates 衔石执念")
	var enemy = game.enemy_manager.spawn_enemy(&"wandering_spirit", 0.0, true)
	enemy.global_position = Vector2(220.0, 0.0)
	enemy.max_health = 1000.0
	enemy.health = 1000.0
	game.feather_skill.fire_round()
	var feathers := _active_feathers(game)
	_check(feathers.size() == 1, "衔石执念 fires one tracking feather per round")
	game.feather_skill.on_feather_hit(feathers[0], enemy)
	var mark: Dictionary = game.feather_skill._mark_for(enemy)
	_check(int(mark["layers"]) == 1, "stone feather hit adds one 填海印")
	_check(int(feathers[0].payload["pierce_count"]) == 2, "衔石执念 starts with two secondary pierce targets")
	_check(is_equal_approx(float(feathers[0].payload["pierce_distance"]), 300.0), "base stone pierce travels 300 pixels")
	game.jingwei_build.set_card_level_for_test(&"stone_edge", 4)
	game.jingwei_build.set_card_level_for_test(&"stone_giant", 4)
	game.jingwei_build.set_card_level_for_test(&"stone_persistence", 4)
	_check(game.feather_skill._stone_direct_damage(enemy) > Tuning.FEATHER_DAMAGE * 1.60, "stone damage cards and existing mark increase direct damage")
	_check(is_equal_approx(float(game.feather_skill._mark_for(enemy).get("remaining", 0.0)), 3.0), "existing base mark uses the three-second duration")
	_release_feathers(game)
	game.feather_skill.stone_marks[game.feather_skill._enemy_key(enemy)] = {"layers": 9, "remaining": 3.0, "hits": 9, "enemy": enemy, "sea_dry_cd": 0.0}
	game.jingwei_build.awakened[Catalog.ROUTE_STONE] = true
	game.feather_skill.fire_round()
	feathers = _active_feathers(game)
	var awakened_feather = feathers[feathers.size() - 1]
	_check(bool(awakened_feather.payload["critical"]), "full marks force the next stone feather to crit")
	_check(bool(awakened_feather.payload["guaranteed_critical"]), "full marks arm the shared 贯日 critical")
	_check(int(awakened_feather.payload["pierce_count"]) == 5, "maxed 衔山巨羽 pierces up to five secondary targets")
	game.feather_skill.on_feather_hit(awakened_feather, enemy)
	_check(int(game.feather_skill._mark_for(enemy)["layers"]) == 6, "贯日 consumes exactly three marks instead of executing the target")
	await _finish_game(game)

func _test_tide_route() -> void:
	var game = await _make_game(1)
	_check(game.jingwei_build.primary_route == Catalog.ROUTE_TIDE, "opening option two activates 分海羽潮")
	for index in 3:
		var enemy = game.enemy_manager.spawn_enemy(&"wandering_spirit", 0.0, true)
		enemy.global_position = Vector2(180.0 + index * 45.0, -45.0 + index * 45.0)
	game.feather_skill.fire_round()
	var feathers := _active_feathers(game)
	_check(feathers.size() == 2, "分海羽潮 starts with two 65%-coefficient feathers")
	_check(feathers[0].target != feathers[1].target, "base tide feathers prefer distinct targets")
	_check(is_equal_approx(feathers[0].damage, Tuning.FEATHER_DAMAGE * 0.65), "base tide coefficient is 65 percent")
	_release_feathers(game)
	game.jingwei_build.set_card_level_for_test(&"tide_edge", 4)
	game.jingwei_build.set_card_level_for_test(&"tide_count", 4)
	game.jingwei_build.set_card_level_for_test(&"tide_bounce", 4)
	game.jingwei_build.set_card_level_for_test(&"tide_speed", 4)
	game.feather_skill.normal_rounds = 2
	game.feather_skill.fire_round()
	feathers = _active_feathers(game)
	_check(feathers.size() == 7, "千羽分潮 level four fires seven feathers every third round")
	_check(int(feathers[0].payload["bounce_left"]) == 2, "回澜飞羽 level four grants two bounces")
	_check(game.feather_skill.attack_interval() < 0.60, "疾风振羽 level four shortens the attack interval")
	_release_feathers(game)
	game.jingwei_build.awakened[Catalog.ROUTE_TIDE] = true
	game.feather_skill.normal_rounds = 3
	game.feather_skill.fire_round()
	_check(game.feather_skill.tide_remaining > 2.3, "万羽填渊 starts a 2.4-second tide every fourth round")
	await _finish_game(game)

func _test_calamity_route() -> void:
	var game = await _make_game(2)
	_check(game.jingwei_build.primary_route == Catalog.ROUTE_CALAMITY, "opening option three activates 四劫灵羽")
	var enemy = game.enemy_manager.spawn_enemy(&"wandering_spirit", 0.0, true)
	enemy.global_position = Vector2(220.0, 0.0)
	enemy.max_health = 1000.0
	enemy.health = 1000.0
	var observed: Array[StringName] = []
	for round_index in 4:
		game.feather_skill.fire_round()
		var feathers := _active_feathers(game)
		var newest = feathers[feathers.size() - 1]
		observed.append(newest.payload["element"] as StringName)
		game.feather_skill.on_feather_hit(newest, enemy)
		newest._release()
	_check(observed == [&"lightning", &"frost", &"fire", &"poison"], "四劫灵羽 cycles 雷、霜、火、毒 in order")
	_check(enemy.active_status_types() == 4, "four elemental hits can coexist on one enemy")
	_check(enemy.movement_multiplier() < 1.0, "frost layers reduce enemy movement")
	_check(not game.feather_skill.combat_flashes.is_empty(), "base calamity cycle produces visible elemental area feedback")
	game.jingwei_build.set_card_level_for_test(&"calamity_refine", 4)
	game.jingwei_build.set_card_level_for_test(&"calamity_spread", 4)
	game.jingwei_build.set_card_level_for_test(&"calamity_reaction", 4)
	game.jingwei_build.set_card_level_for_test(&"calamity_cycle", 4)
	game.jingwei_build.awakened[Catalog.ROUTE_CALAMITY] = true
	game.feather_skill.completed_cycles = 1
	game.feather_skill.element_index = 3
	game.feather_skill.fire_round()
	var special_feathers := _active_feathers(game)
	var special = special_feathers[special_feathers.size() - 1]
	_check(bool(special.payload["special"]), "the eighth feather directly becomes 四劫归墟")
	_check(not bool(special.payload["cycle_echo"]), "the eighth-feather awakening suppresses the normal cycle echo")
	_check(is_equal_approx(special.damage, Tuning.FEATHER_DAMAGE * 1.60), "归墟羽 direct coefficient is 160 percent")
	await _finish_game(game)

func _run() -> void:
	seed(20260811)
	var opening_game = MAIN_SCENE.instantiate()
	root.add_child(opening_game)
	await process_frame
	_check(opening_game.jingwei_build.route_choice_active, "new run always opens mandatory route selection")
	_check(opening_game.meditation_overlay.buttons.size() == 3, "opening presents exactly three route choices")
	_check(is_equal_approx(opening_game.progression.current_dao_yun, 0.0), "opening route selection consumes no dao-yun")
	opening_game.jingwei_build.select_route(0)
	await _finish_game(opening_game)

	await _test_awakening_guarantee()
	await _test_stone_route()
	await _test_tide_route()
	await _test_calamity_route()

	for route in Catalog.ROUTES:
		var route_index: int = Catalog.ROUTES.find(route)
		var game = await _make_game(route_index)
		_test_build_progression(game, route["id"] as StringName)
		await _finish_game(game)

	if _failures.is_empty():
		print("STAGE_FOUR_SMOKE: ALL CHECKS PASSED")
		quit(0)
	else:
		print("STAGE_FOUR_SMOKE: %d CHECK(S) FAILED" % _failures.size())
		for failure in _failures:
			print(" - ", failure)
		quit(1)
