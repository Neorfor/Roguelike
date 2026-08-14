class_name EnemyManager
extends Node2D

const Tuning = preload("res://data/combat_tuning.gd")
const ScenePoolType = preload("res://scripts/core/scene_pool.gd")
const EnemyBaseType = preload("res://scripts/actors/enemy_base.gd")
const PlayerType = preload("res://scripts/actors/player.gd")
const SPIRIT_SCENE := preload("res://scenes/actors/wandering_spirit.tscn")
const BEAST_SCENE := preload("res://scenes/actors/corrupted_beast.tscn")
const BONE_DEMON_SCENE := preload("res://scenes/actors/bone_sinking_demon.tscn")
const BOSS_SCENE := preload("res://scenes/actors/drowned_colossus.tscn")

signal enemy_killed(kind: StringName, death_position: Vector2, drops_rewards: bool)
signal enemy_defeated(enemy: EnemyBase)
signal enemy_damaged(kind: StringName, amount: float, source_category: StringName)
signal enemy_recycled(kind: StringName)
signal boss_announced
signal boss_spawned(boss: EnemyBase)
signal boss_defeated

var player: PlayerType
var active_enemies: Array[EnemyBaseType] = []
var spawning_enabled := false
var elapsed_time := 0.0
var held_recycle_slots := 0
var _configured := false
var _spawn_tokens := 0.0
var _last_spawn_angle := NAN
var _pools: Dictionary = {}
var _slot_return_timers: Array[float] = []
var _spatial_grid: Dictionary = {}
var _lunge_owners: Dictionary = {}
var _recent_kill_times: Array[float] = []
var _spawn_lane_counters: Array[int] = [0, 0, 0, 0]
var _contact_slot_counter := 0
var _surge_active := false
var _elite_event_index := 0
var _second_elite_ready_time := -1.0
var _active_elite: EnemyBaseType
var _boss_sequence_started := false
var _boss_prepare_remaining := 0.0
var _ordinary_spawning_stopped := false
var _active_boss: EnemyBaseType
var _high_pressure_time := 0.0
var _full_pressure_time := 0.0
var _spawn_paused_by_cap := false

func configure(player_node: PlayerType) -> void:
	player = player_node
	if not _configured:
		_pools[&"wandering_spirit"] = ScenePoolType.new(SPIRIT_SCENE, self, 12)
		_pools[&"corrupted_beast"] = ScenePoolType.new(BEAST_SCENE, self, 4)
		_pools[&"bone_demon"] = ScenePoolType.new(BONE_DEMON_SCENE, self, 1)
		_pools[&"boss"] = ScenePoolType.new(BOSS_SCENE, self, 1)
		_configured = true
	spawning_enabled = true
	for sector in Tuning.SPAWN_SECTOR_COUNT:
		for slot in Tuning.SPAWN_MIN_PER_SECTOR:
			var slot_ratio := 0.5 if Tuning.SPAWN_MIN_PER_SECTOR <= 1 else float(slot) / float(Tuning.SPAWN_MIN_PER_SECTOR - 1)
			var angle_offset := lerpf(-Tuning.SPAWN_SECTOR_ANGLE_SPREAD, Tuning.SPAWN_SECTOR_ANGLE_SPREAD, slot_ratio)
			spawn_enemy(&"wandering_spirit", _sector_center_angle(sector) + angle_offset, true)
	_rebuild_spatial_grid()

