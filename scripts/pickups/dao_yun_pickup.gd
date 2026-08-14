class_name DaoYunPickup
extends Node2D

const Tuning = preload("res://data/combat_tuning.gd")
const PlayerType = preload("res://scripts/actors/player.gd")

signal collected(pickup: DaoYunPickup, value: float)

var manager: Node
var target: PlayerType
var value := Tuning.DAO_YUN_DUST_VALUE
var is_active := false
var is_attracting := false
var is_far_attracting := false
var _offscreen_time := 0.0

func activate(manager_ref: Node, player: PlayerType, spawn_position: Vector2, dao_yun_value: float) -> void:
	manager = manager_ref
	target = player
	global_position = spawn_position
	value = dao_yun_value
	is_active = true
	is_attracting = false
	is_far_attracting = false
	_offscreen_time = 0.0
	visible = true
	set_physics_process(true)
	queue_redraw()

func deactivate() -> void:
	is_active = false
	is_attracting = false
	is_far_attracting = false
	visible = false
	set_physics_process(false)

func _physics_process(delta: float) -> void:
	if not is_active or not is_instance_valid(target) or target.is_dead:
		return
	var distance := global_position.distance_to(target.global_position)
	if distance <= Tuning.PICKUP_COLLECT_DISTANCE:
		_collect()
		return
	if not bool(manager.call("is_position_visible", global_position, 8.0)):
		_offscreen_time += delta
		if _offscreen_time >= Tuning.PICKUP_FAR_ATTRACTION_DELAY:
			is_attracting = true
			is_far_attracting = true
	else:
		_offscreen_time = 0.0
	if distance <= target.pickup_radius:
		is_attracting = true
	if is_attracting:
		var speed := Tuning.PICKUP_FAR_ATTRACTION_SPEED if is_far_attracting else Tuning.PICKUP_ATTRACTION_SPEED
		speed *= target.pickup_speed_multiplier
		global_position = global_position.move_toward(target.global_position, speed * delta)

func _collect() -> void:
	if not is_active:
		return
	is_active = false
	collected.emit(self, value)

func _draw() -> void:
	var essence := value >= Tuning.BONE_DEMON_ESSENCE_VALUE
	var core_color := Color("ffd36f") if essence else (Color("7df6c8") if value <= 3.0 else Color("6de9ff"))
	var radius := 14.0 if essence else 10.0
	draw_circle(Vector2.ZERO, radius, Color(0.06, 0.20, 0.18, 0.85))
	draw_circle(Vector2.ZERO, 8.0 if essence else 6.0, core_color)
	draw_circle(Vector2.ZERO, radius, Color("fff0ad") if essence else Color("a7ffe3"), false, 2.0 if essence else 1.5)
	draw_line(Vector2(-3, 0), Vector2(3, 0), Color("e5fff7"), 1.5)
	draw_line(Vector2(0, -3), Vector2(0, 3), Color("e5fff7"), 1.5)
