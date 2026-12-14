extends State

enum Phase { COOLDOWN, CHARGE, FIRE }

var phase: Phase = Phase.COOLDOWN
var phase_time := 0.0
var cooldown_left := 0.0
var tick_left := 0.0

func enter(_msg := {}) -> void:
	var s := actor.stats as LaserTurretStats
	if s == null:
		push_error("%s needs a LaserTurretStats resource assigned to Stats! It has: %s" % [actor.name, actor.stats])
		return
	phase = Phase.COOLDOWN
	cooldown_left = s.first_shot_delay
	actor.play_anim(&"Idle")

func exit() -> void:
	(actor as TurretEnemy).hide_beam()

func physics_update(delta: float) -> void:
	var turret := actor as TurretEnemy
	var s := turret.stats as LaserTurretStats
	if s == null:
		return
	var target: Node2D = turret.target
	if not is_instance_valid(target):
		transition_requested.emit(&"Idle")
		return

	var seen := turret.can_shoot_at(target.global_position)
	match phase:
		Phase.COOLDOWN:
			cooldown_left = maxf(cooldown_left - delta * turret.attack_speed_mult, 0.0)
			if seen:
				turret.aim_at(target.global_position, delta)
				if cooldown_left <= 0.0 and turret.is_aimed_at(target.global_position):
					_set_phase(Phase.CHARGE)

		Phase.CHARGE:
			phase_time += delta
			if not seen:
				_finish(0.5)   # lost sight of the player: a short pause, and no shot
				return
			var locked := phase_time >= s.laser_charge_time - s.laser_lock_time
			if not locked:
				turret.aim_at(target.global_position, delta)
			var length := turret.beam_length(turret.view_range)
			turret.show_beam(length, 3.0, Color(s.laser_color, 0.9 if locked else 0.45))
			if phase_time >= s.laser_charge_time:
				_set_phase(Phase.FIRE)

		Phase.FIRE:
			phase_time += delta
			if not s.laser_lock_on_fire and seen:
				turret.aim_at(target.global_position, delta, 0.35)   # a slow follow
			var length := turret.beam_length(turret.view_range)
			turret.show_beam(length, s.laser_width, s.laser_color)
			tick_left -= delta
			if tick_left <= 0.0:
				tick_left = s.laser_tick_interval
				turret.damage_player_in_beam(length, s.laser_width, s.damage)
			if phase_time >= s.laser_duration:
				_finish(s.attack_cooldown)

func _set_phase(new_phase: Phase) -> void:
	phase = new_phase
	phase_time = 0.0
	if phase == Phase.FIRE:
		tick_left = 0.0   # the first hit lands right away
		actor.play_anim(&"Shoot")

func _finish(cooldown: float) -> void:
	(actor as TurretEnemy).hide_beam()
	phase = Phase.COOLDOWN
	phase_time = 0.0
	cooldown_left = cooldown
	actor.play_anim(&"Idle")
