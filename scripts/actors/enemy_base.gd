class_name EnemyBase
extends CharacterBody2D

const Tuning = preload("res://data/combat_tuning.gd")
const PlayerType = preload("res://scripts/actors/player.gd")

signal released(enemy: EnemyBase, killed: bool)
signal damaged(enemy: EnemyBase, amount: float, source_category: StringName)

var manager: Node
var target: PlayerType
var enemy_kind: StringName = &"enemy"
var max_health := 1.0
var health := 1.0
var move_speed := 0.0
var collision_radius := 1.0
var contact_damage := 0.0
var is_active := false
var approach_offset := Vector2.ZERO
var approach_waypoint_offset := Vector2.ZERO
var spawn_sector := 0
var contributes_edge_pressure := true
var is_engaging := false
var wave_damage_multiplier := 1.0
var is_persistent := false
var control_duration_multiplier := 1.0
var drops_rewards := true
var is_boss_summon := false
var activation_serial := 0
var status_effects: Dictionary = {}
var immobilized_remaining := 0.0
var _far_time := 0.0
var _flash_remaining := 0.0

func activate(manager_ref: Node, player: PlayerType, spawn_position: Vector2) -> void:
	_activate_common(manager_ref, player, spawn_position, 1.0, 0.0, 1.0, 0.0, &"enemy")

func _activate_common(
	manager_ref: Node,
	player: PlayerType,
	spawn_position: Vector2,
	maximum_health: float,
	base_move_speed: float,
	base_collision_radius: float,
	base_contact_damage: float,
	kind: StringName
) -> void:
	manager = manager_ref
	target = player
	global_position = spawn_position
	max_health = maximum_health
	health = maximum_health
	move_speed = base_move_speed
	collision_radius = base_collision_radius
	contact_damage = base_contact_damage
	enemy_kind = kind
	_far_time = 0.0
	_flash_remaining = 0.0
	velocity = Vector2.ZERO
	is_active = true
	activation_serial += 1
	status_effects.clear()
	immobilized_remaining = 0.0
	approach_offset = Vector2.ZERO
	approach_waypoint_offset = Vector2.ZERO
	contributes_edge_pressure = true
	is_engaging = false
	wave_damage_multiplier = 1.0
	is_persistent = false
	control_duration_multiplier = 1.0
	drops_rewards = true
	is_boss_summon = false
	visible = true
	set_physics_process(true)
	queue_redraw()

func deactivate() -> void:
	is_active = false
	visible = false
	velocity = Vector2.ZERO
	set_physics_process(false)
	status_effects.clear()
	immobilized_remaining = 0.0

func take_damage(amount: float, source_category: StringName = &"unclassified") -> void:
	if not is_active:
		return
	var applied := minf(maxf(amount, 0.0), health)
	health -= amount
	if applied > 0.0:
		damaged.emit(self, applied, source_category)
	_flash_remaining = 0.08
	queue_redraw()
	if health <= 0.0:
		_request_release(true)

func _common_tick(delta: float) -> bool:
	if not is_active or not is_instance_valid(target) or target.is_dead:
		return false
	_flash_remaining = maxf(_flash_remaining - delta, 0.0)
	_tick_status_effects(delta)
	if not is_active:
		return false
	var distance_to_player := global_position.distance_to(target.global_position)
	if distance_to_player <= Tuning.ENEMY_EDGE_PRESSURE_DISTANCE:
		contributes_edge_pressure = false
	var position_visible := bool(manager.call("is_position_visible", global_position, collision_radius))
	if is_persistent and distance_to_player > Tuning.ENEMY_RECYCLE_DISTANCE and not position_visible:
		var return_direction := target.global_position.direction_to(global_position)
		if return_direction == Vector2.ZERO:
			return_direction = Vector2.RIGHT
		global_position = target.global_position + return_direction * Tuning.ENEMY_MIN_SPAWN_DISTANCE
		_far_time = 0.0
	elif distance_to_player > Tuning.ENEMY_RECYCLE_DISTANCE and not position_visible:
		_far_time += delta
		if _far_time >= Tuning.ENEMY_RECYCLE_DELAY:
			_request_release(false)
			return false
	else:
		_far_time = 0.0
	return true

func _chase_with_separation(desired_velocity: Vector2) -> void:
	var separation_velocity: Vector2 = manager.call("get_separation_velocity", self)
	velocity = (desired_velocity + separation_velocity).limit_length(move_speed * movement_multiplier())
	move_and_slide()

