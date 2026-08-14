extends SceneTree

const MAIN_SCENE := preload("res://scenes/game/main.tscn")

func _initialize() -> void:
	_capture.call_deferred()

func _capture() -> void:
	var game = MAIN_SCENE.instantiate()
	root.add_child(game)
	await process_frame
	game.jingwei_build.select_route(0)
	var showcase_positions := [
		Vector2(-300, -170),
		Vector2(260, -150),
		Vector2(-350, 120),
		Vector2(320, 160),
		Vector2(0, -260),
		Vector2(60, 250),
	]
	for index in mini(showcase_positions.size(), game.enemy_manager.active_enemies.size()):
		game.enemy_manager.active_enemies[index].global_position = showcase_positions[index]
	for frame in 30:
		await process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://artifacts"))
	var image := root.get_texture().get_image()
	var error := image.save_png(ProjectSettings.globalize_path("res://artifacts/stage_one_preview.png"))
	if error == OK:
		print("CAPTURE_SAVED: res://artifacts/stage_one_preview.png")
		quit(0)
	else:
		push_error("Could not save stage-one preview: %s" % error_string(error))
		quit(1)
