class_name FeatherSkill
extends Node2D

const Tuning = preload("res://data/combat_tuning.gd")
const Catalog = preload("res://data/jingwei_upgrade_catalog.gd")
const EnemyBaseType = preload("res://scripts/actors/enemy_base.gd")
const StoneFeatherType = preload("res://scripts/combat/stone_feather.gd")
const JingweiBuildType = preload("res://scripts/progression/jingwei_build.gd")

var game: Node
var build: JingweiBuildType
var projectile_pool: RefCounted
var enabled := false
var attack_remaining := 0.25
var normal_rounds := 0
var element_index := 0
var completed_cycles := 0
var tide_remaining := 0.0
var tide_wave_remaining := 0.0
var next_round_hasted := false
var next_lightning_extra_jump := false
var next_element_override: StringName = &""
var locked_target: EnemyBaseType
var locked_out_of_range := 0.0
var stone_marks: Dictionary = {}
var reaction_cooldowns: Dictionary = {}
var poison_clouds: Array[Dictionary] = []
var combat_flashes: Array[Dictionary] = []
var general_attack_count := 0

func _ready() -> void:
	set_physics_process(false)
	queue_redraw()

func configure(game_ref: Node, build_ref: JingweiBuildType, pool_ref: RefCounted) -> void:
	game = game_ref
	build = build_ref
	projectile_pool = pool_ref
	enabled = build.primary_route != &""
	set_physics_process(true)
	if not game.enemy_manager.enemy_defeated.is_connected(_on_enemy_defeated):
		game.enemy_manager.enemy_defeated.connect(_on_enemy_defeated)

func _physics_process(delta: float) -> void:
	if not enabled or not is_instance_valid(game) or not game.battle_running:
		return
	_tick_maps(delta)
	_process_poison_clouds(delta)
	_tick_combat_flashes(delta)
	_process_tide(delta)
	attack_remaining -= delta
	if attack_remaining <= 0.0:
		fire_round()
		attack_remaining += attack_interval()
		general_attack_count += 1
		if build.general_level(&"general_haste") >= 4 and general_attack_count % 8 == 0:
			attack_remaining *= 0.70
		if next_round_hasted:
			attack_remaining *= 0.80
			next_round_hasted = false
	queue_redraw()

func attack_interval() -> float:
	var multiplier := 1.0
	if build.primary_route == Catalog.ROUTE_TIDE:
		var level: int = build.level(&"tide_speed")
		if level >= 1:
			multiplier -= 0.08
		if level >= 2:
			multiplier -= 0.08
		if level >= 4:
			multiplier -= 0.10
	elif build.primary_route == Catalog.ROUTE_CALAMITY:
		var level: int = build.level(&"calamity_cycle")
		multiplier -= 0.07 * float(mini(level, 3))
		if level >= 4:
			multiplier -= 0.08
	return Tuning.FEATHER_ATTACK_INTERVAL * multiplier / build.attack_speed_multiplier()

func fire_round() -> void:
	match build.primary_route:
		Catalog.ROUTE_STONE:
			_fire_stone_round()
		Catalog.ROUTE_TIDE:
			_fire_tide_round(false)
		Catalog.ROUTE_CALAMITY:
			_fire_calamity_round()

func on_feather_hit(feather: StoneFeatherType, enemy: EnemyBaseType) -> bool:
	if not enemy.is_active:
		return false
	match feather.payload.get("route", build.primary_route) as StringName:
		Catalog.ROUTE_STONE:
			_resolve_stone_hit(feather, enemy)
		Catalog.ROUTE_TIDE:
			_resolve_tide_hit(feather, enemy)
			return _try_bounce(feather, enemy)
		Catalog.ROUTE_CALAMITY:
			_resolve_calamity_hit(feather, enemy)
	return false