func _physics_process(delta: float) -> void:
	if not _configured:
		return
	_update_return_slots(delta)
	_rebuild_spatial_grid()
	if not spawning_enabled or not is_instance_valid(player) or player.is_dead:
		return
	elapsed_time += delta
	_process_boss_sequence(delta)
	if not _ordinary_spawning_stopped:
		_process_elite_events()
	_trim_recent_kills()
	if _ordinary_spawning_stopped:
		return
	var target := current_target_enemy_count()
	var effective_count := effective_enemy_count()
	_update_density_protection(delta, effective_count)
	var low_health := player.health / maxf(player.max_health, 1.0) < Tuning.SPAWN_LOW_HEALTH_RATIO
	if low_health:
		_surge_active = false
	var surge_allowed := not low_health and (elapsed_time >= 120.0 or recent_kill_rate() >= 2.0)
	if _surge_active and effective_count >= roundi(float(target) * Tuning.SPAWN_SURGE_RECOVERY):
		_surge_active = false
	elif surge_allowed and not _surge_active and effective_count < roundi(float(target) * Tuning.SPAWN_SURGE_THRESHOLD):
		_surge_active = true
	if effective_count < target:
		_spawn_tokens = minf(_spawn_tokens + current_spawn_rate() * delta, Tuning.SPAWN_TOKEN_LIMIT)
	else:
		_spawn_tokens = minf(_spawn_tokens, 1.0)
	var spawned_this_frame := 0
	while (
		_spawn_tokens >= 1.0
		and effective_enemy_count() < current_enemy_cap()
		and spawned_this_frame < 4
	):
		var sector := _most_deficient_edge_sector()
		if sector < 0:
			sector = _least_populated_edge_sector()
		spawn_enemy(_choose_spawn_kind(), _lane_angle_for_sector(sector))
		_spawn_tokens -= 1.0
		spawned_this_frame += 1

func stop() -> void:
	spawning_enabled = false
	for enemy in active_enemies:
		enemy.set_physics_process(false)

func effective_enemy_count() -> int:
	var ordinary_count := 0
	for enemy in active_enemies:
		if is_instance_valid(enemy) and enemy.is_active and enemy.enemy_kind not in [&"bone_demon", &"boss"]:
			ordinary_count += 1
	return ordinary_count + held_recycle_slots

func current_wave_index() -> int:
	return clampi(floori(elapsed_time / 60.0), 0, Tuning.WAVE_SPAWN_RATES.size() - 1)

func current_enemy_cap() -> int:
	return int(Tuning.WAVE_ENEMY_CAPS[current_wave_index()])

func current_target_enemy_count() -> int:
	return maxi(Tuning.SPAWN_SECTOR_COUNT * Tuning.SPAWN_MIN_PER_SECTOR, roundi(float(current_enemy_cap()) * Tuning.WAVE_TARGET_RATIO))

func current_edge_reserve() -> int:
	return int(Tuning.WAVE_EDGE_RESERVES[current_wave_index()])

func recent_kill_rate() -> float:
	return float(_recent_kill_times.size()) / Tuning.SPAWN_KILL_RATE_WINDOW

func current_spawn_rate() -> float:
	if _ordinary_spawning_stopped:
		return 0.0
	var base_rate := float(Tuning.WAVE_SPAWN_RATES[current_wave_index()])
	var low_health := is_instance_valid(player) and player.health / maxf(player.max_health, 1.0) < Tuning.SPAWN_LOW_HEALTH_RATIO
	var responsive_rate := base_rate if low_health else maxf(base_rate, recent_kill_rate() * Tuning.SPAWN_KILL_RESPONSE)
	if _surge_active and not low_health:
		responsive_rate = maxf(responsive_rate, Tuning.SPAWN_SURGE_RATE_MIN)
	var maximum_rate := Tuning.SPAWN_SURGE_RATE_MAX if _surge_active else Tuning.SPAWN_CATCHUP_RATE_MAX
	var result := minf(responsive_rate, maximum_rate)
	if has_active_elite() and not low_health:
		# 精英事件提高常态杂兵压力；结果仍受当前补场安全上限约束。
		result = minf(result * Tuning.BONE_DEMON_SPAWN_RATE_MULTIPLIER, maximum_rate)
	if _high_pressure_time >= Tuning.SPAWN_HIGH_PRESSURE_TIME:
		result *= Tuning.SPAWN_HIGH_PRESSURE_RATE_MULTIPLIER
	if _spawn_paused_by_cap:
		return 0.0
	return result

