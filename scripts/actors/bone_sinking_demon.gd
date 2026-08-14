class_name BoneSinkingDemon
extends "res://scripts/actors/enemy_base.gd"

enum State { CHASE, WARNING, EXPANDING, RECOVERY }

var state := State.CHASE
var enhanced := false
var _state_remaining := 0.0
var _quake_cooldown_remaining := 0.0
var _quake_hit_done := false
var _wave_radius := Tuning.BONE_DEMON_QUAKE_INNER_RADIUS
var _previous_wave_radius := Tuning.BONE_DEMON_QUAKE_INNER_RADIUS

func activate(manager_ref: Node, player: PlayerType, spawn_position: Vector2) -> void:
	activate_elite(manager_ref, player, spawn_position, false)

func activate_elite(manager_ref: Node, player: PlayerType, spawn_position: Vector2, is_enhanced: bool) -> void:
	enhanced = is_enhanced
	_activate_common(
		manager_ref,
		player,
		spawn_position,
		Tuning.BONE_DEMON_MAX_HEALTH * (1.25 if enhanced else 1.0),
		Tuning.BONE_DEMON_MOVE_SPEED,
		Tuning.BONE_DEMON_COLLISION_RADIUS,
		Tuning.BONE_DEMON_CONTACT_DAMAGE,
		&"bone_demon"
	)
	contributes_edge_pressure = false
	is_persistent = true
	control_duration_multiplier = 0.50
	state = State.CHASE
	_state_remaining = 0.0
	_quake_cooldown_remaining = randf_range(3.0, 4.0)
	_quake_hit_done = false
	_wave_radius = Tuning.BONE_DEMON_QUAKE_INNER_RADIUS
	_previous_wave_radius = _wave_radius
	queue_redraw()

func deactivate() -> void:
	state = State.CHASE
	_state_remaining = 0.0
	_quake_hit_done = false
	super.deactivate()

func quake_cooldown() -> float:
	return Tuning.BONE_DEMON_ENHANCED_COOLDOWN if enhanced else Tuning.BONE_DEMON_QUAKE_COOLDOWN

func force_quake_ready() -> void:
	_quake_cooldown_remaining = 0.0

func state_name() -> StringName:
	match state:
		State.WARNING:
			return &"warning"
		State.EXPANDING:
			return &"expanding"
		State.RECOVERY:
			return &"recovery"
		_:
			return &"chase"

func _physics_process(delta: float) -> void:
	if not _common_tick(delta):
		return
	match state:
		State.CHASE:
			_process_chase(delta)
		State.WARNING:
			_process_warning(delta)
		State.EXPANDING:
			_process_expansion(delta)
		State.RECOVERY:
			_process_recovery(delta)
	queue_redraw()

func _process_chase(delta: float) -> void:
	_quake_cooldown_remaining = maxf(_quake_cooldown_remaining - delta, 0.0)
	if _quake_cooldown_remaining <= 0.0:
		state = State.WARNING
		_state_remaining = Tuning.BONE_DEMON_QUAKE_WARNING
		_quake_hit_done = false
		velocity = Vector2.ZERO
		return
	var to_approach_point := approach_point() - global_position
	_chase_with_separation(to_approach_point.normalized() * move_speed)
	_apply_contact_damage()

func _process_warning(delta: float) -> void:
	velocity = Vector2.ZERO
	_state_remaining -= delta
	if _state_remaining > 0.0:
		return
	_try_quake_hit(Tuning.BONE_DEMON_QUAKE_INNER_RADIUS)
	state = State.EXPANDING
	_state_remaining = Tuning.BONE_DEMON_QUAKE_EXPANSION
	_wave_radius = Tuning.BONE_DEMON_QUAKE_INNER_RADIUS
	_previous_wave_radius = _wave_radius

