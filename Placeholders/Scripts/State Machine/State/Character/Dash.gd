extends PlayerState

const DASH_SPEED := 2500.0          # pixels per second, fixed. Items change the distance, never the speed.
const MIN_DASH_DISTANCE := 6.0      # shorter than this (a wall right in front) and the dash doesn't happen
const SAFETY_TIME := 0.25           # a dash that somehow takes longer than planned is cut off

const ENEMY_LAYER := 3
const GROUND_LAYER := 6
const SOLID_MASK := (1 << 0) | (1 << 6)   # layers 1 (walls) and 7 (objects)
const GROUND_MASK := 1 << 5               # layer 6 (holes)

@export var dash_animation: StringName = &"Dash"

var dash_direction := Vector2.RIGHT
var dash_start := Vector2.ZERO
var distance := 0.0
var duration := 0.0
var elapsed := 0.0
var crossing := false
var saved_layer := 0
var saved_mask := 0
var sprites: Array[AnimatedSprite2D] = []

func enter(msg := {}) -> void:
	var requested: Vector2 = msg.get("direction", Vector2.ZERO)
	dash_direction = requested.normalized() if requested != Vector2.ZERO else player.last_move_direction
	dash_start = player.global_position
	elapsed = 0.0

	_plan_dash()
	duration = distance / DASH_SPEED

	# A dash blocked right away doesn't use up the cooldown.
	if distance >= MIN_DASH_DISTANCE:
		player.start_dash_cooldown()

	player.invulnerable = true
	saved_layer = player.collision_layer
	saved_mask = player.collision_mask
	player.collision_layer = 0
	player.set_collision_mask_value(ENEMY_LAYER, false)
	if crossing:
		player.set_collision_mask_value(GROUND_LAYER, false)

	sprites.clear()
	sprites.append(player.get_node("Body") as AnimatedSprite2D)
	sprites.append(player.get_node("Head") as AnimatedSprite2D)
	if dash_direction.x != 0:
		sprites[0].flip_h = dash_direction.x < 0
	_play_dash_animation()

func exit() -> void:
	# If something stopped the dash over a hole, the player goes back to where it began.
	if crossing and _over_hole():
		player.global_position = dash_start

	player.invulnerable = false
	player.collision_layer = saved_layer
	player.collision_mask = saved_mask
	# Without this, the dash speed would carry into the slide.
	player.velocity = player.velocity.limit_length(player.current_stats.speed)
	for sprite in sprites:
		sprite.speed_scale = 1.0

func physics_update(delta: float) -> void:
	elapsed += delta
	var travelled: float = player.global_position.distance_to(dash_start)
	var remaining: float = maxf(distance - travelled, 0.0)
	if remaining <= 0.5 or elapsed >= duration + SAFETY_TIME:
		_finish()
		return
	# The last frame is trimmed, so the dash travels exactly the planned distance.
	player.velocity = dash_direction * minf(DASH_SPEED, remaining / delta)
	player.move_and_slide()

func _finish() -> void:
	var d := Input.get_vector("MoveLeft", "MoveRight", "MoveUp", "MoveDown")
	transition_requested.emit(&"Move" if d != Vector2.ZERO else &"Idle")

# --- Planning: how far can this dash actually go? ------------------------

func _plan_dash() -> void:
	var wanted: float = player.current_stats.dash_distance
	var reach: float = minf(_free_distance(SOLID_MASK, wanted), _room_limit())
	crossing = false
	distance = 0.0
	if reach < MIN_DASH_DISTANCE:
		return

	if _is_open_ground(dash_start + dash_direction * reach):
		# The landing spot is solid ground, so holes on the way can be crossed.
		distance = reach
		crossing = true
	else:
		# Not enough range to clear the hole, so the dash stops at its edge.
		distance = _free_distance(SOLID_MASK | GROUND_MASK, reach)

# How far the player's body can move in the dash direction before touching something in the mask.
func _free_distance(mask: int, max_distance: float) -> float:
	if max_distance <= 0.0:
		return 0.0
	var query := _make_query(mask, dash_start)
	query.motion = dash_direction * max_distance
	var space: PhysicsDirectSpaceState2D = player.get_world_2d().direct_space_state
	var result: PackedFloat32Array = space.cast_motion(query)
	if result.size() < 2:
		return max_distance
	return max_distance * result[0]

# The room's edge keeps the dash inside the room. The player's body size is kept inside it.
func _room_limit() -> float:
	var nav := RoomNav.find_for(player.get_tree(), dash_start)
	if nav == null:
		return INF
	var half := _body_half_extents()
	var inner: Rect2 = nav.rect.grow_individual(-half.x, -half.y, -half.x, -half.y)
	var limit := INF
	if dash_direction.x > 0.001:
		limit = minf(limit, (inner.end.x - dash_start.x) / dash_direction.x)
	elif dash_direction.x < -0.001:
		limit = minf(limit, (inner.position.x - dash_start.x) / dash_direction.x)
	if dash_direction.y > 0.001:
		limit = minf(limit, (inner.end.y - dash_start.y) / dash_direction.y)
	elif dash_direction.y < -0.001:
		limit = minf(limit, (inner.position.y - dash_start.y) / dash_direction.y)
	return maxf(limit, 0.0)

func _body_half_extents() -> Vector2:
	var node := player.get_node_or_null("CollisionShape2D") as CollisionShape2D
	if node == null or node.shape == null:
		return Vector2(16, 16)
	var s := node.shape
	if s is CircleShape2D:
		return Vector2(s.radius, s.radius)
	if s is RectangleShape2D:
		return s.size / 2.0
	if s is CapsuleShape2D:
		return Vector2(s.radius, maxf(s.height / 2.0, s.radius))
	return Vector2(16, 16)

func _is_open_ground(pos: Vector2) -> bool:
	var query := _make_query(GROUND_MASK | SOLID_MASK, pos)
	var space: PhysicsDirectSpaceState2D = player.get_world_2d().direct_space_state
	return space.intersect_shape(query, 1).is_empty()

func _over_hole() -> bool:
	var query := _make_query(GROUND_MASK, player.global_position)
	var space: PhysicsDirectSpaceState2D = player.get_world_2d().direct_space_state
	return not space.intersect_shape(query, 1).is_empty()

func _make_query(mask: int, at: Vector2) -> PhysicsShapeQueryParameters2D:
	var shape_node := player.get_node("CollisionShape2D") as CollisionShape2D
	var excluded: Array[RID] = [player.get_rid()]
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = shape_node.shape
	query.collision_mask = mask
	query.collide_with_areas = false
	query.exclude = excluded
	query.transform = Transform2D(0.0, at + (shape_node.global_position - player.global_position))
	return query

# --- Animation -----------------------------------------------------------

func _play_dash_animation() -> void:
	if duration <= 0.0:
		return
	for sprite in sprites:
		if not sprite.sprite_frames or not sprite.sprite_frames.has_animation(dash_animation):
			continue
		var frames := sprite.sprite_frames.get_frame_count(dash_animation)
		var fps := sprite.sprite_frames.get_animation_speed(dash_animation)
		if frames > 0 and fps > 0.0:
			sprite.speed_scale = (frames / fps) / duration   # one animation cycle fits the dash
		sprite.play(dash_animation)
