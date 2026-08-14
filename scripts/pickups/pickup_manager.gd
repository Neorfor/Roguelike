class_name PickupManager
extends Node2D

const Tuning = preload("res://data/combat_tuning.gd")
const ScenePoolType = preload("res://scripts/core/scene_pool.gd")
const DaoYunPickupType = preload("res://scripts/pickups/dao_yun_pickup.gd")
const PlayerType = preload("res://scripts/actors/player.gd")
const DAO_YUN_SCENE := preload("res://scenes/pickups/dao_yun_pickup.tscn")

signal dao_yun_collected(value: float)

var player: PlayerType
var pool: ScenePoolType
var active_pickups: Array[DaoYunPickupType] = []
var _configured := false

func configure(player_node: PlayerType) -> void:
	player = player_node
	if not _configured:
		pool = ScenePoolType.new(DAO_YUN_SCENE, self, 32)
		_configured = true

func spawn_dao_yun(world_position: Vector2, value: float) -> DaoYunPickupType:
	if not _configured:
		return null
	var pickup := pool.acquire() as DaoYunPickupType
	if not pickup.collected.is_connected(_on_pickup_collected):
		pickup.collected.connect(_on_pickup_collected)
	pickup.activate(self, player, world_position, value)
	active_pickups.append(pickup)
	return pickup

func stop() -> void:
	for pickup in active_pickups:
		pickup.set_physics_process(false)

func remove_pickup_without_collect_for_test(pickup: DaoYunPickupType) -> void:
	if not pickup.is_active:
		return
	active_pickups.erase(pickup)
	pool.release(pickup)

func consolidate_low_value_pickups_near_player() -> float:
	var total := 0.0
	for pickup in active_pickups.duplicate():
		if pickup.is_active and pickup.value <= Tuning.DAO_YUN_DUST_VALUE:
			total += pickup.value
			active_pickups.erase(pickup)
			pool.release(pickup)
	if total <= 0.0:
		return 0.0
	var count := mini(5, maxi(1, ceili(total / 30.0)))
	var value_per_pickup := total / float(count)
	for index in count:
		var offset := Vector2.from_angle(TAU * float(index) / float(count)) * 54.0
		spawn_dao_yun(player.global_position + offset, value_per_pickup)
	return total

func is_position_visible(world_position: Vector2, margin := 0.0) -> bool:
	var screen_position := get_viewport().get_canvas_transform() * world_position
	return Rect2(Vector2.ZERO, get_viewport_rect().size).grow(margin).has_point(screen_position)

func _on_pickup_collected(pickup: DaoYunPickupType, value: float) -> void:
	active_pickups.erase(pickup)
	pool.release(pickup)
	dao_yun_collected.emit(value)
