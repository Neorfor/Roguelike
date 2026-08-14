class_name WanderingSpirit
extends "res://scripts/actors/enemy_base.gd"

func activate(manager_ref: Node, player: PlayerType, spawn_position: Vector2) -> void:
	_activate_common(
		manager_ref,
		player,
		spawn_position,
		Tuning.WANDERING_SPIRIT_MAX_HEALTH,
		Tuning.WANDERING_SPIRIT_MOVE_SPEED,
		Tuning.WANDERING_SPIRIT_COLLISION_RADIUS,
		Tuning.WANDERING_SPIRIT_CONTACT_DAMAGE,
		&"wandering_spirit"
	)

func _physics_process(delta: float) -> void:
	if not _common_tick(delta):
		return
	var to_player := approach_point() - global_position
	_chase_with_separation(to_player.normalized() * move_speed)
	_apply_contact_damage()
	queue_redraw()

func _draw() -> void:
	var fill := Color.WHITE if _flash_remaining > 0.0 else Color("75518c")
	draw_circle(Vector2.ZERO, 20.0, Color("21162d"))
	draw_circle(Vector2.ZERO, 16.0, fill)
	draw_circle(Vector2.ZERO, collision_radius, Color("aa7fc0"), false, 2.0)
	draw_circle(Vector2(-5, -3), 2.5, Color("e9dcff"))
	draw_circle(Vector2(5, -3), 2.5, Color("e9dcff"))
	draw_arc(Vector2(0, 4), 6.0, 0.15, PI - 0.15, 12, Color("2b173a"), 2.0)
	_draw_status_icons()
