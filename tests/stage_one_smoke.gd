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

func _run() -> void:
	var game = MAIN_SCENE.instantiate()
	root.add_child(game)
	await process_frame
	game.jingwei_build.select_route(0)
	await physics_frame

	_check(InputMap.action_get_events("move_up").size() == 3, "W / Up / Num8 share move_up")
	_check(InputMap.action_get_events("move_down").size() == 3, "S / Down / Num2 share move_down")
	_check(InputMap.action_get_events("move_up_left").size() == 1, "Num7 maps to direct diagonal")

	Input.action_press("move_up")
	Input.action_press("move_right")
	var diagonal: Vector2 = game.player.read_movement_direction()
	_check(is_equal_approx(diagonal.length(), 1.0), "combined diagonal input is normalized")
	Input.action_release("move_up")
	Input.action_release("move_right")

	Input.action_press("move_down_right")
	var keypad_diagonal: Vector2 = game.player.read_movement_direction()
	_check(
		keypad_diagonal.is_equal_approx(Vector2(1.0, 1.0).normalized()),
		"numeric-keypad diagonal produces the expected direction"
	)
	Input.action_release("move_down_right")

	for enemy in game.enemy_manager.active_enemies:
		var offset: Vector2 = enemy.global_position - game.player.global_position
		_check(
			offset.length() >= Tuning.ENEMY_MIN_SPAWN_DISTANCE - 12.0,
			"enemy spawned beyond minimum distance"
		)
		_check(absf(offset.x) > 640.0 or absf(offset.y) > 360.0, "enemy spawned outside the camera")

	_check(game.ground.get_child_count() == 9, "ground manager keeps exactly nine reusable chunks")
	game.player.global_position = Vector2(1300.0, -1300.0)
	await process_frame
	await process_frame
	var player_cell := Vector2i(1, -2)
	var expected_chunk_position := Vector2(player_cell * 1024)
	var found_center_chunk := false
	for chunk in game.ground.get_children():
		if chunk.position == expected_chunk_position:
			found_center_chunk = true
	_check(found_center_chunk, "ground chunks recycle around a moved player")

	game.player.global_position = Vector2.ZERO
	var combat_enemy = game.enemy_manager.active_enemies[0]
	combat_enemy.global_position = Vector2(130.0, 0.0)
	combat_enemy.health = Tuning.FEATHER_DAMAGE
	var kills_before: int = game.kills
	game._fire_feather()
	for frame in 45:
		await physics_frame
		if game.kills > kills_before:
			break
	_check(game.kills == kills_before + 1, "tracking feather hits, kills, and increments the counter")
	_check(
		game.enemy_manager.get_pool_available_count(&"wandering_spirit") > 0,
		"killed enemy returns to the reusable pool"
	)
	_check(game.projectile_pool.available_count() > 0, "spent feather returns to the reusable pool")

	game.battle_running = false
	var contact_enemy = game.enemy_manager.active_enemies[0]
	for enemy in game.enemy_manager.active_enemies:
		if enemy != contact_enemy:
			enemy.set_physics_process(false)
	contact_enemy.global_position = game.player.global_position
	var health_before: float = game.player.health
	await physics_frame
	var first_hit := is_equal_approx(game.player.health, health_before - Tuning.WANDERING_SPIRIT_CONTACT_DAMAGE)
	var blocked_hit: bool = game.player.take_damage(8.0, Vector2.LEFT)
	_check(first_hit and not blocked_hit, "player invulnerability rejects an immediate repeated hit")
	_check(
		is_equal_approx(game.player.health, health_before - Tuning.WANDERING_SPIRIT_CONTACT_DAMAGE),
		"wandering-spirit contact applies the configured damage"
	)
	contact_enemy.set_physics_process(false)

	while not game.player.is_dead:
		for frame in 30:
			await physics_frame
		game.player.take_damage(100.0, Vector2.LEFT)
	await process_frame
	_check(game.player.is_dead, "player reaches the death state")
	_check(game.hud.defeat_panel.visible, "death displays the restart panel")

	if _failures.is_empty():
		print("STAGE_ONE_SMOKE: ALL CHECKS PASSED")
		quit(0)
	else:
		print("STAGE_ONE_SMOKE: %d CHECK(S) FAILED" % _failures.size())
		for failure in _failures:
			print(" - ", failure)
		quit(1)
