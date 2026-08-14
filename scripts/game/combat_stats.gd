class_name CombatStats
extends Node

var game: Node
var total_damage := 0.0
var damage_by_target: Dictionary = {}
var damage_by_source: Dictionary = {}
var kills_by_kind: Dictionary = {}
var player_damage_taken := 0.0
var player_hit_count := 0
var minimum_health := INF
var meditations: Array[Dictionary] = []
var awakening_time := -1.0
var peak_ordinary_enemies := 0
var peak_projectiles := 0
var peak_pickups := 0
var peak_boss_summons := 0
var minimum_fps := INF
var average_fps := 0.0
var _fps_samples := 0
var _recent_damage: Array[Dictionary] = []
var peak_ten_second_dps := 0.0
var finalized := false
var result := &"in_progress"
var last_export_path := ""

func configure(game_ref: Node) -> void:
	game = game_ref
	minimum_health = game.player.health
	game.enemy_manager.enemy_damaged.connect(_on_enemy_damaged)
	game.enemy_manager.enemy_killed.connect(_on_enemy_killed)
	game.player.damage_received.connect(_on_player_damage_received)
	game.progression.option_chosen.connect(_on_option_chosen)
	set_physics_process(true)

func _physics_process(delta: float) -> void:
	if not is_instance_valid(game) or finalized:
		return
	peak_ordinary_enemies = maxi(peak_ordinary_enemies, _ordinary_enemy_count())
	peak_projectiles = maxi(peak_projectiles, _active_projectile_count())
	peak_pickups = maxi(peak_pickups, game.pickup_manager.active_pickups.size())
	peak_boss_summons = maxi(peak_boss_summons, game.enemy_manager.boss_summon_count())
	if delta > 0.0001:
		var fps := 1.0 / delta
		minimum_fps = minf(minimum_fps, fps)
		_fps_samples += 1
		average_fps += (fps - average_fps) / float(_fps_samples)
	_trim_recent_damage(10.0)
	var ten_second_damage := 0.0
	for event in _recent_damage:
		ten_second_damage += float(event["amount"])
	var window := minf(maxf(elapsed_time(), 0.001), 10.0)
	peak_ten_second_dps = maxf(peak_ten_second_dps, ten_second_damage / window)

func elapsed_time() -> float:
	return game.enemy_manager.elapsed_time if is_instance_valid(game) else 0.0

func current_five_second_dps() -> float:
	var cutoff := elapsed_time() - 5.0
	var damage := 0.0
	for event in _recent_damage:
		if float(event["time"]) >= cutoff:
			damage += float(event["amount"])
	return damage / minf(maxf(elapsed_time(), 0.001), 5.0)

func live_summary() -> Dictionary:
	return {
		"elapsed": elapsed_time(),
		"total_damage": total_damage,
		"average_dps": total_damage / maxf(elapsed_time(), 0.001),
		"current_dps": current_five_second_dps(),
		"kills": _total_kills(),
		"player_damage_taken": player_damage_taken,
		"player_hit_count": player_hit_count,
		"minimum_health": minimum_health if minimum_health < INF else 0.0,
		"meditations": meditations.size(),
		"awakening_time": awakening_time,
		"peak_ordinary_enemies": peak_ordinary_enemies,
		"peak_projectiles": peak_projectiles,
		"peak_pickups": peak_pickups,
		"peak_boss_summons": peak_boss_summons,
		"minimum_fps": minimum_fps if minimum_fps < INF else 0.0,
		"average_fps": average_fps,
	}

func full_summary() -> Dictionary:
	var summary := live_summary()
	summary["result"] = str(result)
	summary["peak_ten_second_dps"] = peak_ten_second_dps
	summary["damage_by_target"] = damage_by_target.duplicate(true)
	summary["damage_by_source"] = damage_by_source.duplicate(true)
	summary["kills_by_kind"] = kills_by_kind.duplicate(true)
	summary["meditation_history"] = meditations.duplicate(true)
	summary["route"] = str(game.jingwei_build.primary_route)
	summary["route_cards"] = _string_key_dictionary(game.jingwei_build.card_levels)
	summary["general_cards"] = _string_key_dictionary(game.jingwei_build.general_levels)
	summary["awakened"] = game.jingwei_build.is_awakened()
	return summary

func finalize_run(victory: bool) -> Dictionary:
	if not finalized:
		result = &"victory" if victory else &"defeat"
		finalized = true
		last_export_path = _export_json(full_summary())
	return full_summary()

func _on_enemy_damaged(kind: StringName, amount: float, source_category: StringName) -> void:
	total_damage += amount
	var target_key := _target_category(kind)
	damage_by_target[target_key] = float(damage_by_target.get(target_key, 0.0)) + amount
	var source_key := str(source_category)
	damage_by_source[source_key] = float(damage_by_source.get(source_key, 0.0)) + amount
	_recent_damage.append({"time": elapsed_time(), "amount": amount})

func _on_enemy_killed(kind: StringName, _position: Vector2, _drops_rewards: bool) -> void:
	var key := str(kind)
	kills_by_kind[key] = int(kills_by_kind.get(key, 0)) + 1

func _on_player_damage_received(amount: float) -> void:
	player_damage_taken += amount
	player_hit_count += 1
	minimum_health = minf(minimum_health, game.player.health)

func _on_option_chosen(option: Dictionary, meditation_number: int) -> void:
	var record := {
		"time": elapsed_time(),
		"number": meditation_number,
		"id": str(option.get("id", &"")),
		"name": str(option.get("name", "")),
		"kind": str(option.get("kind", &"card")),
	}
	meditations.append(record)
	if option.get("kind", &"card") == &"awakening" and awakening_time < 0.0:
		awakening_time = elapsed_time()

func _ordinary_enemy_count() -> int:
	var count := 0
	for enemy in game.enemy_manager.active_enemies:
		if is_instance_valid(enemy) and enemy.is_active and enemy.enemy_kind not in [&"bone_demon", &"boss"] and not enemy.is_boss_summon:
			count += 1
	return count

func _active_projectile_count() -> int:
	var count := 0
	for projectile in game.projectiles_root.get_children():
		if bool(projectile.get("is_active")):
			count += 1
	return count

func _total_kills() -> int:
	var count := 0
	for value in kills_by_kind.values():
		count += int(value)
	return count

func _target_category(kind: StringName) -> String:
	if kind == &"boss":
		return "boss"
	if kind == &"bone_demon":
		return "elite"
	return "ordinary"

func _trim_recent_damage(window: float) -> void:
	var cutoff := elapsed_time() - window
	while not _recent_damage.is_empty() and float(_recent_damage[0]["time"]) < cutoff:
		_recent_damage.pop_front()

func _string_key_dictionary(source: Dictionary) -> Dictionary:
	var result_dictionary := {}
	for key in source.keys():
		result_dictionary[str(key)] = source[key]
	return result_dictionary

func _export_json(data: Dictionary) -> String:
	var directory := ProjectSettings.globalize_path("res://artifacts/combat_stats")
	DirAccess.make_dir_recursive_absolute(directory)
	var latest_path := directory.path_join("latest_run.json")
	var file := FileAccess.open(latest_path, FileAccess.WRITE)
	if file == null:
		push_error("Unable to export combat statistics: %s" % FileAccess.get_open_error())
		return ""
	file.store_string(JSON.stringify(data, "  "))
	file.close()
	return latest_path
