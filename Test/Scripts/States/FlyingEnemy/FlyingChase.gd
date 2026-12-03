extends State

@export var attack_range: float = 40.0     # distance at which the enemy stops and attacks
@export var attack_cooldown: float = 1.0   # seconds of chasing before it can attack again

var _cooldown := 0.0

func enter(_msg := {}) -> void:
	actor.get_node("AnimatedSprite2D").play("Chase")

func exit() -> void:
	_cooldown = attack_cooldown   # starts counting once the enemy leaves Chase to attack

func physics_update(delta: float) -> void:
	var target: Node2D = actor.target
	if not is_instance_valid(target):
		transition_requested.emit(&"Idle")
		return

	_cooldown = maxf(_cooldown - delta, 0.0)

	var dir: Vector2 = actor.get_chase_direction(target.global_position, delta)
	actor.velocity = dir * actor.stats.speed * actor.speed_mult
	actor.move_and_slide()
	actor.face_direction(dir.x)

	if _cooldown <= 0.0 and actor.global_position.distance_to(target.global_position) <= attack_range:
		transition_requested.emit(&"Attack")
