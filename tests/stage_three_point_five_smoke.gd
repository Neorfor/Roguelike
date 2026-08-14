extends SceneTree

const MAIN_SCENE := preload("res://scenes/game/main.tscn")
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

func _wait_physics(frame_count: int) -> void:
	for frame in frame_count:
		await physics_frame

func _run() -> void:
	seed(3500)
	var game = MAIN_SCENE.instantiate()
	root.add_child(game)
	await process_frame
	_check(paused, "opening route selection pauses combat")
	game.jingwei_build.select_route(0)
	game.battle_running = false

	var initial_counts: Array[int] = game.enemy_manager.sector_counts()
	_check(game.enemy_manager.active_enemies.size() == 24, "opening creates twenty-four enemies")
	_check(initial_counts == [6, 6, 6, 6], "opening distributes exactly six enemies to every screen side")
	var offsets_valid := true
	for enemy in game.enemy_manager.active_enemies:
		offsets_valid = offsets_valid and enemy.approach_offset.length() >= Tuning.ENEMY_APPROACH_OFFSET_MIN
		enemy.set_physics_process(false)
	_check(offsets_valid, "spawned enemies receive persistent nonzero approach offsets")

	var north_snapshot: Array = []
	for enemy in game.enemy_manager.active_enemies:
		if game.enemy_manager._sector_for_position(enemy.global_position) == 0:
			north_snapshot.append(enemy)
	for enemy in north_snapshot:
		game.enemy_manager.remove_enemy_without_result_for_test(enemy)
	_check(game.enemy_manager.sector_counts()[0] == 0, "test creates a fully empty north side")
	game.enemy_manager._spawn_tokens = 6.0
	game.enemy_manager._physics_process(0.01)
	game.enemy_manager._physics_process(0.01)
	var refilled_counts: Array[int] = game.enemy_manager.edge_reserve_counts()
	_check(refilled_counts[0] >= 6, "spawn budget sends the next available enemies to the emptied edge")
	_check(game.enemy_manager.effective_enemy_count() <= Tuning.STAGE_TWO_ENEMY_CAP, "quota refill respects the global enemy cap")

	for attempt in 80:
		game.enemy_manager.spawn_enemy(&"wandering_spirit")
	_check(game.enemy_manager.effective_enemy_count() == Tuning.STAGE_TWO_ENEMY_CAP, "manual spawn pressure stops exactly at the eighty-enemy cap")
	game.enemy_manager.elapsed_time = 130.0
	_check(game.enemy_manager.current_enemy_cap() == 112, "the opening eighty cap expands after two minutes")
	game.enemy_manager.elapsed_time = 490.0
	_check(game.enemy_manager.current_enemy_cap() == 208, "late combat expands to the 208-enemy safety cap")

	game.queue_free()
	await process_frame
	paused = false
	if _failures.is_empty():
		print("STAGE_THREE_POINT_FIVE_SMOKE: ALL CHECKS PASSED")
		quit(0)
	else:
		print("STAGE_THREE_POINT_FIVE_SMOKE: %d CHECK(S) FAILED" % _failures.size())
		quit(1)
