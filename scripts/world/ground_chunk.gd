class_name GroundChunk
extends Node2D

const SIZE := 1024.0
const GRID_STEP := 64
const BACKGROUND := Color("171c25")
const MINOR_LINE := Color("222936")
const MAJOR_LINE := Color("2b3442")

func _ready() -> void:
	z_index = -100
	queue_redraw()

func _draw() -> void:
	# One-pixel overlap prevents sampling gaps at recycled chunk boundaries.
	draw_rect(Rect2(-1.0, -1.0, SIZE + 2.0, SIZE + 2.0), BACKGROUND)
	for coordinate in range(0, int(SIZE) + 1, GRID_STEP):
		var color := MAJOR_LINE if coordinate % 256 == 0 else MINOR_LINE
		draw_line(Vector2(coordinate, 0.0), Vector2(coordinate, SIZE), color, 1.0)
		draw_line(Vector2(0.0, coordinate), Vector2(SIZE, coordinate), color, 1.0)

