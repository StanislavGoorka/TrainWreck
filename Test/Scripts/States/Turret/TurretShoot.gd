extends State

var cooldown_left := 0.0
var debug_left := 0.0
var warned := false

func enter(_msg := {}) -> void:
	var s := actor.stats as TurretStats
	if s == null:
		push_error("%s needs a TurretStats resource assigned to Stats! It has: %s" % [actor.name, actor.stats])
		return
	cooldown_left = s.first_shot_delay
	actor.play_anim(&"Idle")

func physics_update(delta: float) -> void:
	var turret := actor as TurretEnemy
	if turret == null or not turret.stats is TurretStats:
		if not warned:
			warned = true
			push_error("%s: the root node must use TurretEnemy.gd and hold a TurretStats resource. Script: %s | Stats: %s" % [actor.name, actor.get_script(), actor.stats])
		return
	var s := turret.stats as TurretStats
	var target: Node2D = turret.target
	if not is_instance_valid(target):
		transition_requested.emit(&"Idle")
		return

	# A frozen-slowed turret shoots less often.
	cooldown_left = maxf(cooldown_left - delta * turret.attack_speed_mult, 0.0)

	var can_shoot := turret.can_shoot_at(target.global_position)
	var aimed := turret.is_aimed_at(target.global_position)

	debug_left -= delta
	if debug_left <= 0.0:
		debug_left = 1.0
		var bullet_name := turret.bullet_scene.resource_path if turret.bullet_scene else "NONE (the default red bullet)"
		print("[Turret] %s | %s | cooldown %.2f | aimed %s | bullet: %s" % [turret.name, turret.why_not(target.global_position), cooldown_left, aimed, bullet_name])

	if not can_shoot:
		return   # out of range, outside the cone, or something solid in the way
	turret.aim_at(target.global_position, delta)
	if cooldown_left <= 0.0 and turret.is_aimed_at(target.global_position):
		turret.fire_bullet()
		cooldown_left = s.attack_cooldown
