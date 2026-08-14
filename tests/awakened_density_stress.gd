extends SceneTree

const MAIN_SCENE := preload("res://scenes/game/main.tscn")
const RouteCatalog = preload("res://data/jingwei_upgrade_catalog.gd")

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

func _run_route(route_index: int) -> void:
	var game = MAIN_SCENE.instantiate()
	root.add_child(game)
	await process_frame
	game.jingwei_build.select_route(route_index)
	game.enemy_manager.spawning_enabled = false
	game.enemy_manager.elapsed_time = 490.0
	_clear_enemies(game)
	game.player.max_health = 100000.0
	game.player.health = 100000.0
	var route_id: StringName = game.jingwei_build.primary_route
	for card_value in RouteCatalog.cards_for(route_id):
		var card := card_value as Dictionary
		game.jingwei_build.set_card_level_for_test(card["id"] as StringName, 4)
	game.jingwei_build.awakened[route_id] = true
	game.jingwei_build.set_general_level_for_test(&"general_haste", 4)
	game.jingwei_build.set_general_level_for_test(&"general_damage", 4)
	for index in 208:
		var angle := TAU * float(index) / 208.0
		var radius := 210.0 + float(index % 5) * 62.0
		var kind := &"corrupted_beast" if index % 3 == 0 else &"wandering_spirit"
		var enemy = game.enemy_manager.spawn_enemy(kind, angle, true)
		enemy.global_position = Vector2.from_angle(angle) * radius
		enemy.set_physics_process(false)
	var start_msec := Time.get_ticks_msec()
	var maximum_active_projectiles := 0
	for frame in 240:
		await physics_frame
		var active_projectiles := 0
		for feather in game.projectiles_root.get_children():
			if feather.is_active:
				active_projectiles += 1
		maximum_active_projectiles = maxi(maximum_active_projectiles, active_projectiles)
	var elapsed_msec := Time.get_ticks_msec() - start_msec
	_check(not game.player.is_dead, "%s remains stable with 208 enemies" % route_id)
	_check(maximum_active_projectiles > 0, "%s produces projectiles during the awakened stress run" % route_id)
	_check(elapsed_msec < 12000, "%s completes 240 physics frames within the stress budget" % route_id)
	print("STRESS_METRIC: route=%s frames=240 msec=%d max_projectiles=%d remaining_enemies=%d" % [
		route_id, elapsed_msec, maximum_active_projectiles, game.enemy_manager.active_enemies.size()
	])
	game.queue_free()
	await process_frame
	paused = false

func _run() -> void:
	seed(208208)
	for route_index in 3:
		await _run_route(route_index)
	if _failures.is_empty():
		print("AWAKENED_DENSITY_STRESS: ALL CHECKS PASSED")
		quit(0)
	else:
		print("AWAKENED_DENSITY_STRESS: %d CHECK(S) FAILED" % _failures.size())
		quit(1)
