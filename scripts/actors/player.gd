class_name Player
extends CharacterBody2D

const Tuning = preload("res://data/combat_tuning.gd")

signal health_changed(current: float, maximum: float)
signal died
signal damage_received(amount: float)

var max_health := Tuning.PLAYER_MAX_HEALTH
var health := Tuning.PLAYER_MAX_HEALTH
var pickup_radius := Tuning.PLAYER_PICKUP_RADIUS
var pickup_speed_multiplier := 1.0
var movement_speed_multiplier := 1.0
var is_dead := false
var _invulnerability_remaining := 0.0
var _flash_remaining := 0.0

func _ready() -> void:
	add_to_group("player")
	health_changed.emit(health, max_health)
	queue_redraw()

func _physics_process(delta: float) -> void:
	_invulnerability_remaining = maxf(_invulnerability_remaining - delta, 0.0)
	_flash_remaining = maxf(_flash_remaining - delta, 0.0)
	if is_dead:
		velocity = Vector2.ZERO
		return
	velocity = read_movement_direction() * Tuning.PLAYER_MOVE_SPEED * movement_speed_multiplier
	move_and_slide()
	queue_redraw()

func read_movement_direction() -> Vector2:
	var direction := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	direction += Vector2(-1.0, -1.0) * Input.get_action_strength("move_up_left")
	direction += Vector2(1.0, -1.0) * Input.get_action_strength("move_up_right")
	direction += Vector2(-1.0, 1.0) * Input.get_action_strength("move_down_left")
	direction += Vector2(1.0, 1.0) * Input.get_action_strength("move_down_right")
	return direction.normalized() if direction.length_squared() > 1.0 else direction

func take_damage(amount: float, source_position: Vector2) -> bool:
	if is_dead or _invulnerability_remaining > 0.0:
		return false
	var previous_health := health
	health = maxf(health - amount, 0.0)
	damage_received.emit(previous_health - health)
	_invulnerability_remaining = Tuning.PLAYER_INVULNERABILITY
	_flash_remaining = 0.12
	var knockback_direction := source_position.direction_to(global_position)
	if knockback_direction != Vector2.ZERO:
		global_position += knockback_direction * Tuning.PLAYER_HIT_KNOCKBACK
	health_changed.emit(health, max_health)
	queue_redraw()
	if health <= 0.0:
		is_dead = true
		died.emit()
	return true

func apply_general_stats(
	move_multiplier: float,
	pickup_multiplier: float,
	pickup_speed: float,
	health_multiplier: float
) -> void:
	movement_speed_multiplier = move_multiplier
	pickup_radius = Tuning.PLAYER_PICKUP_RADIUS * pickup_multiplier
	pickup_speed_multiplier = pickup_speed
	var previous_max := max_health
	max_health = Tuning.PLAYER_MAX_HEALTH * health_multiplier
	if max_health > previous_max:
		health = minf(health + max_health - previous_max, max_health)
	else:
		health = minf(health, max_health)
	health_changed.emit(health, max_health)
	queue_redraw()

func _draw() -> void:
	var body_color := Color.WHITE if _flash_remaining > 0.0 else Color("b9f7ff")
	draw_circle(Vector2.ZERO, 19.0, Color("183640"))
	draw_circle(Vector2.ZERO, 15.0, body_color)
	draw_circle(Vector2.ZERO, Tuning.PLAYER_COLLISION_RADIUS, Color("59d9e8"), false, 2.0)
	draw_polygon(
		PackedVector2Array([Vector2(0, -18), Vector2(-6, -6), Vector2(6, -6)]),
		PackedColorArray([Color("ecffff")])
	)
