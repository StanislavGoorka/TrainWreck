class_name AttackAreaDebug
extends Node2D

static var global_show := false   # F4 toggles it in the editor, without touching the stats resource

enum Mode { IDLE, WINDUP, ATTACK, RECOVER }

var stats: DirectionalSpinBossStats
var mode: Mode = Mode.IDLE
var facing := Vector2.DOWN
var damage_active := false    # the attack is inside its damage window
var hit_landed := false       # the damage for this attack is already used up

# One debug node per boss, created the first time a state asks for it.
static func get_for(actor: Node, s: DirectionalSpinBossStats) -> AttackAreaDebug:
	var existing := actor.get_node_or_null("AttackAreaDebug") as AttackAreaDebug
	if existing:
		existing.stats = s
		return existing
	var node := AttackAreaDebug.new()
	node.name = "AttackAreaDebug"
	node.stats = s
	node.z_index = 50
	actor.add_child(node)
	return node

func _unhandled_input(event: InputEvent) -> void:
	if OS.has_feature("editor") and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F4:
		global_show = not global_show

func _process(_delta: float) -> void:
	queue_redraw()

func _draw() -> void:
	if stats == null or not (global_show or stats.show_attack_area):
		return

	# The rings are always drawn, so the ranges can be tuned while the boss chases.
	draw_arc(Vector2.ZERO, stats.attack_trigger_range, 0.0, TAU, 64, Color(0.3, 0.6, 1.0, 0.8), 2.0)
	draw_arc(Vector2.ZERO, stats.attack_radius, 0.0, TAU, 64, Color(1.0, 1.0, 1.0, 0.25), 1.0)

	if mode == Mode.IDLE or mode == Mode.RECOVER:
		return

	var color := Color(1.0, 0.9, 0.2, 0.25)               # windup
	if mode == Mode.ATTACK:
		if hit_landed:
			color = Color(0.6, 0.6, 0.6, 0.3)             # already hit
		elif damage_active:
			color = Color(1.0, 0.15, 0.15, 0.4)           # dangerous right now
		else:
			color = Color(1.0, 0.9, 0.2, 0.25)            # attack animation, but not inside the damage window

	var half := deg_to_rad(stats.attack_arc_degrees) * 0.5
	var points := PackedVector2Array([Vector2.ZERO])
	var steps := 32
	for i in steps + 1:
		var a: float = facing.angle() - half + (half * 2.0) * float(i) / float(steps)
		points.append(Vector2.from_angle(a) * stats.attack_radius)
	draw_colored_polygon(points, color)
	draw_line(Vector2.ZERO, facing * stats.attack_radius, Color(color, 1.0), 3.0)