func _fire_stone_round() -> void:
	var range_value: float = Tuning.FEATHER_LOCK_RANGE
	var will_level: int = build.level(&"stone_will")
	if will_level >= 1:
		range_value *= 1.15
	if will_level >= 3:
		range_value *= 1.15
	var target: EnemyBaseType = _stone_target(range_value)
	if not is_instance_valid(target):
		return
	var scale_value := 1.0
	var giant_level: int = build.level(&"stone_giant")
	if giant_level >= 1:
		scale_value *= 1.25
	if giant_level >= 2:
		scale_value *= 1.25
	if giant_level >= 4:
		scale_value *= 1.25
	var payload := {
		"route": Catalog.ROUTE_STONE,
		"damage": _stone_direct_damage(target),
		"scale": scale_value,
		"hit_radius": Tuning.FEATHER_HIT_RADIUS * scale_value,
		"lifetime": Tuning.FEATHER_MAX_LIFETIME + (0.25 if will_level >= 2 else 0.0),
		"turn_speed": Tuning.FEATHER_TURN_SPEED * (1.20 if will_level >= 2 else 1.0),
		"color": Color("f5bc72"),
		"pierce_distance": 420.0 if giant_level >= 4 else 300.0,
		"pierce_width": 58.0 if giant_level >= 2 else 42.0,
		"pierce_count": 5 if giant_level >= 4 else (3 if giant_level >= 2 else 2),
	}
	var mark := _mark_for(target)
	var maximum_layers := _stone_maximum_layers()
	var guaranteed_critical := build.is_awakened() and int(mark.get("layers", 0)) >= maximum_layers
	var critical_chance := Tuning.FEATHER_CRITICAL_CHANCE
	var critical_multiplier := Tuning.FEATHER_CRITICAL_MULTIPLIER
	if build.is_awakened():
		critical_chance = minf(0.75, critical_chance + 0.15 + 0.03 * float(mark.get("layers", 0)))
		critical_multiplier = minf(3.0, 2.0)
	payload["critical"] = guaranteed_critical or randf() < critical_chance
	payload["critical_multiplier"] = critical_multiplier
	payload["penetrating"] = false
	payload["visited"] = []
	payload["is_primary_hit"] = true
	payload["guaranteed_critical"] = guaranteed_critical
	if bool(payload["critical"]):
		payload["color"] = Color("fff2b2")
	_spawn_feather(target, payload)

func _stone_target(range_value: float) -> EnemyBaseType:
	# 每次攻击重新取得屏内最近目标。旧逻辑会为离屏目标保留锁定 1～2 秒，
	# 这会同时造成“不打最近敌人”和周期性停火。
	locked_target = _nearest_visible_enemy(game.player.global_position, range_value, 0.0)
	locked_out_of_range = 0.0
	return locked_target

func _stone_direct_damage(enemy: EnemyBaseType) -> float:
	var multiplier := 1.0
	var edge_level: int = build.level(&"stone_edge")
	if edge_level >= 1:
		multiplier += 0.15
	if edge_level >= 2:
		multiplier += 0.15
	if edge_level >= 3 and enemy.enemy_kind in [&"elite", &"boss"]:
		multiplier += 0.15
	if edge_level >= 4:
		multiplier += 0.20
	if build.level(&"stone_giant") >= 1:
		multiplier += 0.10
	var mark := _mark_for(enemy)
	var per_layer := 0.05 if build.is_awakened() else 0.04
	multiplier *= 1.0 + per_layer * float(mark.get("layers", 0))
	return Tuning.FEATHER_DAMAGE * multiplier

func _resolve_stone_hit(feather: StoneFeatherType, enemy: EnemyBaseType) -> void:
	var is_primary := bool(feather.payload.get("is_primary_hit", true))
	var damage := feather.damage
	if bool(feather.payload.get("critical", false)):
		damage *= float(feather.payload.get("critical_multiplier", Tuning.FEATHER_CRITICAL_MULTIPLIER))
	damage = _general_damage(damage, enemy)
	enemy.take_damage(damage, &"stone_direct")
	if enemy.is_active:
		_apply_stone_impact(enemy, damage, feather.payload)
	if not is_primary:
		_add_combat_flash(enemy.global_position, 20.0, Color("e7a85f"), 0.16, &"贯穿命中")
		return
	if not enemy.is_active:
		stone_marks.erase(_enemy_key(enemy))
		return
	var mark := _mark_for(enemy)
	mark["hits"] = int(mark.get("hits", 0)) + 1
	var persistence_level: int = build.level(&"stone_persistence")
	var maximum_layers := _stone_maximum_layers()
	var layer_gain := 1
	if persistence_level >= 3 and int(mark["hits"]) % 4 == 0:
		layer_gain += 1
	mark["layers"] = mini(int(mark.get("layers", 0)) + layer_gain, maximum_layers)
	mark["remaining"] = 3.0 + (1.0 if persistence_level >= 4 else 0.0)
	stone_marks[_enemy_key(enemy)] = mark
	if persistence_level >= 2 and int(mark["hits"]) % 4 == 0:
		var heavy_ratio := 0.60
		if persistence_level >= 3:
			heavy_ratio = 0.80
		if persistence_level >= 4:
			heavy_ratio = 1.10
		enemy.take_damage(_general_damage(Tuning.FEATHER_DAMAGE * heavy_ratio, enemy), &"stone_heavy")
	if build.is_awakened() and bool(feather.payload.get("guaranteed_critical", false)):
		mark["layers"] = maxi(int(mark.get("layers", 0)) - 3, 0)
		stone_marks[_enemy_key(enemy)] = mark
		_add_combat_flash(enemy.global_position, 52.0, Color("fff0a8"), 0.22, &"burst")