func add_element_status(
	element: StringName,
	duration: float,
	damage_per_second: float,
	maximum_layers := 3,
	propagation_depth := 0,
	slow_per_layer := 0.10
) -> int:
	if element == &"frost":
		duration *= control_duration_multiplier
	var status: Dictionary = status_effects.get(element, {
		"layers": 0,
		"remaining": 0.0,
		"dps": 0.0,
		"propagation_depth": propagation_depth,
	})
	status["layers"] = mini(int(status["layers"]) + 1, maximum_layers)
	status["remaining"] = maxf(float(status["remaining"]), duration)
	status["dps"] = damage_per_second
	status["propagation_depth"] = mini(int(status["propagation_depth"]), propagation_depth)
	status["slow_per_layer"] = slow_per_layer
	status_effects[element] = status
	queue_redraw()
	return int(status["layers"])

func status_layers(element: StringName) -> int:
	return int((status_effects.get(element, {}) as Dictionary).get("layers", 0))

func active_status_types() -> int:
	return status_effects.size()

func total_status_layers() -> int:
	var total := 0
	for status_value in status_effects.values():
		total += int((status_value as Dictionary).get("layers", 0))
	return total

func movement_multiplier() -> float:
	if immobilized_remaining > 0.0 and enemy_kind != &"boss":
		return 0.0
	var frost_layers := status_layers(&"frost")
	if frost_layers <= 0:
		return 1.0
	var frost := status_effects.get(&"frost", {}) as Dictionary
	var per_layer := float(frost.get("slow_per_layer", 0.10))
	if enemy_kind == &"boss":
		per_layer *= 0.5
	var minimum_multiplier := 0.85 if enemy_kind == &"boss" else 0.64
	return maxf(minimum_multiplier, 1.0 - per_layer * float(frost_layers))

func immobilize(duration: float) -> void:
	immobilized_remaining = maxf(immobilized_remaining, duration * control_duration_multiplier)

func _tick_status_effects(delta: float) -> void:
	immobilized_remaining = maxf(immobilized_remaining - delta, 0.0)
	var expired: Array[StringName] = []
	for element_value in status_effects.keys():
		var element := element_value as StringName
		var status := status_effects[element] as Dictionary
		status["remaining"] = float(status["remaining"]) - delta
		var dps := float(status.get("dps", 0.0)) * float(status.get("layers", 0))
		if dps > 0.0:
			take_damage(dps * delta, &"damage_over_time")
			if not is_active:
				return
		if float(status["remaining"]) <= 0.0:
			expired.append(element)
		else:
			status_effects[element] = status
	for element in expired:
		status_effects.erase(element)

func _draw_status_icons() -> void:
	var index := 0
	var colors := {
		&"lightning": Color("ffe56d"),
		&"frost": Color("7de3ff"),
		&"fire": Color("ff765c"),
		&"poison": Color("9be36d"),
	}
	for element: StringName in [&"lightning", &"frost", &"fire", &"poison"]:
		if status_layers(element) <= 0:
			continue
		draw_circle(Vector2(-12.0 + index * 8.0, -29.0), 3.0, colors[element])
		index += 1

func set_approach_direction(spawn_angle: float, contact_slot: int, sector: int) -> void:
	spawn_sector = sector
	var slot_angle := TAU * float(contact_slot % Tuning.ENEMY_CONTACT_SLOT_COUNT) / float(Tuning.ENEMY_CONTACT_SLOT_COUNT)
	var contact_distance := Tuning.PLAYER_COLLISION_RADIUS + collision_radius - 2.0
	approach_offset = Vector2.from_angle(slot_angle) * contact_distance
	var approach_angle := lerp_angle(spawn_angle, slot_angle, 0.35)
	approach_waypoint_offset = Vector2.from_angle(approach_angle) * randf_range(
		Tuning.ENEMY_APPROACH_WAYPOINT_MIN,
		Tuning.ENEMY_APPROACH_WAYPOINT_MAX
	)

func approach_point() -> Vector2:
	if not is_engaging:
		var waypoint := target.global_position + approach_waypoint_offset
		if global_position.distance_to(waypoint) <= 42.0 or global_position.distance_to(target.global_position) <= 80.0:
			is_engaging = true
		else:
			return waypoint
	return target.global_position + approach_offset

func apply_wave_scaling(health_multiplier: float, speed_multiplier: float, damage_multiplier: float) -> void:
	max_health *= health_multiplier
	health = max_health
	move_speed *= speed_multiplier
	contact_damage *= damage_multiplier
	wave_damage_multiplier = damage_multiplier

func _apply_contact_damage(amount := -1.0) -> bool:
	if not is_active or not is_instance_valid(target):
		return false
	var damage := contact_damage if amount < 0.0 else amount
	var hit_distance := collision_radius + Tuning.PLAYER_COLLISION_RADIUS
	if global_position.distance_squared_to(target.global_position) <= hit_distance * hit_distance:
		return target.take_damage(damage, global_position)
	return false

func _request_release(killed: bool) -> void:
	if not is_active:
		return
	is_active = false
	released.emit(self, killed)
