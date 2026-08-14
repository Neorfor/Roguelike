class_name DrownedColossus
extends "res://scripts/actors/enemy_base.gd"

enum State { CHASE, FAN_WARNING, CHARGE_WARNING, CHARGING, SUMMON_WARNING, RECOVERY }

signal phase_changed(phase: int)

var state := State.CHASE
var phase := 1
var battle_elapsed := 0.0
var enraged := false
var summon_points: Array[Vector2] = []
var _state_remaining := 0.0
var _move_window := 0.0
var _fan_cooldown := 0.0
var _charge_cooldown := 0.0
var _summon_cooldown := 0.0
var _locked_direction := Vector2.RIGHT
var _charge_start := Vector2.ZERO
var _charge_traveled := 0.0
var _skill_hit_done := false
var _recovery_duration := 0.0
var _recovery_wave := false
var _next_skill := &"fan"

func activate(manager_ref: Node, player: PlayerType, spawn_position: Vector2) -> void:
	_activate_common(
		manager_ref,
		player,
		spawn_position,
		Tuning.BOSS_MAX_HEALTH,
		Tuning.BOSS_MOVE_SPEED_PHASE_ONE,
		Tuning.BOSS_COLLISION_RADIUS,
		Tuning.BOSS_CONTACT_DAMAGE,
		&"boss"
	)
	is_persistent = true
	drops_rewards = false
	phase = 1
	battle_elapsed = 0.0
	enraged = false
	_recovery_wave = false
	state = State.CHASE
	_state_remaining = 0.0
	_move_window = Tuning.BOSS_MIN_MOVE_BETWEEN_SKILLS
	_fan_cooldown = 1.8
	_charge_cooldown = 3.2
	_summon_cooldown = Tuning.BOSS_SUMMON_COOLDOWN
	_next_skill = &"fan"
	summon_points.clear()
	queue_redraw()

func deactivate() -> void:
	state = State.CHASE
	summon_points.clear()
	super.deactivate()

func take_damage(amount: float, source_category: StringName = &"unclassified") -> void:
	if not is_active:
		return
	super.take_damage(amount, source_category)
	if is_active and phase == 1 and health <= max_health * Tuning.BOSS_PHASE_TWO_RATIO:
		_enter_phase_two()

func health_ratio() -> float:
	return clampf(health / maxf(max_health, 1.0), 0.0, 1.0)

func state_name() -> StringName:
	match state:
		State.FAN_WARNING:
			return &"fan_warning"
		State.CHARGE_WARNING:
			return &"charge_warning"
		State.CHARGING:
			return &"charging"
		State.SUMMON_WARNING:
			return &"summon_warning"
		State.RECOVERY:
			return &"recovery"
		_:
			return &"chase"

func force_skill(skill: StringName) -> void:
	if skill == &"fan":
		_start_fan()
	elif skill == &"charge":
		_start_charge()
	elif skill == &"summon":
		_start_summon()

func _physics_process(delta: float) -> void:
	if not _common_tick(delta):
		return
	battle_elapsed += delta
	if not enraged and battle_elapsed >= Tuning.BOSS_ENRAGE_TIME:
		enraged = true
		_fan_cooldown *= Tuning.BOSS_ENRAGE_COOLDOWN_MULTIPLIER
		_charge_cooldown *= Tuning.BOSS_ENRAGE_COOLDOWN_MULTIPLIER
		_summon_cooldown *= Tuning.BOSS_ENRAGE_COOLDOWN_MULTIPLIER
	_fan_cooldown = maxf(_fan_cooldown - delta, 0.0)
	_charge_cooldown = maxf(_charge_cooldown - delta, 0.0)
	if phase == 2:
		_summon_cooldown = maxf(_summon_cooldown - delta, 0.0)
	match state:
		State.CHASE:
			_process_chase(delta)
		State.FAN_WARNING:
			_process_fan_warning(delta)
		State.CHARGE_WARNING:
			_process_charge_warning(delta)
		State.CHARGING:
			_process_charge(delta)
		State.SUMMON_WARNING:
			_process_summon_warning(delta)
		State.RECOVERY:
			_process_recovery(delta)
	queue_redraw()

func _process_chase(delta: float) -> void:
	_move_window += delta
	var to_player := target.global_position - global_position
	_chase_with_separation(to_player.normalized() * move_speed)
	_apply_contact_damage()
	if _move_window < Tuning.BOSS_MIN_MOVE_BETWEEN_SKILLS:
		return
	if phase == 2 and _summon_cooldown <= 0.0 and int(manager.call("boss_summon_count")) < Tuning.BOSS_SUMMON_CAP:
		_start_summon()
		return
	if _next_skill == &"fan" and _fan_cooldown <= 0.0:
		_start_fan()
	elif _next_skill == &"charge" and _charge_cooldown <= 0.0:
		_start_charge()
	elif _fan_cooldown <= 0.0:
		_start_fan()
	elif _charge_cooldown <= 0.0:
		_start_charge()