func _apply_stone_impact(enemy: EnemyBaseType, direct_damage: float, payload: Dictionary = {}) -> void:
	var giant_level: int = build.level(&"stone_giant")
	if giant_level < 3:
		return
	var radius := 60.0 if giant_level >= 4 else 42.0
	var ratio := 0.45 if giant_level >= 4 else 0.30
	var excluded: Array = payload.get("impact_ids", [])
	if enemy.get_instance_id() not in excluded:
		excluded.append(enemy.get_instance_id())
	for other in game.enemy_manager.get_enemies_in_range(enemy.global_position, radius, excluded):
		other.take_damage(direct_damage * ratio, &"stone_impact")
		excluded.append(other.get_instance_id())
	payload["impact_ids"] = excluded
	_add_combat_flash(enemy.global_position, radius, Color("d69755"), 0.12, &"burst")

func _stone_maximum_layers() -> int:
	return 5 + mini(build.level(&"stone_persistence"), 4)

func _fire_tide_round(from_tide: bool) -> void:
	if not from_tide:
		normal_rounds += 1
	var count := 3 if from_tide else _tide_projectile_count()
	var candidates: Array[EnemyBaseType] = game.enemy_manager.get_enemies_in_range(
		game.player.global_position,
		Tuning.FEATHER_LOCK_RANGE
	)
	if candidates.is_empty():
		return
	var coefficient := 0.45 if from_tide else _tide_damage_coefficient()
	for index in count:
		var target: EnemyBaseType = candidates[index % candidates.size()]
		var speed_multiplier := _tide_speed_multiplier()
		if next_round_hasted and build.level(&"tide_speed") >= 4:
			speed_multiplier *= 1.25
		var bounce_level: int = build.level(&"tide_bounce")
		var payload := {
			"route": Catalog.ROUTE_TIDE,
			"damage": Tuning.FEATHER_DAMAGE * coefficient,
			"speed": Tuning.FEATHER_SPEED * speed_multiplier,
			"color": Color("7ddff5") if from_tide else Color("d0eef5"),
			"bounce_left": 0 if bounce_level <= 0 else (2 if bounce_level >= 3 else 1),
			"bounce_stage": 0,
			"visited": [target.get_instance_id()],
			"initial_target": target,
			"first_hit_bonus": build.level(&"tide_edge") >= 4,
		}
		_spawn_feather(target, payload)
	if not from_tide and build.is_awakened() and normal_rounds % 4 == 0:
		tide_remaining = 2.4
		tide_wave_remaining = 0.0

func _tide_projectile_count() -> int:
	var level: int = build.level(&"tide_count")
	var count := 2 + mini(level, 3)
	if level >= 4 and normal_rounds % 3 == 0:
		count += 2
	return count

func _tide_damage_coefficient() -> float:
	var level: int = build.level(&"tide_edge")
	return [0.65, 0.70, 0.75, 0.80, 0.85][level]

func _tide_speed_multiplier() -> float:
	var level: int = build.level(&"tide_speed")
	return 1.0 + 0.10 * float(mini(level, 2))

func _resolve_tide_hit(feather: StoneFeatherType, enemy: EnemyBaseType) -> void:
	var damage := feather.damage
	if bool(feather.payload.get("first_hit_bonus", false)) and is_equal_approx(enemy.health, enemy.max_health):
		damage *= 1.20
	enemy.take_damage(_general_damage(_critical_damage(damage), enemy), &"tide_direct")

