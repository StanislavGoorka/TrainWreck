class_name LaserBeam
extends Node2D

var length := 0.0
var width := 6.0
var color := Color(1.0, 0.25, 0.25)

func setup(new_length: float, new_width: float, new_color: Color) -> void:
	length = new_length
	width = new_width
	color = new_color
	queue_redraw()

func _draw() -> void:
	if length <= 0.0:
		return
	var end := Vector2(length, 0.0)
	draw_line(Vector2.ZERO, end, Color(color, 0.25), width * 2.0)   # glow
	draw_line(Vector2.ZERO, end, color, width)
	draw_line(Vector2.ZERO, end, Color(1.0, 1.0, 1.0, 0.9), width * 0.4)   # hot core
	draw_circle(end, width * 0.8, Color(color, 0.8))   # impact point
