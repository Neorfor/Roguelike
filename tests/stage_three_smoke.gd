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

func _clear_enemies(game) -> void:
	var snapshot: Array = game.enemy_manager.active_enemies.duplicate()
	for enemy in snapshot:
		game.enemy_manager.remove_enemy_without_result_for_test(enemy)

func _clear_pickups(game) -> void:
	var snapshot: Array = game.pickup_manager.active_pickups.duplicate()
	for pickup in snapshot:
		game.pickup_manager.remove_pickup_without_collect_for_test(pickup)

func _run() -> void:
	seed(20260811)
	var game = MAIN_SCENE.instantiate()
	root.add_child(game)
	await process_frame
	game.jingwei_build.select_route(0)
	await physics_frame
	game.battle_running = false
	game.enemy_manager.spawning_enabled = false
	_clear_enemies(game)

	_check(game.pickup_manager.pool.total_created >= 32, "dao-yun pickup pool is prewarmed")
	_check(is_equal_approx(game.player.pickup_radius, 90.0), "player starts with a 90-pixel pickup radius")
	_check(is_equal_approx(game.progression.requirement_for(0), 25.0), "first meditation requires 25 dao-yun")
	_check(is_equal_approx(game.progression.requirement_for(1), 35.0), "second meditation requires 35 dao-yun")
	_check(is_equal_approx(game.progression.requirement_for(20), 270.0), "twenty-first meditation requires 270 dao-yun")

	var spirit = game.enemy_manager.spawn_enemy(&"wandering_spirit", 0.0, true)
	spirit.global_position = Vector2(70.0, 0.0)
	spirit.health = 1.0
	var kills_before: int = game.kills
	spirit.take_damage(1.0)
	_check(game.kills == kills_before + 1, "killing a wandering spirit increments kills")
	_check(game.pickup_manager.active_pickups.size() == 1, "wandering spirit drops exactly one dao-yun dust")
	_check(
		is_equal_approx(game.pickup_manager.active_pickups[0].value, Tuning.DAO_YUN_DUST_VALUE),
		"dao-yun dust is worth three points"
	)
	await _wait_physics(12)
	_check(game.pickup_manager.active_pickups.is_empty(), "nearby dao-yun attracts and is collected")
	_check(is_equal_approx(game.progression.current_dao_yun, 3.0), "collected dust adds three dao-yun")
	_check(game.pickup_manager.pool.available_count() >= 1, "collected pickup returns to its pool")

	var recycled_spirit = game.enemy_manager.spawn_enemy(&"wandering_spirit", 0.0, true)
	var pickups_before_recycle: int = game.pickup_manager.active_pickups.size()
	kills_before = game.kills
	game.enemy_manager.release_enemy_for_test(recycled_spirit, false)
	_check(game.kills == kills_before, "distance-style recycling does not increment kills")
	_check(
		game.pickup_manager.active_pickups.size() == pickups_before_recycle,
		"recycled enemies do not drop dao-yun"
	)

	var beast = game.enemy_manager.spawn_enemy(&"corrupted_beast", 0.0, true)
	beast.global_position = Vector2(220.0, 0.0)
	beast.health = 1.0
	var pickups_before_beast: int = game.pickup_manager.active_pickups.size()
	beast.take_damage(1.0)
	var beast_drop_count: int = game.pickup_manager.active_pickups.size() - pickups_before_beast
	_check(beast_drop_count >= 1 and beast_drop_count <= 2, "corrupted beast drops one dust plus at most one bonus dust")
	_clear_pickups(game)

	seed(123456)
	var bonus_count := 0
	for roll in 1000:
		if game._should_drop_beast_bonus():
			bonus_count += 1
	_check(bonus_count >= 300 and bonus_count <= 400, "corrupted-beast bonus drop rate is approximately 35 percent")

	var attraction_pickup = game.pickup_manager.spawn_dao_yun(Vector2(85.0, 0.0), 3.0)
	var attraction_distance_before: float = attraction_pickup.global_position.distance_to(game.player.global_position)
	await _wait_physics(4)
	_check(
		attraction_pickup.global_position.distance_to(game.player.global_position) < attraction_distance_before,
		"pickup inside 90 pixels moves toward the player"
	)
	await _wait_physics(10)
	_check(is_equal_approx(game.progression.current_dao_yun, 6.0), "a second collected dust accumulates correctly")

	var far_pickup = game.pickup_manager.spawn_dao_yun(Vector2(1600.0, 1600.0), 3.0)
	far_pickup._offscreen_time = Tuning.PICKUP_FAR_ATTRACTION_DELAY - 0.02
	var far_distance_before: float = far_pickup.global_position.distance_to(game.player.global_position)
	await _wait_physics(3)
	_check(far_pickup.is_far_attracting, "off-screen pickup enters far-attraction after ten seconds")
	_check(
		far_pickup.global_position.distance_to(game.player.global_position) < far_distance_before,
		"far-attracting pickup moves toward the player"
	)
	game.pickup_manager.remove_pickup_without_collect_for_test(far_pickup)

	var pickup_created_before: int = game.pickup_manager.pool.total_created
	var pooled_pickup = game.pickup_manager.spawn_dao_yun(Vector2(300.0, 0.0), 3.0)
	game.pickup_manager.remove_pickup_without_collect_for_test(pooled_pickup)
	var reacquired_pickup = game.pickup_manager.spawn_dao_yun(Vector2(300.0, 0.0), 3.0)
	_check(game.pickup_manager.pool.total_created == pickup_created_before, "dao-yun pickup reuses a pooled instance")
	game.pickup_manager.remove_pickup_without_collect_for_test(reacquired_pickup)

	var paused_enemy = game.enemy_manager.spawn_enemy(&"wandering_spirit", 0.0, true)
	paused_enemy.global_position = Vector2(320.0, 0.0)
	var paused_pickup = game.pickup_manager.spawn_dao_yun(Vector2(80.0, 0.0), 3.0)
	game._fire_feather()
	var paused_feather
	for feather in game.projectiles_root.get_children():
		if feather.is_active:
			paused_feather = feather
			break
	var enemy_position_before_pause: Vector2 = paused_enemy.global_position
	var pickup_position_before_pause: Vector2 = paused_pickup.global_position
	var feather_position_before_pause: Vector2 = paused_feather.global_position
	var player_position_before_pause: Vector2 = game.player.global_position
	Input.action_press("move_right")
	game.progression.add_dao_yun(54.0)
	_check(game.progression.thresholds_crossed == 2, "a large gain can cross two meditation thresholds")
	_check(game.progression.pending_choices == 2, "two crossed thresholds queue two choices")
	_check(is_equal_approx(game.progression.current_dao_yun, 0.0), "exact multi-level gain leaves zero overflow")
	_check(paused, "meditation pauses the scene tree")
	_check(game.meditation_overlay.visible, "meditation overlay opens when a threshold is reached")
	_check(game.progression.current_options.size() == 3, "meditation presents exactly three options")
	var option_ids: Dictionary = {}
	for option in game.progression.current_options:
		option_ids[option["id"]] = true
	_check(option_ids.size() == 3, "the three meditation options are unique")
	await _wait_physics(10)
	Input.action_release("move_right")
	_check(game.player.global_position == player_position_before_pause, "player movement stops during meditation")
	_check(paused_enemy.global_position == enemy_position_before_pause, "enemy movement stops during meditation")
	_check(paused_feather.global_position == feather_position_before_pause, "projectile movement stops during meditation")
	_check(paused_pickup.global_position == pickup_position_before_pause, "pickup movement stops during meditation")

	game.meditation_overlay.buttons[0].emit_signal("pressed")
	_check(game.progression.completed_meditations == 1, "choosing a card completes one meditation")
	_check(game.progression.choice_history.size() == 1, "selected card is recorded")
	_check(paused, "queued second meditation keeps combat paused")
	_check(game.meditation_overlay.visible, "queued second meditation opens immediately")
	game.meditation_overlay.buttons[1].emit_signal("pressed")
	_check(game.progression.completed_meditations == 2, "second queued choice completes normally")
	_check(not paused, "combat resumes after all queued choices are resolved")
	_check(not game.meditation_overlay.visible, "meditation overlay closes after the final choice")

	game.progression.add_dao_yun(50.0)
	_check(game.progression.pending_choices == 1, "third threshold queues one meditation")
	_check(is_equal_approx(game.progression.current_dao_yun, 5.0), "dao-yun overflow is preserved")
	game.meditation_overlay.buttons[2].emit_signal("pressed")
	_check(game.progression.completed_meditations == 3, "third meditation completes through the UI button")
	_check(is_equal_approx(game.hud.dao_yun_bar.value, 5.0), "HUD reflects preserved dao-yun overflow")
	_check(game.progression.choice_history.size() == 3, "all three test-card selections remain recorded")

	game.enemy_manager.remove_enemy_without_result_for_test(paused_enemy)
	game.pickup_manager.remove_pickup_without_collect_for_test(paused_pickup)
	paused = false
	game.queue_free()
	await process_frame
	var restarted_game = MAIN_SCENE.instantiate()
	root.add_child(restarted_game)
	await process_frame
	restarted_game.jingwei_build.select_route(0)
	_check(is_equal_approx(restarted_game.progression.current_dao_yun, 0.0), "restarting resets dao-yun to zero")
	_check(restarted_game.progression.completed_meditations == 0, "restarting resets meditation count")
	_check(restarted_game.progression.choice_history.is_empty(), "restarting clears recorded test-card choices")
	restarted_game.queue_free()

	if _failures.is_empty():
		print("STAGE_THREE_SMOKE: ALL CHECKS PASSED")
		quit(0)
	else:
		print("STAGE_THREE_SMOKE: %d CHECK(S) FAILED" % _failures.size())
		for failure in _failures:
			print(" - ", failure)
		quit(1)