func _try_bounce(feather: StoneFeatherType, hit_enemy: EnemyBaseType) -> bool:
	var remaining := int(feather.payload.get("bounce_left", 0))
	if remaining <= 0:
		return false
	var stage := int(feather.payload.get("bounce_stage", 0)) + 1
	var bounce_level: int = build.level(&"tide_bounce")
	var bounce_range := 200.0 if bounce_level >= 2 else 160.0
	var visited: Array[int] = []
	for value in feather.payload.get("visited", []):
		visited.append(int(value))
	var candidates: Array[EnemyBaseType] = game.enemy_manager.get_enemies_in_range(hit_enemy.global_position, bounce_range, visited)
	var next_target: EnemyBaseType
	if not candidates.is_empty():
		next_target = candidates[0]
	elif bounce_level >= 4 and stage >= 2:
		var initial := feather.payload.get("initial_target") as EnemyBaseType
		if is_instance_valid(initial) and initial.is_active and initial != hit_enemy:
			next_target = initial
	if not is_instance_valid(next_target):
		return false
	visited.append(next_target.get_instance_id())
	feather.payload["visited"] = visited
	feather.payload["bounce_left"] = remaining - 1
	feather.payload["bounce_stage"] = stage
	var coefficient := 0.65 if bounce_level >= 2 else 0.55
	if stage >= 2:
		coefficient = 0.85 if bounce_level >= 4 else 0.70
	feather.damage *= coefficient
	feather.target = next_target
	feather.global_position += feather.direction * (feather.hit_radius + hit_enemy.collision_radius + 4.0)
	return true

func _process_tide(delta: float) -> void:
	if tide_remaining <= 0.0:
		return
	tide_remaining = maxf(tide_remaining - delta, 0.0)
	tide_wave_remaining -= delta
	if tide_wave_remaining <= 0.0:
		tide_wave_remaining += 0.20
		_fire_tide_round(true)

func _fire_calamity_round() -> void:
	var target: EnemyBaseType = game.get_nearest_enemy(game.player.global_position, Tuning.FEATHER_LOCK_RANGE)
	if not is_instance_valid(target):
		return
	var elements: Array[StringName] = [&"lightning", &"frost", &"fire", &"poison"]
	var element := elements[element_index]
	if next_element_override != &"":
		element = next_element_override
		next_element_override = &""
	var finishes_cycle := element_index == 3
	var special: bool = build.is_awakened() and completed_cycles >= 1 and finishes_cycle
	var payload := {
		"route": Catalog.ROUTE_CALAMITY,
		"damage": Tuning.FEATHER_DAMAGE * (1.60 if special else 1.0),
		"element": element,
		"special": special,
		"cycle_echo": finishes_cycle and not special,
		"color": _element_color(element),
	}
	_spawn_feather(target, payload)
	element_index = (element_index + 1) % 4
	if element_index == 0:
		completed_cycles += 1
		if build.level(&"calamity_cycle") >= 2:
			next_lightning_extra_jump = true
	if special:
		completed_cycles = 0

func _resolve_calamity_hit(feather: StoneFeatherType, enemy: EnemyBaseType) -> void:
	var element := feather.payload.get("element", &"lightning") as StringName
	var special := bool(feather.payload.get("special", false))
	enemy.take_damage(_general_damage(_critical_damage(feather.damage), enemy), &"calamity_direct")
	if not enemy.is_active:
		return
	if special:
		_apply_all_elements(enemy)
		enemy.immobilize(0.80)
		enemy.take_damage(_general_damage(Tuning.FEATHER_DAMAGE * 2.20, enemy), &"calamity_awakening")
		_chain_lightning(enemy, 4, 220.0, Tuning.FEATHER_DAMAGE * 0.60)
		_settle_damage_over_time(enemy, 0.50)
		_copy_dot_to_neighbors(enemy, 220.0 * Tuning.CALAMITY_CONTAGION_RANGE_MULTIPLIER, 3)
		_add_combat_flash(enemy.global_position, 150.0, Color("eee4ff"), 0.40, &"归墟")
	else:
		_apply_element(enemy, element)
		if element == &"lightning":
			var chain_count := 2
			var cycle_bonus_active := next_lightning_extra_jump
			if next_lightning_extra_jump:
				chain_count += 1
				next_lightning_extra_jump = false
			var refine: int = build.level(&"calamity_refine")
			var ratio := 0.35
			if refine >= 1:
				ratio *= 1.15
			if refine >= 3:
				ratio *= 1.20
			_chain_lightning(enemy, chain_count, _chain_range(), feather.damage * ratio)
			_add_combat_flash(enemy.global_position, _chain_range(), Color("ffe56d"), 0.12, &"雷链")
			if cycle_bonus_active and build.level(&"calamity_cycle") >= 4:
				var first_jumps: Array[EnemyBaseType] = game.enemy_manager.get_enemies_in_range(
					enemy.global_position,
					_chain_range(),
					[enemy.get_instance_id()]
				)
				if not first_jumps.is_empty():
					_apply_element(first_jumps[0], &"poison")
		elif element == &"frost":
			_apply_frost_ring(enemy.global_position, 60.0, enemy)
		elif element == &"fire":
			_apply_fire_burst(enemy.global_position, 70.0, enemy)
		elif element == &"poison":
			_create_poison_cloud(enemy.global_position, enemy)
	_try_element_reaction(enemy)
	if bool(feather.payload.get("cycle_echo", false)):
		_apply_four_calamity_echo(enemy.global_position)

