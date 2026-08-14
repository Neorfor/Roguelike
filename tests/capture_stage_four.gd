extends SceneTree

const MAIN_SCENE := preload("res://scenes/game/main.tscn")
const Catalog = preload("res://data/jingwei_upgrade_catalog.gd")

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
	paused = false
	var opening_error: Error = await _save("stage_four_route_selection.png")
	game.jingwei_build.select_route(1)
	game.battle_running = false
	game.enemy_manager.spawning_enabled = false
	for enemy in game.enemy_manager.active_enemies.duplicate():
		game.enemy_manager.remove_enemy_without_result_for_test(enemy)
	var positions := [
		Vector2(-320, -170), Vector2(-160, -210), Vector2(40, -230), Vector2(260, -170),
		Vector2(-330, 150), Vector2(-120, 210), Vector2(100, 220), Vector2(310, 150),
	]
	for position in positions:
		var enemy = game.enemy_manager.spawn_enemy(&"wandering_spirit", 0.0, true)
		enemy.global_position = position
		enemy.max_health = 1000.0
		enemy.health = 1000.0
		enemy.set_physics_process(false)
	for card_value in Catalog.cards_for(Catalog.ROUTE_TIDE):
		game.jingwei_build.set_card_level_for_test((card_value as Dictionary)["id"] as StringName, 4)
	game.jingwei_build.awakened[Catalog.ROUTE_TIDE] = true
	game.hud.set_jingwei_build(game.jingwei_build)
	game.feather_skill.normal_rounds = 3
	game.feather_skill.fire_round()
	game.feather_skill.tide_remaining = 2.4
	game.feather_skill.tide_wave_remaining = 0.0
	game.feather_skill.enabled = true
	game.battle_running = true
	for frame in 18:
		await physics_frame
	game.battle_running = false
	var combat_error: Error = await _save("stage_four_tide_preview.png")
	paused = false
	if opening_error == OK and combat_error == OK:
		print("CAPTURE_SAVED: stage four route selection and tide preview")
		quit(0)
	else:
		push_error("Stage four capture failed")
		quit(1)
