class_name CorruptedBeast
extends "res://scripts/actors/enemy_base.gd"

enum State { CHASE, AIM, LUNGE, RECOVERY }

var state := State.CHASE
var _state_remaining := 0.0
var _lunge_cooldown_remaining := 0.0
var _lunge_direction := Vector2.RIGHT
var _lunge_hit_done := false
var _lunge_reserved := false

func activate(manager_ref: Node, player: PlayerType, spawn_position: Vector2) -> void:
	_activate_common(
		manager_ref,
		player,
		spawn_position,
		Tuning.CORRUPTED_BEAST_MAX_HEALTH,
		Tuning.CORRUPTED_BEAST_MOVE_SPEED,
		Tuning.CORRUPTED_BEAST_COLLISION_RADIUS,
		Tuning.CORRUPTED_BEAST_CONTACT_DAMAGE,
		&"corrupted_beast"
	)
	state = State.CHASE
	_state_remaining = 0.0
	_lunge_cooldown_remaining = randf_range(1.0, 2.2)
	_lunge_direction = Vector2.RIGHT
	_lunge_hit_done = false
	_lunge_reserved = false
	queue_redraw()

func deactivate() -> void:
	_release_lunge_reservation()
	state = State.CHASE
	_state_remaining = 0.0
	super.deactivate()

func force_lunge_ready() -> void:
	_lunge_cooldown_remaining = 0.0

func state_name() -> StringName:
	match state:
		State.AIM:
			return &"aim"
		State.LUNGE:
			return &"lunge"
		State.RECOVERY:
			return &"recovery"
		_:
			return &"chase"

func _physics_process(delta: float) -> void:
	if not _common_tick(delta):
		return
	_lunge_cooldown_remaining = maxf(_lunge_cooldown_remaining - delta, 0.0)
	match state:
		State.CHASE:
			_process_chase()
		State.AIM:
			_process_aim(delta)
		State.LUNGE:
			_process_lunge(delta)
		State.RECOVERY:
			_process_recovery(delta)
	queue_redraw()

func _process_chase() -> void:
	var to_player := target.global_position - global_position
	var distance := to_player.length()
	if (
		_lunge_cooldown_remaining <= 0.0
		and distance >= Tuning.CORRUPTED_BEAST_LUNGE_MIN_DISTANCE
		and distance <= Tuning.CORRUPTED_BEAST_LUNGE_MAX_DISTANCE
		and bool(manager.call("request_lunge_slot", self))
	):
		_lunge_reserved = true
		state = State.AIM
		_state_remaining = Tuning.CORRUPTED_BEAST_AIM_DURATION
		_lunge_direction = global_position.direction_to(target.global_position)
		if _lunge_direction == Vector2.ZERO:
			_lunge_direction = Vector2.RIGHT
		_lunge_cooldown_remaining = Tuning.CORRUPTED_BEAST_LUNGE_COOLDOWN
		velocity = Vector2.ZERO
		return
	var to_approach_point := approach_point() - global_position
	_chase_with_separation(to_approach_point.normalized() * move_speed)
	_apply_contact_damage()

func _process_aim(delta: float) -> void:
	velocity = Vector2.ZERO
	_state_remaining -= delta
	if _state_remaining <= 0.0:
		state = State.LUNGE
		_state_remaining = Tuning.CORRUPTED_BEAST_LUNGE_DURATION
		_lunge_hit_done = false

func _process_lunge(delta: float) -> void:
	velocity = _lunge_direction * Tuning.CORRUPTED_BEAST_LUNGE_SPEED
	move_and_slide()
	if not _lunge_hit_done and _apply_contact_damage(Tuning.CORRUPTED_BEAST_LUNGE_DAMAGE * wave_damage_multiplier):
		_lunge_hit_done = true
	_state_remaining -= delta
	if _state_remaining <= 0.0:
		state = State.RECOVERY
		_state_remaining = Tuning.CORRUPTED_BEAST_RECOVERY_DURATION
		velocity = Vector2.ZERO

func _process_recovery(delta: float) -> void:
	velocity = Vector2.ZERO
	_state_remaining -= delta
	if _state_remaining <= 0.0:
		_release_lunge_reservation()
		state = State.CHASE

func _release_lunge_reservation() -> void:
	if _lunge_reserved and is_instance_valid(manager):
		manager.call("release_lunge_slot", self)
	_lunge_reserved = false

func _draw() -> void:
	if state == State.AIM:
		var warning_length := Tuning.CORRUPTED_BEAST_LUNGE_SPEED * Tuning.CORRUPTED_BEAST_LUNGE_DURATION
		var half_width := Tuning.CORRUPTED_BEAST_WARNING_WIDTH * 0.5
		var side := _lunge_direction.orthogonal() * half_width
		var end := _lunge_direction * warning_length
		var warning_points := PackedVector2Array([side, -side, end - side, end + side])
		draw_colored_polygon(warning_points, Color(0.95, 0.08, 0.10, 0.28))
		draw_polyline(PackedVector2Array([side, -side, end - side, end + side, side]), Color("ff3945"), 2.0)
	var fill := Color.WHITE if _flash_remaining > 0.0 else Color("9b3640")
	draw_circle(Vector2.ZERO, 23.0, Color("35151a"))
	draw_polygon(
		PackedVector2Array([Vector2(0, -20), Vector2(20, 0), Vector2(0, 20), Vector2(-20, 0)]),
		PackedColorArray([fill])
	)
	draw_circle(Vector2.ZERO, collision_radius, Color("de6570"), false, 2.0)
	draw_circle(Vector2(-6, -3), 2.5, Color("fff1e8"))
	draw_circle(Vector2(6, -3), 2.5, Color("fff1e8"))
	draw_line(Vector2(-7, 7), Vector2(7, 7), Color("3b1116"), 2.0)
	_draw_status_icons()