func _apply_element(enemy: EnemyBaseType, element: StringName, propagation_depth := 0) -> void:
	var refine: int = build.level(&"calamity_refine")
	var duration_multiplier := 1.0
	if refine >= 2:
		duration_multiplier += 0.20
	if refine >= 4:
		duration_multiplier += 0.20
	var duration := (6.0 if element == &"poison" else 4.5) * duration_multiplier
	var damage_ratio := 0.0
	if element == &"fire":
		damage_ratio = 0.08
	elif element == &"poison":
		damage_ratio = 0.06
	if damage_ratio > 0.0 and refine >= 1:
		damage_ratio *= 1.15
	if damage_ratio > 0.0 and refine >= 3:
		damage_ratio *= 1.20
	if (
		damage_ratio > 0.0
		and refine >= 4
		and enemy.enemy_kind in [&"elite", &"boss"]
		and enemy.status_layers(element) >= 2
	):
		damage_ratio *= 1.15
	var layer_count := 1
	if element == &"poison" and build.level(&"calamity_cycle") >= 3:
		layer_count = 2
	for layer in layer_count:
		var frost_slow := 0.10
		if element == &"frost" and refine >= 1:
			frost_slow = 0.11
		if element == &"frost" and refine >= 3:
			frost_slow = 0.12
		enemy.add_element_status(element, duration, _general_damage(Tuning.FEATHER_DAMAGE * damage_ratio, enemy), 3, propagation_depth, frost_slow)

func _apply_all_elements(enemy: EnemyBaseType) -> void:
	for element: StringName in [&"lightning", &"frost", &"fire", &"poison"]:
		_apply_element(enemy, element)

func _chain_lightning(origin: EnemyBaseType, count: int, range_value: float, damage: float) -> void:
	var candidates: Array[EnemyBaseType] = game.enemy_manager.get_enemies_in_range(
		origin.global_position,
		range_value,
		[origin.get_instance_id()]
	)
	for index in mini(count, candidates.size()):
		var target := candidates[index]
		target.take_damage(_general_damage(damage, target), &"calamity_chain")

func _chain_range() -> float:
	var refine: int = build.level(&"calamity_refine")
	if refine >= 4:
		return 180.0
	if refine >= 2:
		return 145.0
	return 120.0

func _try_element_reaction(enemy: EnemyBaseType) -> void:
	if not enemy.is_active:
		return
	var level: int = build.level(&"calamity_reaction")
	var key := _enemy_key(enemy)
	if float(reaction_cooldowns.get(key, 0.0)) > 0.0:
		return
	var types := enemy.active_status_types()
	var layers := enemy.total_status_layers()
	if level >= 3 and types >= 3:
		var damage_ratio := minf(1.40 + 0.10 * float(maxi(layers - 3, 0)), 2.00)
		if level >= 4:
			damage_ratio = minf(1.90 + 0.10 * float(maxi(layers - 3, 0)), 2.80)
		enemy.take_damage(_general_damage(Tuning.FEATHER_DAMAGE * damage_ratio, enemy), &"calamity_reaction")
		var contagion_radius := (160.0 if level >= 4 else 120.0) * Tuning.CALAMITY_CONTAGION_RANGE_MULTIPLIER
		_copy_status_to_neighbors(enemy, contagion_radius, 2)
		if level >= 4:
			next_element_override = _missing_element(enemy)
	elif types >= 2:
		var damage_ratio := 0.50
		if level >= 1:
			damage_ratio = minf(0.60 + 0.10 * float(maxi(layers - 2, 0)), 1.00)
		if level >= 2:
			damage_ratio = minf(0.85 + 0.15 * float(maxi(layers - 2, 0)), 1.45)
		enemy.take_damage(_general_damage(Tuning.FEATHER_DAMAGE * damage_ratio, enemy), &"calamity_reaction")
		_add_combat_flash(enemy.global_position, 38.0, Color("e8d7ff"), 0.12, &"小劫")
	else:
		return
	reaction_cooldowns[key] = 1.25 if level >= 2 else 1.5

