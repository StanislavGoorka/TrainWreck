class_name TurretEnemy
extends Enemy

const BLOCK_MASK := (1 << 0) | (1 << 6)   # walls (layer 1) and objects (layer 7) block sight, bullets and the beam
const PLAYER_MASK := 1 << 1               # player (layer 2)
const AIM_TOLERANCE := 6.0                # degrees: how close the barrel must be before it shoots

@export_group("Vision")
@export var view_range: float = 900.0
@export_range(10.0, 360.0, 1.0) var view_angle_degrees: float = 360.0   # 360 = sees all around
@export var view_direction_degrees: float = 0.0                         # where the cone points: 0 = right, 90 = down

@export_group("Bullet")
@export var bullet_scene: PackedScene     # empty = a plain red bullet built in code

var barrel: Node2D
var muzzle: Node2D
var aim_angle := 0.0
var beam: LaserBeam
var _base_sprite: AnimatedSprite2D

func _init() -> void:
	contact_damage = false   # a turret is a structure, so standing on it doesn't hurt

func _ready() -> void:
	super()
	if not stats is TurretStats:
		push_error("%s needs a TurretStats (or LaserTurretStats) resource assigned to Stats!" % name)
	barrel = get_node_or_null("Barrel") as Node2D
	muzzle = get_node_or_null("Barrel/Muzzle") as Node2D
	aim_angle = deg_to_rad(view_direction_degrees)
	if barrel:
		barrel.global_rotation = aim_angle

	_base_sprite = get_node_or_null("AnimatedSprite2D") as AnimatedSprite2D
	if _base_sprite:
		_base_sprite.animation_finished.connect(_on_base_animation_finished)
	died.connect(_on_turret_died)

# A turret is bolted down.
func knockback_allowed() -> bool:
	return false

func set_frozen(value: bool) -> void:
	super(value)
	if value:
		hide_beam()   # a frozen turret's beam would otherwise stay on screen

# --- Positions and aiming --------------------------------------------------

func pivot_position() -> Vector2:
	return barrel.global_position if barrel else global_position

func muzzle_position() -> Vector2:
	return muzzle.global_position if muzzle else pivot_position()

func aim_direction() -> Vector2:
	return Vector2.RIGHT.rotated(aim_angle)

# speed_scale slows the turning down, for example while a laser slowly follows.
func aim_at(point: Vector2, delta: float, speed_scale: float = 1.0) -> void:
	var s := stats as TurretStats
	var wanted := (point - pivot_position()).angle()
	var turn := deg_to_rad(s.turn_speed_degrees) * speed_scale
	if turn <= 0.0:
		aim_angle = wanted
	else:
		var step := turn * delta
		aim_angle += clampf(angle_difference(aim_angle, wanted), -step, step)
	aim_angle = wrapf(aim_angle, -PI, PI)
	if barrel:
		barrel.global_rotation = aim_angle

func is_aimed_at(point: Vector2) -> bool:
	var wanted := (point - pivot_position()).angle()
	return absf(angle_difference(aim_angle, wanted)) <= deg_to_rad(AIM_TOLERANCE)

# --- Sight ------------------------------------------------------------------

# In range, inside the view cone, and nothing solid in the way.
func can_shoot_at(point: Vector2) -> bool:
	if global_position.distance_to(point) > view_range:
		return false
	if view_angle_degrees < 359.5:
		var facing := Vector2.RIGHT.rotated(deg_to_rad(view_direction_degrees))
		var angle := absf(rad_to_deg(facing.angle_to(point - global_position)))
		if angle > view_angle_degrees * 0.5:
			return false
	return has_line_of_sight(point)

func has_line_of_sight(point: Vector2) -> bool:
	var query := PhysicsRayQueryParameters2D.create(muzzle_position(), point, BLOCK_MASK)
	query.collide_with_areas = false
	query.exclude = [get_rid()]
	return get_world_2d().direct_space_state.intersect_ray(query).is_empty()

