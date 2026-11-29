extends ProgressBar

@export var bar_size: Vector2 = Vector2(128, 8)
@export var head_offset: Vector2 = Vector2(0, -96)   # bottom-center of the bar, relative to the player's origin
@export var hide_when_ready: bool = true
@export var fade_time: float = 0.15
@export var bar_theme: Theme   # optional, see the note on themes below

var player: Player
var shown := true
var fade_tween: Tween

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if bar_theme:
		theme = bar_theme
	theme_type_variation = &"DashBar"
	show_percentage = false
	min_value = 0.0
	max_value = 1.0
	step = 0.001
	custom_minimum_size = bar_size
	size = bar_size
	z_index = 100   # drawn over the sprites
	position = head_offset - Vector2(bar_size.x / 2.0, bar_size.y)

	player = get_parent() as Player
	if player == null:
		push_warning("DashBar must be a direct child of the Player node.")
	if hide_when_ready:
		shown = false
		modulate.a = 0.0

func _process(_delta: float) -> void:
	if player == null or player.current_stats == null:
		return
	var ratio := player.dash_cooldown_ratio()   # 1.0 right after a dash, shrinking to 0.0 when ready
	value = ratio

	if hide_when_ready:
		var want := ratio > 0.0
		if want != shown:
			shown = want
			if fade_tween:
				fade_tween.kill()
			fade_tween = create_tween()
			fade_tween.tween_property(self, "modulate:a", 1.0 if want else 0.0, fade_time)
