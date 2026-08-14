extends SceneTree

const MAIN_SCENE := preload("res://scenes/game/main.tscn")

func _initialize() -> void:
	_capture.call_deferred()

func _save(name: String) -> Error:
	for frame in 3:
		await process_frame
	return root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://artifacts/%s" % name))

func _capture() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://artifacts"))
	var game = MAIN_SCENE.instantiate()
	root.add_child(game)
	await process_frame
	game.jingwei_build.select_route(1)
	game.jingwei_build.meditations_without_general_offer = 2
	game.progression.add_dao_yun(25.0)
	paused = false
	var card_error: Error = await _save("stage_five_general_card.png")
	var general_index := -1
	for index in game.progression.current_options.size():
		if game.progression.current_options[index]["kind"] == &"general":
			general_index = index
			break
	if general_index >= 0:
		game.progression.select_option(general_index)
	game.enemy_manager.elapsed_time = 490.0
	game.enemy_manager.spawning_enabled = false
	for enemy in game.enemy_manager.active_enemies:
		enemy.set_physics_process(false)
	game.battle_running = false
	game.hud.set_enemy_density(
		game.enemy_manager.active_enemies.size(),
		game.enemy_manager.current_target_enemy_count(),
		game.enemy_manager.current_enemy_cap(),
		game.enemy_manager.current_spawn_rate(),
		game.enemy_manager.edge_reserve_counts()
	)
	var density_error: Error = await _save("stage_five_density_hud.png")
	paused = false
	if card_error == OK and density_error == OK:
		print("CAPTURE_SAVED: stage five general card and density HUD")
		quit(0)
	else:
		push_error("Stage five capture failed")
		quit(1)