func density_protection_state() -> StringName:
	if _ordinary_spawning_stopped:
		return &"boss"
	if _spawn_paused_by_cap:
		return &"full_pause"
	if is_instance_valid(player) and player.health / maxf(player.max_health, 1.0) < Tuning.SPAWN_LOW_HEALTH_RATIO:
		return &"low_health"
	if _high_pressure_time >= Tuning.SPAWN_HIGH_PRESSURE_TIME:
		return &"high_pressure"
	if _surge_active:
		return &"surge"
	return &"normal"

func _update_density_protection(delta: float, effective_count: int) -> void:
	var cap := current_enemy_cap()
	var ratio := float(effective_count) / float(maxi(cap, 1))
	if ratio >= Tuning.SPAWN_HIGH_PRESSURE_RATIO:
		_high_pressure_time += delta
	else:
		_high_pressure_time = 0.0
	if _spawn_paused_by_cap:
		if ratio <= Tuning.SPAWN_FULL_RECOVERY_RATIO:
			_spawn_paused_by_cap = false
			_full_pressure_time = 0.0
			_high_pressure_time = 0.0
		return
	if effective_count >= cap:
		_full_pressure_time += delta
		if _full_pressure_time >= Tuning.SPAWN_FULL_PRESSURE_TIME:
			_spawn_paused_by_cap = true
	else:
		_full_pressure_time = 0.0

func has_active_elite() -> bool:
	return is_instance_valid(_active_elite) and _active_elite.is_active

func active_elite() -> EnemyBaseType:
	return _active_elite if has_active_elite() else null

func elite_event_index() -> int:
	return _elite_event_index

func boss_sequence_started() -> bool:
	return _boss_sequence_started

func has_active_boss() -> bool:
	return is_instance_valid(_active_boss) and _active_boss.is_active

func active_boss() -> EnemyBaseType:
	return _active_boss if has_active_boss() else null

func boss_prepare_remaining() -> float:
	return _boss_prepare_remaining

func _process_boss_sequence(delta: float) -> void:
	if not _boss_sequence_started and elapsed_time >= Tuning.BOSS_START_TIME:
		_boss_sequence_started = true
		_ordinary_spawning_stopped = true
		_spawn_tokens = 0.0
		_boss_prepare_remaining = Tuning.BOSS_PREPARE_TIME
		boss_announced.emit()
		return
	if not _boss_sequence_started or has_active_boss() or _boss_prepare_remaining <= 0.0:
		return
	_boss_prepare_remaining = maxf(_boss_prepare_remaining - delta, 0.0)
	if _boss_prepare_remaining <= 0.0:
		_spawn_boss()

func _spawn_boss() -> EnemyBaseType:
	if has_active_boss():
		return _active_boss
	var pool: ScenePoolType = _pools[&"boss"]
	var boss := pool.acquire() as EnemyBaseType
	_register_enemy_signals(boss)
	var angle := randf_range(0.0, TAU)
	var boss_position := player.global_position + Vector2.from_angle(angle) * randf_range(750.0, 900.0)
	boss.activate(self, player, boss_position)
	boss.set_approach_direction(angle, _contact_slot_counter, _sector_for_angle(angle))
	active_enemies.append(boss)
	_active_boss = boss
	boss_spawned.emit(boss)
	return boss

func boss_summon_count() -> int:
	var count := 0
	for enemy in active_enemies:
		if is_instance_valid(enemy) and enemy.is_active and enemy.is_boss_summon:
			count += 1
	return count

