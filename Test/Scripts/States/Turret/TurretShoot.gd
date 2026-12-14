extends State

var cooldown_left := 0.0

func enter(_msg := {}) -> void:
	var s := actor.stats as TurretStats
	if s == null:
		push_error("%s needs a TurretStats resource assigned to Stats! It has: %s" % [actor.name, actor.stats])
		return
	cooldown_left = s.first_shot_delay
	actor.play_anim(&"Idle")

func physics_update(delta: float) -> void:
	var turret := actor as TurretEnemy
	var s := turret.stats as TurretStats
	if s == null:
		return
	var target: Node2D = turret.target
	if not is_instance_valid(target):
		transition_requested.emit(&"Idle")
		return

	# A frozen-slowed turret shoots less often.
	cooldown_left = maxf(cooldown_left - delta * turret.attack_speed_mult, 0.0)

	if not turret.can_shoot_at(target.global_position):
		return   # out of range, outside the cone, or something solid in the way
	turret.aim_at(target.global_position, delta)
	if cooldown_left <= 0.0 and turret.is_aimed_at(target.global_position):
		turret.fire_bullet()
		cooldown_left = s.attack_cooldown
