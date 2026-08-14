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
	var enemy_positions := [
		Vector2(-320, -170), Vector2(300, -190), Vector2(-360, 170),
		Vector2(350, 190), Vector2(-230, 70), Vector2(270, 80),
	]
	for index in mini(enemy_positions.size(), game.enemy_manager.active_enemies.size()):
		game.enemy_manager.active_enemies[index].global_position = enemy_positions[index]
	var pickup_positions := [
		Vector2(-100, -40), Vector2(120, -70), Vector2(-70, 120),
		Vector2(150, 100), Vector2(30, 190),
	]
	for position in pickup_positions:
		game.pickup_manager.spawn_dao_yun(position, 3.0)
	await process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://artifacts"))
	var pickup_image := root.get_texture().get_image()
	pickup_image.save_png(ProjectSettings.globalize_path("res://artifacts/stage_three_pickups_preview.png"))

	game.progression.add_dao_yun(25.0)
	await process_frame
	await RenderingServer.frame_post_draw
	var meditation_image := root.get_texture().get_image()
	var error := meditation_image.save_png(ProjectSettings.globalize_path("res://artifacts/stage_three_preview.png"))
	paused = false
	if error == OK:
		print("CAPTURE_SAVED: res://artifacts/stage_three_preview.png")
		quit(0)
	else:
		push_error("Could not save stage-three preview: %s" % error_string(error))
		quit(1)
