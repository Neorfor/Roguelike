extends SceneTree

const MAIN_SCENE := preload("res://scenes/game/main.tscn")

func _initialize() -> void:
	_capture.call_deferred()

func _capture() -> void:
	var game = MAIN_SCENE.instantiate()
	root.add_child(game)
	await process_frame
	game.jingwei_build.select_route(0)
	game.battle_running = false
	game.enemy_manager.spawning_enabled = false
	var initial_enemies: Array = game.enemy_manager.active_enemies.duplicate()
	for enemy in initial_enemies:
		game.enemy_manager.remove_enemy_without_result_for_test(enemy)

	var spirit_positions := [Vector2(-330, -180), Vector2(300, -210), Vector2(-360, 170), Vector2(350, 210)]
	for position in spirit_positions:
		var spirit = game.enemy_manager.spawn_enemy(&"wandering_spirit", 0.0, true)
		spirit.global_position = position

	var warning_beast = game.enemy_manager.spawn_enemy(&"corrupted_beast", 0.0, true)
	warning_beast.global_position = Vector2(300.0, 20.0)
	warning_beast.force_lunge_ready()
	var second_beast = game.enemy_manager.spawn_enemy(&"corrupted_beast", 0.0, true)
	second_beast.global_position = Vector2(-250.0, 80.0)
	await physics_frame
	game._fire_feather()
	await process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://artifacts"))
	var image := root.get_texture().get_image()
	var error := image.save_png(ProjectSettings.globalize_path("res://artifacts/stage_two_preview.png"))
	if error == OK:
		print("CAPTURE_SAVED: res://artifacts/stage_two_preview.png")
		quit(0)
	else:
		push_error("Could not save stage-two preview: %s" % error_string(error))
		quit(1)
