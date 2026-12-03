extends State

@export var hit_frame: int = 2   # animation frame on which the damage lands

var sprite: AnimatedSprite2D
var attack_area: Area2D
var hit_done := false

func enter(_msg := {}) -> void:
	sprite = actor.get_node("AnimatedSprite2D")
	attack_area = actor.get_node("AttackHitbox") as Area2D
	hit_done = false
	actor.velocity = Vector2.ZERO

	var target: Node2D = actor.target
	if is_instance_valid(target):
		actor.face_direction(target.global_position.x - actor.global_position.x)

	sprite.play("Attack")
	sprite.frame_changed.connect(_on_frame_changed)
	sprite.animation_finished.connect(_on_animation_finished)

func exit() -> void:
	if sprite == null:
		return
	if sprite.frame_changed.is_connected(_on_frame_changed):
		sprite.frame_changed.disconnect(_on_frame_changed)
	if sprite.animation_finished.is_connected(_on_animation_finished):
		sprite.animation_finished.disconnect(_on_animation_finished)

func physics_update(_delta: float) -> void:
	actor.velocity = Vector2.ZERO
	if not is_instance_valid(actor.target):
		transition_requested.emit(&"Idle")

func _on_frame_changed() -> void:
	if hit_done or sprite.animation != &"Attack" or sprite.frame < hit_frame:
		return
	hit_done = true
	for body in attack_area.get_overlapping_bodies():
		if body.is_in_group("Players") and body.has_method("take_damage"):
			body.take_damage(Player.HIT_DAMAGE)

func _on_animation_finished() -> void:
	transition_requested.emit(&"Chase")
