class_name StoneFeather
extends Node2D

const Tuning = preload("res://data/combat_tuning.gd")
const EnemyBaseType = preload("res://scripts/actors/enemy_base.gd")

signal released(feather: StoneFeather)

var game: Node
var skill: Node
var target: EnemyBaseType
var direction := Vector2.RIGHT
var damage := Tuning.FEATHER_DAMAGE
var speed := Tuning.FEATHER_SPEED
var maximum_lifetime := Tuning.FEATHER_MAX_LIFETIME
var turn_speed := Tuning.FEATHER_TURN_SPEED
var hit_radius := Tuning.FEATHER_HIT_RADIUS
var feather_scale := 1.0
var feather_color := Color("f5bc72")
var payload: Dictionary = {}
var is_active := false
var _lifetime := 0.0

func setup(owner_game: Node, start_position: Vector2, initial_target: EnemyBaseType) -> void:
	setup_skill(owner_game, null, start_position, initial_target, {})

func setup_skill(
	owner_game: Node,
	owner_skill: Node,
	start_position: Vector2,
	initial_target: EnemyBaseType,
	configuration: Dictionary
) -> void:
	game = owner_game
	skill = owner_skill
	target = initial_target
	payload = configuration.duplicate(true)
	damage = float(payload.get("damage", Tuning.FEATHER_DAMAGE))
	speed = float(payload.get("speed", Tuning.FEATHER_SPEED))
	maximum_lifetime = float(payload.get("lifetime", Tuning.FEATHER_MAX_LIFETIME))
	turn_speed = float(payload.get("turn_speed", Tuning.FEATHER_TURN_SPEED))
	hit_radius = float(payload.get("hit_radius", Tuning.FEATHER_HIT_RADIUS))
	feather_scale = float(payload.get("scale", 1.0))
	feather_color = payload.get("color", Color("f5bc72")) as Color
	global_position = start_position
	direction = start_position.direction_to(target.global_position)
	if direction == Vector2.ZERO:
		direction = Vector2.RIGHT
	_lifetime = 0.0
	is_active = true
	visible = true
	set_physics_process(true)
	rotation = direction.angle()
	queue_redraw()

func deactivate() -> void:
	is_active = false
	visible = false
	set_physics_process(false)

func _physics_process(delta: float) -> void:
	if not is_active:
		return
	_lifetime += delta
	if _lifetime >= maximum_lifetime:
		_release()
		return
	var penetrating := bool(payload.get("penetrating", false))
	if not penetrating:
		if not is_instance_valid(target) or not target.is_active:
			target = game.get_nearest_enemy(global_position, Tuning.FEATHER_LOCK_RANGE)
			if not is_instance_valid(target):
				_release()
				return
		var desired_direction := global_position.direction_to(target.global_position)
		var turn := clampf(
			direction.angle_to(desired_direction),
			-turn_speed * delta,
			turn_speed * delta
		)
		direction = direction.rotated(turn).normalized()
	var previous_position := global_position
	global_position += direction * speed * delta
	rotation = direction.angle()
	if penetrating:
		_process_pierce_hits(previous_position, global_position)
		var traveled := global_position.distance_to(payload.get("pierce_origin", global_position) as Vector2)
		if traveled >= float(payload.get("pierce_distance", 300.0)) or int(payload.get("pierce_hits", 0)) >= int(payload.get("pierce_count", 2)):
			if bool(payload.get("guaranteed_critical", false)) and is_instance_valid(skill):
				skill.call("on_stone_pierce_finished", global_position, payload)
			_release()
		return
	var hit_distance: float = hit_radius + target.collision_radius
	if global_position.distance_squared_to(target.global_position) <= hit_distance * hit_distance:
		if is_instance_valid(skill):
			var continues := bool(skill.call("on_feather_hit", self, target))
			if payload.get("route", &"") == &"stone":
				_begin_pierce(target)
			elif not continues:
				_release()
		else:
			var final_damage: float = damage
			if randf() < Tuning.FEATHER_CRITICAL_CHANCE:
				final_damage *= Tuning.FEATHER_CRITICAL_MULTIPLIER
			target.take_damage(final_damage)
			_release()

func _begin_pierce(primary: EnemyBaseType) -> void:
	payload["penetrating"] = true
	payload["is_primary_hit"] = false
	payload["pierce_origin"] = global_position
	payload["pierce_hits"] = 0
	var visited: Array = payload.get("visited", [])
	visited.append(primary.get_instance_id())
	payload["visited"] = visited
	target = null
	if is_instance_valid(skill):
		skill.call("on_stone_pierce_started", global_position, direction, payload)
	queue_redraw()

func _process_pierce_hits(segment_start: Vector2, segment_end: Vector2) -> void:
	if not is_instance_valid(game) or not is_instance_valid(skill):
		return
	var width := float(payload.get("pierce_width", 42.0))
	var visited: Array = payload.get("visited", [])
	var hit_count := int(payload.get("pierce_hits", 0))
	var maximum_hits := int(payload.get("pierce_count", 2))
	for enemy in game.enemy_manager.active_enemies:
		if hit_count >= maximum_hits:
			break
		if not is_instance_valid(enemy) or not enemy.is_active or enemy.get_instance_id() in visited:
			continue
		var segment := segment_end - segment_start
		var segment_length_squared := segment.length_squared()
		var ratio := 0.0
		if segment_length_squared > 0.001:
			ratio = clampf((enemy.global_position - segment_start).dot(segment) / segment_length_squared, 0.0, 1.0)
		var closest := segment_start + segment * ratio
		if enemy.global_position.distance_to(closest) > width * 0.5 + enemy.collision_radius:
			continue
		var giant_level := int(skill.build.level(&"stone_giant"))
		var coefficient := 0.65 if hit_count == 0 else 0.50
		if giant_level >= 1:
			coefficient = 0.70 if hit_count == 0 else 0.55
		if giant_level >= 4:
			coefficient = 0.70
		var original_damage := damage
		damage = original_damage * coefficient
		skill.call("on_feather_hit", self, enemy)
		damage = original_damage
		visited.append(enemy.get_instance_id())
		hit_count += 1
	payload["visited"] = visited
	payload["pierce_hits"] = hit_count

func _release() -> void:
	if not is_active:
		return
	is_active = false
	released.emit(self)

func _draw() -> void:
	var points := PackedVector2Array([
		Vector2(15, 0) * feather_scale,
		Vector2(-8, -6) * feather_scale,
		Vector2(-3, 0) * feather_scale,
		Vector2(-8, 6) * feather_scale,
	])
	draw_polygon(
		points,
		PackedColorArray([feather_color])
	)
	draw_line(Vector2(-12, 0) * feather_scale, Vector2(9, 0) * feather_scale, Color("fff0c7"), 2.0)
	if bool(payload.get("penetrating", false)):
		draw_line(Vector2(-26, 0) * feather_scale, Vector2(4, 0) * feather_scale, feather_color, 4.0)