func _apply_frost_ring(center: Vector2, radius: float, primary: EnemyBaseType) -> void:
	for target in game.enemy_manager.get_enemies_in_range(center, radius, [primary.get_instance_id()]):
		_apply_element(target, &"frost")
	_add_combat_flash(center, radius, Color("7de3ff"), 0.22, &"霜环")

func _apply_fire_burst(center: Vector2, radius: float, primary: EnemyBaseType) -> void:
	var targets: Array[EnemyBaseType] = game.enemy_manager.get_enemies_in_range(center, radius, [primary.get_instance_id()])
	for index in mini(3, targets.size()):
		var target := targets[index]
		target.take_damage(_general_damage(Tuning.FEATHER_DAMAGE * 0.45, target), &"calamity_area")
		if target.is_active:
			_apply_element(target, &"fire")
	_add_combat_flash(center, radius, Color("ff765c"), 0.20, &"火爆")

func _create_poison_cloud(center: Vector2, primary: EnemyBaseType) -> void:
	poison_clouds.append({
		"position": center,
		"remaining": 2.0,
		"radius": 80.0,
		"affected": [primary.get_instance_id()],
	})
	_add_combat_flash(center, 80.0, Color("9be36d", 0.55), 2.0, &"毒雾")

func _process_poison_clouds(delta: float) -> void:
	for index in range(poison_clouds.size() - 1, -1, -1):
		var cloud := poison_clouds[index]
		cloud["remaining"] = float(cloud["remaining"]) - delta
		if float(cloud["remaining"]) <= 0.0:
			poison_clouds.remove_at(index)
			continue
		var affected: Array = cloud["affected"]
		for target in game.enemy_manager.get_enemies_in_range(cloud["position"], float(cloud["radius"]), affected):
			_apply_element(target, &"poison")
			affected.append(target.get_instance_id())
		cloud["affected"] = affected
		poison_clouds[index] = cloud

func _apply_four_calamity_echo(center: Vector2) -> void:
	for target in game.enemy_manager.get_enemies_in_range(center, 120.0):
		target.take_damage(_general_damage(Tuning.FEATHER_DAMAGE * 0.90, target), &"calamity_echo")
	_add_combat_flash(center, 120.0, Color("d5b8ff"), 0.32, &"四劫回响")

func _copy_status_to_neighbors(enemy: EnemyBaseType, radius: float, count: int) -> void:
	var candidates: Array[EnemyBaseType] = game.enemy_manager.get_enemies_in_range(enemy.global_position, radius, [enemy.get_instance_id()])
	for index in mini(count, candidates.size()):
		for element_value in enemy.status_effects.keys():
			_apply_element(candidates[index], element_value as StringName)
			break

func _missing_element(enemy: EnemyBaseType) -> StringName:
	for element: StringName in [&"lightning", &"frost", &"fire", &"poison"]:
		if enemy.status_layers(element) == 0:
			return element
	return &"lightning"

func _settle_damage_over_time(enemy: EnemyBaseType, ratio: float) -> void:
	for element: StringName in [&"fire", &"poison"]:
		var status := enemy.status_effects.get(element, {}) as Dictionary
		if not status.is_empty():
			enemy.take_damage(float(status.get("dps", 0.0)) * float(status.get("layers", 0)) * float(status.get("remaining", 0.0)) * ratio, &"damage_over_time")