func _start_fan() -> void:
	state = State.FAN_WARNING
	_state_remaining = _fan_warning()
	_locked_direction = global_position.direction_to(target.global_position)
	if _locked_direction == Vector2.ZERO:
		_locked_direction = Vector2.RIGHT
	_skill_hit_done = false
	velocity = Vector2.ZERO

func _process_fan_warning(delta: float) -> void:
	velocity = Vector2.ZERO
	_state_remaining -= delta
	if _state_remaining > 0.0:
		return
	var offset := target.global_position - global_position
	if offset.length() <= _fan_range() + Tuning.PLAYER_COLLISION_RADIUS:
		var half_angle := deg_to_rad(_fan_angle() * 0.5)
		if absf(_locked_direction.angle_to(offset.normalized())) <= half_angle:
			target.take_damage(_fan_damage(), global_position)
	_fan_cooldown = _scaled_cooldown(_fan_base_cooldown())
	_next_skill = &"charge"
	_start_recovery(Tuning.BOSS_FAN_RECOVERY)

func _start_charge() -> void:
	state = State.CHARGE_WARNING
	_state_remaining = _charge_warning()
	_locked_direction = global_position.direction_to(target.global_position)
	if _locked_direction == Vector2.ZERO:
		_locked_direction = Vector2.RIGHT
	_charge_start = global_position
	_charge_traveled = 0.0
	_skill_hit_done = false
	velocity = Vector2.ZERO

func _process_charge_warning(delta: float) -> void:
	velocity = Vector2.ZERO
	_state_remaining -= delta
	if _state_remaining <= 0.0:
		state = State.CHARGING
		_charge_start = global_position
		_charge_traveled = 0.0

func _process_charge(delta: float) -> void:
	var previous := global_position
	var distance_step := minf(_charge_speed() * delta, _charge_distance() - _charge_traveled)
	velocity = _locked_direction * _charge_speed()
	global_position += _locked_direction * distance_step
	_charge_traveled += distance_step
	_try_charge_hit(previous, global_position)
	if _charge_traveled >= _charge_distance() - 0.01:
		_charge_cooldown = _scaled_cooldown(_charge_base_cooldown())
		_next_skill = &"fan"
		_start_recovery(Tuning.BOSS_CHARGE_RECOVERY, true)

func _try_charge_hit(segment_start: Vector2, segment_end: Vector2) -> void:
	if _skill_hit_done:
		return
	var segment := segment_end - segment_start
	var ratio := 0.0
	if segment.length_squared() > 0.001:
		ratio = clampf((target.global_position - segment_start).dot(segment) / segment.length_squared(), 0.0, 1.0)
	var closest := segment_start + segment * ratio
	if closest.distance_to(target.global_position) <= _charge_width() * 0.5 + Tuning.PLAYER_COLLISION_RADIUS:
		_skill_hit_done = target.take_damage(_charge_damage(), global_position)

func _start_summon() -> void:
	state = State.SUMMON_WARNING
	_state_remaining = Tuning.BOSS_SUMMON_WARNING
	velocity = Vector2.ZERO
	summon_points = manager.call("build_boss_summon_points", global_position, Tuning.BOSS_SUMMON_SPIRITS + Tuning.BOSS_SUMMON_BEASTS)

func _process_summon_warning(delta: float) -> void:
	velocity = Vector2.ZERO
	_state_remaining -= delta
	if _state_remaining > 0.0:
		return
	manager.call("spawn_boss_minions", summon_points)
	summon_points.clear()
	_summon_cooldown = _scaled_cooldown(Tuning.BOSS_SUMMON_COOLDOWN)
	_start_recovery(0.35)

func _start_recovery(duration: float, show_wave := false) -> void:
	state = State.RECOVERY
	_state_remaining = duration
	_recovery_duration = duration
	_recovery_wave = show_wave
	velocity = Vector2.ZERO

func _process_recovery(delta: float) -> void:
	velocity = Vector2.ZERO
	_state_remaining -= delta
	if _state_remaining <= 0.0:
		state = State.CHASE
		_move_window = 0.0
		_recovery_wave = false

func _enter_phase_two() -> void:
	phase = 2
	move_speed = Tuning.BOSS_MOVE_SPEED_PHASE_TWO
	phase_changed.emit(phase)
	_summon_cooldown = 0.0
	_start_summon()

func _scaled_cooldown(base_value: float) -> float:
	return base_value * (Tuning.BOSS_ENRAGE_COOLDOWN_MULTIPLIER if enraged else 1.0)

func _fan_angle() -> float:
	return Tuning.BOSS_FAN_ANGLE_PHASE_TWO if phase == 2 else Tuning.BOSS_FAN_ANGLE_PHASE_ONE

func _fan_range() -> float:
	return Tuning.BOSS_FAN_RANGE_PHASE_TWO if phase == 2 else Tuning.BOSS_FAN_RANGE_PHASE_ONE

