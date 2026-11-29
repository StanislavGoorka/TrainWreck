extends State

var debug_left := 0.0
var cooldown_left := 0.0

func enter(_msg := {}) -> void:
	var s := actor.stats as DirectionalSpinBossStats
	if s == null:
		push_error("%s needs a DirectionalSpinBossStats resource assigned to Stats! It has: %s" % [actor.name, actor.stats])
		return
	cooldown_left = s.attack_cooldown / actor.attack_speed_mult   # a slowed boss attacks less often
	actor.play_anim(&"Chase")
	AttackAreaDebug.get_for(actor, s).mode = AttackAreaDebug.Mode.IDLE

func physics_update(delta: float) -> void:
	var target: Node2D = actor.target
	if not is_instance_valid(target):
		transition_requested.emit(&"Idle")
		return

	var s := actor.stats as DirectionalSpinBossStats
	var dir: Vector2 = actor.get_chase_direction(target.global_position, delta)
	actor.velocity = dir * s.speed * actor.speed_mult
	actor.move_and_slide()
	actor.face_direction(dir.x)

	cooldown_left -= delta
	var distance: float = actor.global_position.distance_to(target.global_position)
	var sees: bool = actor.can_see(target.global_position)

	debug_left -= delta
	if debug_left <= 0.0:
		debug_left = 1.0
		print("[SpinChase] cooldown left %.1f | distance %.0f (trigger %.0f) | can_see %s" % [cooldown_left, distance, s.attack_trigger_range, sees])

	if cooldown_left <= 0.0 and distance <= s.attack_trigger_range and sees:
		transition_requested.emit(&"Attack")