func _copy_dot_to_neighbors(enemy: EnemyBaseType, radius: float, count: int) -> void:
	var candidates: Array[EnemyBaseType] = game.enemy_manager.get_enemies_in_range(
		enemy.global_position,
		radius,
		[enemy.get_instance_id()]
	)
	for index in mini(count, candidates.size()):
		var target := candidates[index]
		for element: StringName in [&"fire", &"poison"]:
			if enemy.status_layers(element) > 0:
				_apply_element(target, element)

func _on_enemy_defeated(enemy: EnemyBaseType) -> void:
	if build.primary_route == Catalog.ROUTE_TIDE and build.level(&"tide_speed") >= 3:
		next_round_hasted = true
	if build.primary_route == Catalog.ROUTE_CALAMITY:
		_spread_statuses(enemy)
	stone_marks.erase(_enemy_key(enemy))
	reaction_cooldowns.erase(_enemy_key(enemy))

func _spread_statuses(enemy: EnemyBaseType) -> void:
	var level: int = build.level(&"calamity_spread")
	if level <= 0 or enemy.status_effects.is_empty():
		return
	var radius := 130.0
	if level >= 2:
		radius = 165.0
	if level >= 3:
		radius = 190.0
	radius *= Tuning.CALAMITY_CONTAGION_RANGE_MULTIPLIER
	var targets: Array[EnemyBaseType] = game.enemy_manager.get_enemies_in_range(enemy.global_position, radius, [enemy.get_instance_id()])
	if targets.is_empty():
		return
	var statuses: Array[Dictionary] = []
	for element_value in enemy.status_effects.keys():
		var status := (enemy.status_effects[element_value] as Dictionary).duplicate()
		status["element"] = element_value
		statuses.append(status)
	statuses.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["remaining"]) > float(b["remaining"]))
	var spread_count := 2 if level >= 3 else 1
	for index in mini(spread_count, statuses.size()):
		var status := statuses[index]
		var depth := int(status.get("propagation_depth", 0))
		if depth > 0 and (level < 4 or depth >= 2):
			continue
		var retention := 0.50 if depth > 0 else (0.80 if level >= 2 else 0.70)
		var propagated_depth := depth + 1
		var element := status["element"] as StringName
		targets[0].add_element_status(
			element,
			float(status.get("remaining", 0.0)) * retention,
			float(status.get("dps", 0.0)) * retention,
			3,
			propagated_depth,
			float(status.get("slow_per_layer", 0.10))
		)

func _tick_maps(delta: float) -> void:
	var expired_marks: Array[String] = []
	for key_value in stone_marks.keys():
		var key := str(key_value)
		var mark := stone_marks[key] as Dictionary
		mark["remaining"] = float(mark.get("remaining", 0.0)) - delta
		mark["sea_dry_cd"] = maxf(float(mark.get("sea_dry_cd", 0.0)) - delta, 0.0)
		if float(mark["remaining"]) <= 0.0:
			expired_marks.append(key)
		else:
			stone_marks[key] = mark
	for key in expired_marks:
		stone_marks.erase(key)
	var expired_reactions: Array[String] = []
	for key_value in reaction_cooldowns.keys():
		var key := str(key_value)
		reaction_cooldowns[key] = float(reaction_cooldowns[key]) - delta
		if float(reaction_cooldowns[key]) <= 0.0:
			expired_reactions.append(key)
	for key in expired_reactions:
		reaction_cooldowns.erase(key)

func _mark_for(enemy: EnemyBaseType) -> Dictionary:
	return stone_marks.get(_enemy_key(enemy), {"layers": 0, "remaining": 0.0, "hits": 0, "enemy": enemy, "sea_dry_cd": 0.0})

func _enemy_key(enemy: EnemyBaseType) -> String:
	return "%d:%d" % [enemy.get_instance_id(), enemy.activation_serial]

func _critical_damage(base_damage: float) -> float:
	return base_damage * (Tuning.FEATHER_CRITICAL_MULTIPLIER if randf() < Tuning.FEATHER_CRITICAL_CHANCE else 1.0)

func _general_damage(base_damage: float, enemy: EnemyBaseType) -> float:
	var health_ratio := 0.0
	if is_instance_valid(enemy) and enemy.max_health > 0.0:
		health_ratio = enemy.health / enemy.max_health
	return base_damage * build.total_damage_multiplier(health_ratio)