func _fan_warning() -> float:
	return Tuning.BOSS_FAN_WARNING_PHASE_TWO if phase == 2 else Tuning.BOSS_FAN_WARNING_PHASE_ONE

func _fan_damage() -> float:
	return Tuning.BOSS_FAN_DAMAGE_PHASE_TWO if phase == 2 else Tuning.BOSS_FAN_DAMAGE_PHASE_ONE

func _fan_base_cooldown() -> float:
	return Tuning.BOSS_FAN_COOLDOWN_PHASE_TWO if phase == 2 else Tuning.BOSS_FAN_COOLDOWN_PHASE_ONE

func _charge_width() -> float:
	return Tuning.BOSS_CHARGE_WIDTH_PHASE_TWO if phase == 2 else Tuning.BOSS_CHARGE_WIDTH_PHASE_ONE

func _charge_warning() -> float:
	return Tuning.BOSS_CHARGE_WARNING_PHASE_TWO if phase == 2 else Tuning.BOSS_CHARGE_WARNING_PHASE_ONE

func _charge_speed() -> float:
	return Tuning.BOSS_CHARGE_SPEED_PHASE_TWO if phase == 2 else Tuning.BOSS_CHARGE_SPEED_PHASE_ONE

func _charge_distance() -> float:
	return Tuning.BOSS_CHARGE_DISTANCE_PHASE_TWO if phase == 2 else Tuning.BOSS_CHARGE_DISTANCE_PHASE_ONE

func _charge_damage() -> float:
	return Tuning.BOSS_CHARGE_DAMAGE_PHASE_TWO if phase == 2 else Tuning.BOSS_CHARGE_DAMAGE_PHASE_ONE

func _charge_base_cooldown() -> float:
	return Tuning.BOSS_CHARGE_COOLDOWN_PHASE_TWO if phase == 2 else Tuning.BOSS_CHARGE_COOLDOWN_PHASE_ONE

func _draw() -> void:
	if state == State.FAN_WARNING:
		var half_angle := deg_to_rad(_fan_angle() * 0.5)
		var points := PackedVector2Array([Vector2.ZERO])
		for index in 25:
			var angle := lerpf(-half_angle, half_angle, float(index) / 24.0)
			points.append(_locked_direction.rotated(angle) * _fan_range())
		draw_colored_polygon(points, Color(0.95, 0.06, 0.08, 0.22))
		draw_arc(Vector2.ZERO, _fan_range(), _locked_direction.angle() - half_angle, _locked_direction.angle() + half_angle, 32, Color("ff3340"), 4.0)
	elif state == State.CHARGE_WARNING:
		var side := _locked_direction.orthogonal() * _charge_width() * 0.5
		var end := _locked_direction * _charge_distance()
		var warning := PackedVector2Array([side, -side, end - side, end + side])
		draw_colored_polygon(warning, Color(0.95, 0.05, 0.08, 0.24))
		draw_polyline(PackedVector2Array([side, -side, end - side, end + side, side]), Color("ff2938"), 3.0)
	elif state == State.CHARGING:
		draw_circle(Vector2.ZERO, 82.0, Color(0.30, 0.70, 0.82, 0.16))
		draw_arc(Vector2.ZERO, 82.0, 0.0, TAU, 48, Color("7de3f2"), 5.0)
	elif state == State.RECOVERY and _recovery_wave:
		var wave_progress := 1.0 - _state_remaining / maxf(_recovery_duration, 0.01)
		var wave_radius := lerpf(58.0, 110.0, wave_progress)
		draw_arc(Vector2.ZERO, wave_radius, 0.0, TAU, 48, Color(0.49, 0.89, 0.95, 1.0 - wave_progress), 6.0)
	elif state == State.SUMMON_WARNING:
		for point in summon_points:
			var local := point - global_position
			draw_circle(local, 24.0, Color(0.48, 0.02, 0.08, 0.24))
			draw_arc(local, 24.0, 0.0, TAU, 24, Color("c81f3a"), 3.0)
	var fill := Color.WHITE if _flash_remaining > 0.0 else (Color("661d28") if phase == 2 else Color("293b46"))
	draw_circle(Vector2.ZERO, 70.0, Color("100e14"))
	draw_polygon(PackedVector2Array([
		Vector2(0, -58), Vector2(48, -30), Vector2(56, 26),
		Vector2(24, 60), Vector2(-24, 60), Vector2(-56, 26), Vector2(-48, -30),
	]), PackedColorArray([fill]))
	draw_line(Vector2(-38, -38), Vector2(-58, -72), Color("d8b566"), 9.0)
	draw_line(Vector2(38, -38), Vector2(58, -72), Color("d8b566"), 9.0)
	draw_circle(Vector2(-17, -12), 6.0, Color("ffd96a"))
	draw_circle(Vector2(17, -12), 6.0, Color("ffd96a"))
	draw_circle(Vector2.ZERO, collision_radius, Color("d8b566"), false, 4.0)
	_draw_status_icons()