func build_boss_summon_points(center: Vector2, requested: int) -> Array[Vector2]:
	var result: Array[Vector2] = []
	var available := mini(requested, Tuning.BOSS_SUMMON_CAP - boss_summon_count())
	for index in available:
		var angle := TAU * float(index) / float(maxi(available, 1)) + randf_range(-0.10, 0.10)
		var point := center + Vector2.from_angle(angle) * randf_range(Tuning.BOSS_SUMMON_RADIUS_MIN, Tuning.BOSS_SUMMON_RADIUS_MAX)
		if point.distance_to(player.global_position) < Tuning.BOSS_SUMMON_PLAYER_CLEARANCE:
			var away := player.global_position.direction_to(point)
			if away == Vector2.ZERO:
				away = Vector2.from_angle(angle)
			point = player.global_position + away * Tuning.BOSS_SUMMON_PLAYER_CLEARANCE
		result.append(point)
	return result

func spawn_boss_minions(points: Array[Vector2]) -> void:
	var available := mini(points.size(), Tuning.BOSS_SUMMON_CAP - boss_summon_count())
	for index in available:
		var kind := &"wandering_spirit" if index < Tuning.BOSS_SUMMON_SPIRITS else &"corrupted_beast"
		var summon := spawn_enemy(kind, 0.0, true)
		if not is_instance_valid(summon):
			continue
		summon.global_position = points[index]
		summon.max_health *= 0.80
		summon.health = summon.max_health
		summon.drops_rewards = false
		summon.is_boss_summon = true
		summon.contributes_edge_pressure = false

func _process_elite_events() -> void:
	if _elite_event_index == 0 and elapsed_time >= Tuning.BONE_DEMON_FIRST_EVENT_TIME:
		_spawn_bone_demon(false)
		_elite_event_index = 1
		return
	if _elite_event_index != 1 or elapsed_time < Tuning.BONE_DEMON_SECOND_EVENT_TIME:
		return
	if has_active_elite():
		return
	if _second_elite_ready_time < 0.0:
		_second_elite_ready_time = elapsed_time
	if elapsed_time >= _second_elite_ready_time:
		_spawn_bone_demon(true)
		_elite_event_index = 2
		_second_elite_ready_time = -1.0

func _spawn_bone_demon(enhanced: bool) -> EnemyBaseType:
	if has_active_elite():
		return _active_elite
	var pool: ScenePoolType = _pools[&"bone_demon"]
	var elite := pool.acquire() as EnemyBaseType
	_register_enemy_signals(elite)
	var angle := _lane_angle_for_sector(_least_populated_edge_sector())
	elite.call("activate_elite", self, player, _calculate_spawn_position(angle), enhanced)
	elite.set_approach_direction(angle, _contact_slot_counter, _sector_for_angle(angle))
	_contact_slot_counter = (_contact_slot_counter + 5) % Tuning.ENEMY_CONTACT_SLOT_COUNT
	active_enemies.append(elite)
	_active_elite = elite
	return elite

func get_nearest_enemy(origin: Vector2, maximum_range: float) -> EnemyBaseType:
	var nearest: EnemyBaseType
	var nearest_distance_squared := maximum_range * maximum_range
	for enemy in active_enemies:
		if not is_instance_valid(enemy) or not enemy.is_active:
			continue
		var distance_squared := origin.distance_squared_to(enemy.global_position)
		if distance_squared < nearest_distance_squared:
			nearest_distance_squared = distance_squared
			nearest = enemy
	return nearest

func get_enemies_in_range(origin: Vector2, maximum_range: float, excluded_ids: Array = []) -> Array[EnemyBaseType]:
	var result: Array[EnemyBaseType] = []
	var maximum_squared := maximum_range * maximum_range
	for enemy in active_enemies:
		if not is_instance_valid(enemy) or not enemy.is_active:
			continue
		if enemy.get_instance_id() in excluded_ids:
			continue
		if origin.distance_squared_to(enemy.global_position) <= maximum_squared:
			result.append(enemy)
	result.sort_custom(func(a: EnemyBaseType, b: EnemyBaseType) -> bool:
		return origin.distance_squared_to(a.global_position) < origin.distance_squared_to(b.global_position)
	)
	return result

