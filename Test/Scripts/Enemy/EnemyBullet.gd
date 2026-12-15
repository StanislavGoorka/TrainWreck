class_name EnemyBullet
extends Area2D

const SOLID_LAYERS := (1 << 0) | (1 << 6)   # walls (layer 1) and objects (layer 7)
const PLAYER_LAYER := 1 << 1                # player (layer 2)

@export var default_color := Color(1.0, 0.3, 0.2)
@export var default_radius := 7.0

var damage: float = 1.0
var speed: float = 320.0
var lifetime: float = 4.0
var direction := Vector2.RIGHT

var _age := 0.0
var _plain_art := false

func _ready() -> void:
	# Set in code so a forgotten mask can't break it. It hits the player and solid things, never other enemies.
	collision_layer = 0
	collision_mask = SOLID_LAYERS | PLAYER_LAYER
	monitoring = true
	monitorable = false
	rotation = direction.angle()
	add_to_group("EnemyBullets")
	body_entered.connect(_on_body_entered)

	# Works without any art: a collision circle and a red dot are built when the scene has none.
	if get_node_or_null("CollisionShape2D") == null:
		var shape := CollisionShape2D.new()
		var circle := CircleShape2D.new()
		circle.radius = default_radius
		shape.shape = circle
		add_child(shape)
	_plain_art = get_node_or_null("Sprite2D") == null and get_node_or_null("AnimatedSprite2D") == null
	queue_redraw()

func _draw() -> void:
	if _plain_art:
		draw_circle(Vector2.ZERO, default_radius, default_color)
		draw_circle(Vector2.ZERO, default_radius * 0.45, Color(1.0, 0.9, 0.6))

func _physics_process(delta: float) -> void:
	global_position += direction * speed * delta
	_age += delta
	if _age >= lifetime:
		queue_free()

func _on_body_entered(body: Node) -> void:
	if OS.is_debug_build():
		print("[EnemyBullet] hit '%s' (%s) after %.2fs" % [body.name, body.get_class(), _age])
	if body.is_in_group("Players") and body.has_method("take_damage"):
		body.take_damage(damage)
	queue_free()   # any wall, object or the player