func _nearest_visible_enemy(origin: Vector2, maximum_range: float, margin: float) -> EnemyBaseType:
	var nearest: EnemyBaseType
	var nearest_distance_squared := maximum_range * maximum_range
	for enemy in game.enemy_manager.active_enemies:
		if not is_instance_valid(enemy) or not enemy.is_active:
			continue
		if not game.enemy_manager.is_position_visible(enemy.global_position, margin):
			continue
		var distance_squared := origin.distance_squared_to(enemy.global_position)
		if distance_squared < nearest_distance_squared:
			nearest_distance_squared = distance_squared
			nearest = enemy
	return nearest

func on_stone_pierce_finished(position: Vector2, payload: Dictionary) -> void:
	if not build.is_awakened() or not bool(payload.get("guaranteed_critical", false)):
		return
	var excluded: Array = payload.get("visited", [])
	for target in game.enemy_manager.get_enemies_in_range(position, 80.0, excluded):
		target.take_damage(_general_damage(Tuning.FEATHER_DAMAGE, target), &"stone_awakening")
	_add_combat_flash(position, 80.0, Color("fff0a8"), 0.28, &"贯日")

func on_stone_pierce_started(position: Vector2, direction: Vector2, payload: Dictionary) -> void:
	var distance := float(payload.get("pierce_distance", 300.0))
	var width := 8.0 if build.level(&"stone_giant") < 2 else 12.0
	var color := Color("fff2b2") if bool(payload.get("critical", false)) else Color("d88945")
	combat_flashes.append({
		"kind": &"line",
		"start": position,
		"end": position + direction.normalized() * distance,
		"width": width,
		"color": color,
		"remaining": 0.20,
		"duration": 0.20,
		"label": &"贯穿轨迹",
	})
	queue_redraw()

func _add_combat_flash(position: Vector2, radius: float, color: Color, duration: float, label: StringName) -> void:
	combat_flashes.append({
		"position": position,
		"radius": radius,
		"color": color,
		"remaining": duration,
		"duration": duration,
		"label": label,
	})
	queue_redraw()

func _tick_combat_flashes(delta: float) -> void:
	for index in range(combat_flashes.size() - 1, -1, -1):
		var flash := combat_flashes[index]
		flash["remaining"] = float(flash["remaining"]) - delta
		if float(flash["remaining"]) <= 0.0:
			combat_flashes.remove_at(index)
		else:
			combat_flashes[index] = flash
	queue_redraw()

func _spawn_feather(target: EnemyBaseType, payload: Dictionary) -> void:
	if not is_instance_valid(target):
		return
	var feather := projectile_pool.call("acquire") as StoneFeatherType
	if not feather.released.is_connected(game._on_feather_released):
		feather.released.connect(game._on_feather_released)
	feather.setup_skill(game, self, game.player.global_position, target, payload)

func _element_color(element: StringName) -> Color:
	match element:
		&"lightning":
			return Color("ffe56d")
		&"frost":
			return Color("7de3ff")
		&"fire":
			return Color("ff765c")
		_:
			return Color("9be36d")

func _draw() -> void:
	if not enabled:
		return
	if build.primary_route == Catalog.ROUTE_STONE:
		for mark_value in stone_marks.values():
			var mark := mark_value as Dictionary
			var enemy := mark.get("enemy") as EnemyBaseType
			if is_instance_valid(enemy) and enemy.is_active:
				for index in int(mark.get("layers", 0)):
					draw_circle(enemy.global_position + Vector2(-10.0 + index * 4.0, -28.0), 2.0, Color("f5bc72"))
	for flash_value in combat_flashes:
		var flash := flash_value as Dictionary
		var duration := maxf(float(flash.get("duration", 0.1)), 0.01)
		var alpha := clampf(float(flash.get("remaining", 0.0)) / duration, 0.0, 1.0)
		var color: Color = flash.get("color", Color.WHITE)
		color.a *= alpha
		if flash.get("kind", &"circle") == &"line":
			var start: Vector2 = flash.get("start", Vector2.ZERO)
			var end: Vector2 = flash.get("end", start)
			draw_line(start, end, color, float(flash.get("width", 8.0)) * maxf(alpha, 0.25), true)
			continue
		var position: Vector2 = flash.get("position", Vector2.ZERO)
		var radius := float(flash.get("radius", 40.0))
		draw_arc(position, radius, 0.0, TAU, 48, color, 4.0)
		if flash.get("label", &"") == &"毒雾":
			draw_circle(position, radius * 0.82, Color(color, color.a * 0.18))