func spawn_enemy(kind: StringName, forced_angle := NAN, ignore_cap := false) -> EnemyBaseType:
	if not _configured or not _pools.has(kind):
		return null
	if not ignore_cap and effective_enemy_count() >= current_enemy_cap():
		return null
	var pool: ScenePoolType = _pools[kind]
	var enemy := pool.acquire() as EnemyBaseType
	_register_enemy_signals(enemy)
	var sector := _least_populated_edge_sector()
	var angle := _lane_angle_for_sector(sector) if is_nan(forced_angle) else forced_angle
	if not is_nan(forced_angle):
		sector = _sector_for_angle(angle)
	if kind == &"bone_demon":
		enemy.call("activate_elite", self, player, _calculate_spawn_position(angle), false)
	else:
		enemy.activate(self, player, _calculate_spawn_position(angle))
	var wave_index := current_wave_index()
	var growth_steps := maxi(wave_index - 2, 0)
	if kind not in [&"bone_demon", &"boss"]:
		enemy.apply_wave_scaling(
			1.0 + 0.06 * float(growth_steps),
			1.0 + 0.015 * float(growth_steps),
			1.0 + 0.04 * float(growth_steps)
		)
	enemy.set_approach_direction(angle, _contact_slot_counter, sector)
	_contact_slot_counter = (_contact_slot_counter + 5) % Tuning.ENEMY_CONTACT_SLOT_COUNT
	active_enemies.append(enemy)
	return enemy

func release_enemy_for_test(enemy: EnemyBaseType, killed := false) -> void:
	if enemy.is_active:
		enemy._request_release(killed)

func remove_enemy_without_result_for_test(enemy: EnemyBaseType) -> void:
	if not enemy.is_active:
		return
	active_enemies.erase(enemy)
	if enemy == _active_elite:
		_active_elite = null
	if enemy == _active_boss:
		_active_boss = null
	release_lunge_slot(enemy)
	var pool: ScenePoolType = _pools[enemy.enemy_kind]
	pool.release(enemy)
	_rebuild_spatial_grid()

func is_position_visible(world_position: Vector2, margin := 0.0) -> bool:
	var screen_position := get_viewport().get_canvas_transform() * world_position
	var viewport_rect := Rect2(Vector2.ZERO, get_viewport_rect().size).grow(margin)
	return viewport_rect.has_point(screen_position)

func request_lunge_slot(enemy: EnemyBaseType) -> bool:
	var id := enemy.get_instance_id()
	if _lunge_owners.has(id):
		return true
	if _lunge_owners.size() >= Tuning.MAX_CONCURRENT_BEAST_LUNGES:
		return false
	_lunge_owners[id] = true
	return true

func release_lunge_slot(enemy: EnemyBaseType) -> void:
	_lunge_owners.erase(enemy.get_instance_id())

func active_lunge_slots() -> int:
	return _lunge_owners.size()

func get_pool_available_count(kind: StringName) -> int:
	if not _pools.has(kind):
		return 0
	var pool: ScenePoolType = _pools[kind]
	return pool.available_count()

func get_pool_total_created(kind: StringName) -> int:
	if not _pools.has(kind):
		return 0
	var pool: ScenePoolType = _pools[kind]
	return pool.total_created

func sector_counts() -> Array[int]:
	var counts: Array[int] = [0, 0, 0, 0]
	if not is_instance_valid(player):
		return counts
	for enemy in active_enemies:
		if enemy.is_active:
			counts[_sector_for_position(enemy.global_position)] += 1
	return counts

func edge_reserve_counts() -> Array[int]:
	var counts: Array[int] = [0, 0, 0, 0]
	for enemy in active_enemies:
		if enemy.is_active and enemy.contributes_edge_pressure:
			counts[enemy.spawn_sector] += 1
	return counts