func _process_expansion(delta: float) -> void:
	velocity = Vector2.ZERO
	_previous_wave_radius = _wave_radius
	_state_remaining = maxf(_state_remaining - delta, 0.0)
	var progress := 1.0 - _state_remaining / Tuning.BONE_DEMON_QUAKE_EXPANSION
	_wave_radius = lerpf(Tuning.BONE_DEMON_QUAKE_INNER_RADIUS, Tuning.BONE_DEMON_QUAKE_OUTER_RADIUS, progress)
	_try_expanding_wave_hit(_previous_wave_radius, _wave_radius)
	if _state_remaining <= 0.0:
		state = State.RECOVERY
		_state_remaining = Tuning.BONE_DEMON_RECOVERY

func _process_recovery(delta: float) -> void:
	velocity = Vector2.ZERO
	_state_remaining -= delta
	if _state_remaining <= 0.0:
		state = State.CHASE
		_quake_cooldown_remaining = quake_cooldown()

func _try_quake_hit(radius: float) -> void:
	if _quake_hit_done or not is_instance_valid(target):
		return
	if global_position.distance_to(target.global_position) <= radius + Tuning.PLAYER_COLLISION_RADIUS:
		_quake_hit_done = target.take_damage(Tuning.BONE_DEMON_QUAKE_DAMAGE, global_position)

func _try_expanding_wave_hit(previous_radius: float, current_radius: float) -> void:
	if _quake_hit_done or not is_instance_valid(target):
		return
	var distance := global_position.distance_to(target.global_position)
	if (
		distance >= previous_radius - Tuning.PLAYER_COLLISION_RADIUS
		and distance <= current_radius + Tuning.PLAYER_COLLISION_RADIUS
	):
		_quake_hit_done = target.take_damage(Tuning.BONE_DEMON_QUAKE_DAMAGE, global_position)

func _draw() -> void:
	if state == State.WARNING:
		var pulse := 0.55 + 0.20 * sin(Time.get_ticks_msec() * 0.018)
		draw_circle(Vector2.ZERO, Tuning.BONE_DEMON_QUAKE_INNER_RADIUS, Color(0.85, 0.08, 0.10, 0.12))
		draw_arc(Vector2.ZERO, Tuning.BONE_DEMON_QUAKE_INNER_RADIUS, 0.0, TAU, 64, Color(1.0, 0.18, 0.20, pulse), 5.0)
	elif state == State.EXPANDING:
		draw_arc(Vector2.ZERO, _wave_radius, 0.0, TAU, 72, Color(1.0, 0.25, 0.18, 0.85), 18.0)
		draw_arc(Vector2.ZERO, Tuning.BONE_DEMON_QUAKE_OUTER_RADIUS, 0.0, TAU, 72, Color(0.8, 0.14, 0.12, 0.22), 2.0)
	var fill := Color.WHITE if _flash_remaining > 0.0 else (Color("a94a43") if enhanced else Color("79565a"))
	draw_circle(Vector2.ZERO, 40.0, Color("24191c"))
	draw_polygon(
		PackedVector2Array([
			Vector2(0, -34), Vector2(29, -15), Vector2(31, 20),
			Vector2(0, 35), Vector2(-31, 20), Vector2(-29, -15),
		]),
		PackedColorArray([fill])
	)
	draw_line(Vector2(-22, -24), Vector2(-31, -42), Color("e5d6c3"), 7.0)
	draw_line(Vector2(22, -24), Vector2(31, -42), Color("e5d6c3"), 7.0)
	draw_circle(Vector2(-9, -6), 4.0, Color("ffcf87"))
	draw_circle(Vector2(9, -6), 4.0, Color("ffcf87"))
	draw_circle(Vector2.ZERO, collision_radius, Color("e2a06e"), false, 3.0)
	var health_ratio := clampf(health / maxf(max_health, 1.0), 0.0, 1.0)
	draw_rect(Rect2(Vector2(-42, -56), Vector2(84, 7)), Color("241014"))
	draw_rect(Rect2(Vector2(-40, -54), Vector2(80 * health_ratio, 3)), Color("ef795e"))
	_draw_status_icons()
