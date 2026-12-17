extends State

@export var acceleration: float = 450.0   # lower = more ice-like sliding (normal flyers)
@export var animation: StringName = &"Fly"

# Zigzag lunge
var side := 1.0
var lunge_dir := Vector2.ZERO
var leg_total := 0.0
var leg_left := 0.0
var pause_left := 0.0

func enter(_msg := {}) -> void:
	actor.get_node("AnimatedSprite2D").play(animation)
	var z := actor.stats as RageFlyingEnemy
	if z:
		side = 1.0 if randf() < 0.5 else -1.0
		leg_left = 0.0
		pause_left = 0.0

func physics_update(delta: float) -> void:
	var target: Node2D = actor.target
	if not is_instance_valid(target):
		transition_requested.emit(&"Idle")
		return

	var z := actor.stats as RageFlyingEnemy
	if z:
		_zigzag(delta, target, z)
	else:
		_drift(delta, target)

# The normal flyers: steer toward the way around, with the ice-like slide.
func _drift(delta: float, target: Node2D) -> void:
	var dir: Vector2 = actor.get_chase_direction(target.global_position, delta)
	var desired: Vector2 = dir * actor.stats.speed * actor.speed_mult
	actor.velocity = actor.velocity.move_toward(desired, acceleration * delta)
	actor.move_and_slide()
	if absf(actor.velocity.x) > 5.0:
		actor.face_direction(actor.velocity.x)

# Flying Enemy 1: straight, fast lunges, left and right of the best path.
func _zigzag(delta: float, target: Node2D, z: RageFlyingEnemy) -> void:
	actor.face_direction(target.global_position.x - actor.global_position.x)   # always looks at the player

	if pause_left > 0.0:
		# The coil: it brakes hard and waits for an instant before the next lunge.
		pause_left -= delta
		actor.velocity = actor.velocity.move_toward(Vector2.ZERO, z.acceleration * delta)
		actor.move_and_slide()
		return

	if leg_left <= 0.0:
		_start_leg(target, z, delta)

	leg_left -= delta
	var age: float = leg_total - leg_left
	# A burst at the start, easing down to a slower speed by the end of the lunge.
	var burst: float = z.leg_burst * clampf(1.0 - age / maxf(z.burst_time, 0.01), 0.0, 1.0)
	var fade: float = 1.0 - z.leg_slowdown * clampf(age / maxf(leg_total, 0.01), 0.0, 1.0)
	var desired: Vector2 = lunge_dir * z.speed * (fade + burst) * actor.speed_mult
	actor.velocity = actor.velocity.move_toward(desired, z.acceleration * delta)
	actor.move_and_slide()

	# Hitting a wall ends the lunge early, so it doesn't grind against it.
	if actor.get_slide_collision_count() > 0:
		leg_left = 0.0
	if leg_left <= 0.0:
		pause_left = z.pause_between_legs

# Picks the next lunge. The direction is locked for the whole leg, so each one is a straight, sharp line.
func _start_leg(target: Node2D, z: RageFlyingEnemy, delta: float) -> void:
	side = -side
	leg_total = randf_range(z.leg_time_min, maxf(z.leg_time_max, z.leg_time_min))
	leg_left = leg_total

	# The path direction already goes around walls. The lunge is angled off it.
	var base: Vector2 = actor.get_chase_direction(target.global_position, delta)
	var distance: float = actor.global_position.distance_to(target.global_position)
	var closeness := clampf(distance / maxf(z.straighten_range, 1.0), 0.0, 1.0)
	var angle := deg_to_rad(randf_range(z.angle_min_degrees, maxf(z.angle_max_degrees, z.angle_min_degrees))) * closeness

	var reach: float = maxf(z.speed * leg_total * 0.8, 90.0)   # about how far this lunge will carry it
	lunge_dir = base.rotated(side * angle)
	if angle > 0.01 and not actor.is_direction_clear(lunge_dir, reach):
		side = -side   # a wall on this side, so the other way
		lunge_dir = base.rotated(side * angle)
		if not actor.is_direction_clear(lunge_dir, reach):
			lunge_dir = base   # a tight spot: straight along the path

	# The turn is instant. Almost all of the previous speed is dropped, so the new line is sharp.
	actor.velocity = actor.velocity.limit_length(z.speed * 0.25)