# --- Bullets --------------------------------------------------------------

func fire_bullet() -> void:
	var s := stats as TurretStats
	print("[Turret] %s: fire_bullet() called" % name)
	var node: Node = bullet_scene.instantiate() if bullet_scene else EnemyBullet.new()
	var bullet := node as EnemyBullet
	if bullet == null:
		push_error("%s: the root node of '%s' is a %s with script %s. It must use EnemyBullet.gd." % [
			name, bullet_scene.resource_path if bullet_scene else "the default bullet", node.get_class(), node.get_script()])
		node.queue_free()
		return
	bullet.damage = s.damage
	bullet.speed = s.bullet_speed
	bullet.lifetime = s.bullet_lifetime
	bullet.direction = aim_direction()
	get_tree().current_scene.add_child(bullet)
	bullet.global_position = muzzle_position()
	print("[Turret] %s fired from %s in direction %s | speed %.0f" % [name, bullet.global_position, aim_direction(), bullet.speed])
	play_anim(&"Shoot")

# --- Laser ------------------------------------------------------------------

# Says which check stops the turret from shooting, or "OK".
func why_not(point: Vector2) -> String:
	var dist := global_position.distance_to(point)
	if dist > view_range:
		return "OUT OF RANGE (%.0f px away, View Range is %.0f)" % [dist, view_range]
	if view_angle_degrees < 359.5:
		var facing := Vector2.RIGHT.rotated(deg_to_rad(view_direction_degrees))
		var angle := absf(rad_to_deg(facing.angle_to(point - global_position)))
		if angle > view_angle_degrees * 0.5:
			return "OUTSIDE THE CONE (%.0f° from the view direction, half-angle is %.0f°)" % [angle, view_angle_degrees * 0.5]
	var query := PhysicsRayQueryParameters2D.create(muzzle_position(), point, BLOCK_MASK)
	query.collide_with_areas = false
	query.exclude = [get_rid()]
	var hit := get_world_2d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		var collider: Object = hit.collider
		var who: String = String(collider.name) if collider is Node else str(collider)
		return "SIGHT BLOCKED by '%s' (%s) at %s | muzzle at %s" % [who, collider.get_class(), hit.position, muzzle_position()]
	return "OK"

# How far the beam reaches before a wall or an object stops it.
func beam_length(max_length: float) -> float:
	var origin := muzzle_position()
	var query := PhysicsRayQueryParameters2D.create(origin, origin + aim_direction() * max_length, BLOCK_MASK)
	query.collide_with_areas = false
	var hit := get_world_2d().direct_space_state.intersect_ray(query)
	return max_length if hit.is_empty() else origin.distance_to(hit.position)

func show_beam(length: float, width: float, color: Color) -> void:
	if beam == null:
		beam = LaserBeam.new()
		beam.z_index = 40
		add_child(beam)
	beam.global_position = muzzle_position()
	beam.global_rotation = aim_angle
	beam.setup(length, width, color)
	beam.visible = true

func hide_beam() -> void:
	if beam:
		beam.visible = false

# A real shape query, so the player's actual body decides the hit, and a dash passes through.
func damage_player_in_beam(length: float, width: float, amount: float) -> void:
	var shape := RectangleShape2D.new()
	shape.size = Vector2(length, width)
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = shape
	query.collision_mask = PLAYER_MASK
	query.collide_with_areas = false
	query.transform = Transform2D(aim_angle, muzzle_position() + aim_direction() * (length * 0.5))
	for hit in get_world_2d().direct_space_state.intersect_shape(query, 4):
		var body: Node = hit.collider
		if body.is_in_group("Players") and body.has_method("take_damage"):
			body.take_damage(amount)
			return

# --- Animation and death ------------------------------------------------------

func _on_base_animation_finished() -> void:
	if not is_dead and _base_sprite.animation == &"Shoot":
		play_anim(&"Idle")

func _on_turret_died(_enemy: Enemy) -> void:
	hide_beam()
	if barrel:
		barrel.visible = false
