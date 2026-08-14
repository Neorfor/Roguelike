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

func _release_all(game, killed := false) -> void:
	var snapshot: Array = game.enemy_manager.active_enemies.duplicate()
	for enemy in snapshot:
		if killed:
			game.enemy_manager.release_enemy_for_test(enemy, true)
		else:
			game.enemy_manager.remove_enemy_without_result_for_test(enemy)

func _run() -> void:
	var game = MAIN_SCENE.instantiate()
	root.add_child(game)
	await process_frame
	game.jingwei_build.select_route(0)
	await physics_frame
	game.battle_running = false
	game.enemy_manager.spawning_enabled = false
	_release_all(game, false)

	_check(
		game.enemy_manager.get_pool_total_created(&"wandering_spirit") >= 12,
		"wandering-spirit pool is independently prewarmed"
	)
	_check(
		game.enemy_manager.get_pool_total_created(&"corrupted_beast") >= 4,
		"corrupted-beast pool is independently prewarmed"
	)
	_check(game.projectile_pool.total_created >= 12, "projectile pool is independently prewarmed")

	var beast = game.enemy_manager.spawn_enemy(&"corrupted_beast", 0.0, true)
	beast.global_position = Vector2(300.0, 0.0)
	beast.force_lunge_ready()
	await physics_frame
	_check(is_equal_approx(beast.max_health, 126.0), "corrupted beast has 126 health")
	_check(is_equal_approx(beast.move_speed, 115.0), "corrupted beast has 115 movement speed")
	_check(beast.state_name() == &"aim", "corrupted beast enters its 0.65-second aim state")
	_check(game.enemy_manager.active_lunge_slots() == 1, "aiming beast reserves a lunge slot")
	var locked_direction: Vector2 = beast._lunge_direction
	game.player.global_position = Vector2(0.0, 160.0)
	await _wait_physics(30)
	_check(beast.state_name() == &"aim", "lunge warning remains active before 0.65 seconds")
	_check(beast._lunge_direction.is_equal_approx(locked_direction), "warning direction locks when aiming begins")
	await _wait_physics(12)
	_check(beast.state_name() == &"lunge", "beast lunges after the warning completes")
	_check(beast._lunge_direction.is_equal_approx(locked_direction), "lunge does not steer toward the moved player")
	_release_all(game, false)

	game.player.global_position = Vector2.ZERO
	var damage_beast = game.enemy_manager.spawn_enemy(&"corrupted_beast", 0.0, true)
	damage_beast.global_position = Vector2(-30.0, 0.0)
	damage_beast.state = damage_beast.State.LUNGE
	damage_beast._state_remaining = 0.10
	damage_beast._lunge_direction = Vector2.RIGHT
	damage_beast._lunge_hit_done = false
	var health_before: float = game.player.health
	await physics_frame
	_check(
		is_equal_approx(game.player.health, health_before - Tuning.CORRUPTED_BEAST_LUNGE_DAMAGE),
		"corrupted-beast lunge deals 18 damage"
	)
	_release_all(game, false)
	await _wait_physics(30)
	var contact_beast = game.enemy_manager.spawn_enemy(&"corrupted_beast", 0.0, true)
	contact_beast.global_position = game.player.global_position
	health_before = game.player.health
	await physics_frame
	_check(
		is_equal_approx(game.player.health, health_before - Tuning.CORRUPTED_BEAST_CONTACT_DAMAGE),
		"corrupted-beast chase contact deals 12 damage"
	)
	_release_all(game, false)
	await _wait_physics(30)
	var chase_beast = game.enemy_manager.spawn_enemy(&"corrupted_beast", 0.0, true)
	chase_beast.global_position = Vector2(600.0, 0.0)
	var chase_distance_before: float = chase_beast.global_position.distance_to(game.player.global_position)
	await _wait_physics(30)
	_check(
		chase_beast.global_position.distance_to(game.player.global_position) < chase_distance_before - 45.0,
		"corrupted beast chases the player at its configured speed"
	)
	_release_all(game, false)

	var lunge_test_beasts: Array = []
	for index in 4:
		var test_beast = game.enemy_manager.spawn_enemy(&"corrupted_beast", float(index), true)
		test_beast.global_position = Vector2.from_angle(TAU * float(index) / 4.0) * 300.0
		test_beast.force_lunge_ready()
		lunge_test_beasts.append(test_beast)
	await physics_frame
	var aiming_count := 0
	for test_beast in lunge_test_beasts:
		if test_beast.state_name() == &"aim":
			aiming_count += 1
	_check(aiming_count == 3, "only three corrupted beasts may aim/lunge concurrently")
	_check(game.enemy_manager.active_lunge_slots() == 3, "lunge reservation limit is enforced centrally")
	_release_all(game, false)

	var spirit_a = game.enemy_manager.spawn_enemy(&"wandering_spirit", 0.0, true)
	var spirit_b = game.enemy_manager.spawn_enemy(&"wandering_spirit", 0.0, true)
	spirit_a.global_position = Vector2(260.0, 0.0)
	spirit_b.global_position = Vector2(262.0, 0.0)
	game.enemy_manager._rebuild_spatial_grid()
	var separation_before: float = spirit_a.global_position.distance_to(spirit_b.global_position)
	await _wait_physics(30)
	var separation_after: float = spirit_a.global_position.distance_to(spirit_b.global_position)
	_check(separation_after > separation_before + 5.0, "spatial-bucket separation prevents complete enemy overlap")
	_release_all(game, false)

	var beast_pool_created_before: int = game.enemy_manager.get_pool_total_created(&"corrupted_beast")
	var pooled_beast = game.enemy_manager.spawn_enemy(&"corrupted_beast", 0.0, true)
	game.enemy_manager.remove_enemy_without_result_for_test(pooled_beast)
	var reacquired_beast = game.enemy_manager.spawn_enemy(&"corrupted_beast", 0.0, true)
	_check(
		game.enemy_manager.get_pool_total_created(&"corrupted_beast") == beast_pool_created_before,
		"corrupted-beast spawn reuses a pooled instance"
	)
	game.enemy_manager.remove_enemy_without_result_for_test(reacquired_beast)

	var recycle_spirit = game.enemy_manager.spawn_enemy(&"wandering_spirit", 0.0, true)
	recycle_spirit.global_position = Vector2(1600.0, 1600.0)
	var kills_before_recycle: int = game.kills
	await _wait_physics(185)
	_check(not recycle_spirit.is_active, "off-screen enemy recycles after three seconds beyond 1400 pixels")
	_check(game.kills == kills_before_recycle, "distance recycling does not count as a kill")
	_check(game.enemy_manager.held_recycle_slots == 1, "recycled enemy temporarily holds its spawn slot")
	await _wait_physics(95)
	_check(game.enemy_manager.held_recycle_slots == 0, "recycled spawn slot returns after 1.5 seconds")

	var feather_beast = game.enemy_manager.spawn_enemy(&"corrupted_beast", 0.0, true)
	feather_beast.global_position = Vector2(130.0, 0.0)
	feather_beast.health = Tuning.FEATHER_DAMAGE
	var kills_before_feather: int = game.kills
	game._fire_feather()
	await _wait_physics(45)
	_check(game.kills == kills_before_feather + 1, "base feather can target and kill a corrupted beast")
	_release_all(game, false)

	for index in 208:
		var kind := &"corrupted_beast" if index % 4 == 0 else &"wandering_spirit"
		var stress_enemy = game.enemy_manager.spawn_enemy(kind, 0.0, true)
		var ring := 620.0 + float(index % 5) * 55.0
		stress_enemy.global_position = Vector2.from_angle(TAU * float(index) / 208.0) * ring
		stress_enemy.set_physics_process(false)
	game.enemy_manager._rebuild_spatial_grid()
	_check(game.enemy_manager.active_enemies.size() == 208, "manager holds a 208-enemy stress scene")
	_check(
		game.enemy_manager.spawn_enemy(&"wandering_spirit") == null,
		"normal spawning respects the configured active-enemy cap"
	)
	await _wait_physics(120)
	_check(game.enemy_manager.active_enemies.size() == 208, "208-enemy manager remains stable for 120 frames")

	if _failures.is_empty():
		print("STAGE_TWO_SMOKE: ALL CHECKS PASSED")
		quit(0)
	else:
		print("STAGE_TWO_SMOKE: %d CHECK(S) FAILED" % _failures.size())
		for failure in _failures:
			print(" - ", failure)
		quit(1)
