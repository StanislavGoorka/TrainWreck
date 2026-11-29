extends Label

@export var low_time_threshold: float = 30.0
@export var low_time_color: Color = Color(1.0, 0.35, 0.35)

var is_low := false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

func _process(_delta: float) -> void:
	if GameState.time_limit <= 0.0:
		text = "--:--"
		return
	text = GameState.format_time(ceilf(GameState.time_left))   # rounds up, so it reads 00:01 until it ends

	var low := GameState.time_left <= low_time_threshold and not GameState.ending_reached
	if low != is_low:
		is_low = low
		if low:
			add_theme_color_override("font_color", low_time_color)
		else:
			remove_theme_color_override("font_color")
