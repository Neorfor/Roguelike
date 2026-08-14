class_name GroundManager
extends Node2D

const GroundChunkType = preload("res://scripts/world/ground_chunk.gd")
const CHUNK_SIZE := 1024
const ACTIVE_SIDE := 3

var _player: Node2D
var _chunks: Array[GroundChunkType] = []
var _center_cell := Vector2i(999999, 999999)

func _ready() -> void:
	for index in ACTIVE_SIDE * ACTIVE_SIDE:
		var chunk := GroundChunkType.new()
		chunk.name = "GroundChunk%d" % index
		add_child(chunk)
		_chunks.append(chunk)

func configure(player: Node2D) -> void:
	_player = player
	_update_chunks(true)

func _process(_delta: float) -> void:
	_update_chunks(false)

func _update_chunks(force: bool) -> void:
	if not is_instance_valid(_player):
		return
	var new_center := Vector2i(
		floori(_player.global_position.x / CHUNK_SIZE),
		floori(_player.global_position.y / CHUNK_SIZE)
	)
	if not force and new_center == _center_cell:
		return
	_center_cell = new_center
	var index := 0
	for y in range(-1, 2):
		for x in range(-1, 2):
			var cell := _center_cell + Vector2i(x, y)
			_chunks[index].position = Vector2(cell * CHUNK_SIZE)
			index += 1