func get_separation_velocity(enemy: EnemyBaseType) -> Vector2:
	if not enemy.is_active:
		return Vector2.ZERO
	var center_cell := _spatial_cell(enemy.global_position)
	var push := Vector2.ZERO
	for y in range(-1, 2):
		for x in range(-1, 2):
			var cell := center_cell + Vector2i(x, y)
			var neighbors: Array = _spatial_grid.get(cell, [])
			for neighbor_value in neighbors:
				var neighbor := neighbor_value as EnemyBaseType
				if not is_instance_valid(neighbor) or neighbor == enemy or not neighbor.is_active:
					continue
				var offset := enemy.global_position - neighbor.global_position
				var desired_distance := enemy.collision_radius + neighbor.collision_radius + Tuning.ENEMY_SEPARATION_PADDING
				var distance_squared := offset.length_squared()
				if distance_squared >= desired_distance * desired_distance:
					continue
				if distance_squared < 0.001:
					var angle := fmod(float(enemy.get_instance_id()), 360.0) * PI / 180.0
					push += Vector2.from_angle(angle)
				else:
					var distance := sqrt(distance_squared)
					push += offset / distance * (1.0 - distance / desired_distance)
	return push.limit_length(1.0) * Tuning.ENEMY_SEPARATION_STRENGTH

func _choose_spawn_kind() -> StringName:
	var ratios := [0.0, 0.15, 0.25, 0.30, 0.35, 0.40, 0.45, 0.50, 0.55, 0.60]
	return &"corrupted_beast" if randf() < float(ratios[current_wave_index()]) else &"wandering_spirit"

func _choose_spawn_angle() -> float:
	var angle := randf_range(0.0, TAU)
	if not is_nan(_last_spawn_angle):
		for attempt in 4:
			if absf(angle_difference(_last_spawn_angle, angle)) >= PI / 3.0:
				break
			angle = randf_range(0.0, TAU)
	_last_spawn_angle = angle
	return angle

func _most_deficient_edge_sector() -> int:
	var counts := edge_reserve_counts()
	var selected := -1
	var largest_deficit := 0
	for sector in Tuning.SPAWN_SECTOR_COUNT:
		var deficit := current_edge_reserve() - counts[sector]
		if deficit > largest_deficit:
			largest_deficit = deficit
			selected = sector
	return selected

func _least_populated_edge_sector() -> int:
	var counts := edge_reserve_counts()
	var selected := 0
	for sector in range(1, Tuning.SPAWN_SECTOR_COUNT):
		if counts[sector] < counts[selected]:
			selected = sector
	return selected

func _sector_for_position(world_position: Vector2) -> int:
	var relative := world_position - player.global_position
	if absf(relative.x) >= absf(relative.y):
		return 1 if relative.x >= 0.0 else 3
	return 2 if relative.y >= 0.0 else 0

func _sector_center_angle(sector: int) -> float:
	match sector:
		0:
			return -PI * 0.5
		1:
			return 0.0
		2:
			return PI * 0.5
		_:
			return PI

func _random_angle_for_sector(sector: int) -> float:
	return _sector_center_angle(sector) + randf_range(
		-Tuning.SPAWN_SECTOR_ANGLE_SPREAD,
		Tuning.SPAWN_SECTOR_ANGLE_SPREAD
	)

func _lane_angle_for_sector(sector: int) -> float:
	var lane_offsets := [-1.0, -0.5, 0.0, 0.5, 1.0]
	var lane_index := _spawn_lane_counters[sector] % lane_offsets.size()
	_spawn_lane_counters[sector] += 1
	return _sector_center_angle(sector) + float(lane_offsets[lane_index]) * Tuning.SPAWN_LANE_ANGLE_SPREAD + randf_range(-0.045, 0.045)

func _sector_for_angle(angle: float) -> int:
	var direction := Vector2.from_angle(angle)
	if absf(direction.x) >= absf(direction.y):
		return 1 if direction.x >= 0.0 else 3
	return 2 if direction.y >= 0.0 else 0

func _calculate_spawn_position(angle: float) -> Vector2:
	var direction := Vector2.from_angle(angle)
	var half_viewport := get_viewport_rect().size * 0.5
	var x_distance := INF if absf(direction.x) < 0.001 else half_viewport.x / absf(direction.x)
	var y_distance := INF if absf(direction.y) < 0.001 else half_viewport.y / absf(direction.y)
	var edge_distance := minf(x_distance, y_distance)
	var spawn_distance := maxf(
		edge_distance + randf_range(Tuning.ENEMY_SPAWN_MARGIN_MIN, Tuning.ENEMY_SPAWN_MARGIN_MAX),
		Tuning.ENEMY_MIN_SPAWN_DISTANCE
	)
	return player.global_position + direction * spawn_distance

func _on_enemy_released(enemy: EnemyBaseType, killed: bool) -> void:
	var death_position := enemy.global_position
	active_enemies.erase(enemy)
	if enemy == _active_elite:
		_active_elite = null
		if _elite_event_index == 1 and elapsed_time >= Tuning.BONE_DEMON_SECOND_EVENT_TIME:
			_second_elite_ready_time = elapsed_time + Tuning.BONE_DEMON_DELAY_AFTER_DEATH
	if enemy == _active_boss:
		_active_boss = null
	release_lunge_slot(enemy)
	var pool: ScenePoolType = _pools[enemy.enemy_kind]
	if killed:
		_recent_kill_times.append(elapsed_time)
		enemy_defeated.emit(enemy)
		enemy_killed.emit(enemy.enemy_kind, death_position, enemy.drops_rewards)
		if enemy.enemy_kind == &"boss":
			boss_defeated.emit()
	else:
		held_recycle_slots += 1
		_slot_return_timers.append(Tuning.RECYCLED_SLOT_RETURN_DELAY)
		enemy_recycled.emit(enemy.enemy_kind)
	pool.release(enemy)
	_rebuild_spatial_grid()

func _register_enemy_signals(enemy: EnemyBaseType) -> void:
	if not enemy.released.is_connected(_on_enemy_released):
		enemy.released.connect(_on_enemy_released)
	if not enemy.damaged.is_connected(_on_enemy_damaged):
		enemy.damaged.connect(_on_enemy_damaged)

func _on_enemy_damaged(enemy: EnemyBaseType, amount: float, source_category: StringName) -> void:
	enemy_damaged.emit(enemy.enemy_kind, amount, source_category)

func _update_return_slots(delta: float) -> void:
	for index in range(_slot_return_timers.size() - 1, -1, -1):
		_slot_return_timers[index] -= delta
		if _slot_return_timers[index] <= 0.0:
			_slot_return_timers.remove_at(index)
			held_recycle_slots = maxi(held_recycle_slots - 1, 0)

func _trim_recent_kills() -> void:
	var cutoff := elapsed_time - Tuning.SPAWN_KILL_RATE_WINDOW
	while not _recent_kill_times.is_empty() and _recent_kill_times[0] < cutoff:
		_recent_kill_times.pop_front()

func _rebuild_spatial_grid() -> void:
	_spatial_grid.clear()
	for enemy in active_enemies:
		if not is_instance_valid(enemy) or not enemy.is_active:
			continue
		var cell := _spatial_cell(enemy.global_position)
		var bucket: Array = _spatial_grid.get(cell, [])
		bucket.append(enemy)
		_spatial_grid[cell] = bucket

func _spatial_cell(world_position: Vector2) -> Vector2i:
	return Vector2i(
		floori(world_position.x / Tuning.ENEMY_SPATIAL_CELL_SIZE),
		floori(world_position.y / Tuning.ENEMY_SPATIAL_CELL_SIZE)
	)
