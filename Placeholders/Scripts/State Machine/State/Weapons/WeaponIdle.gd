extends WeaponState

const BULLET := preload("res://Placeholders/Scenes/Characters/bullet.tscn")

# Failsafes, in case the fire rate gets extreme.
const MAX_ACTIVE_BULLETS := 120        # no new bullets while this many are in flight
const SHOT_SOUND_MAX_VOICES := 10       # at most this many shot sounds overlap
const SHOT_SOUND_MIN_INTERVAL := 0.02

func physics_update(_delta: float) -> void:
	%Arrow.play("Idle")
	var player := aim.get_parent() as Player
	if Input.is_action_pressed("Shoot") and player.can_shoot():
		_shoot(player)
		transition_requested.emit(&"WeaponCooldown")   # the cooldown still runs when a shot was skipped

func _shoot(player: Player) -> void:
	if get_tree().get_nodes_in_group("PlayerBullets").size() >= MAX_ACTIVE_BULLETS:
		return

	var stats := player.current_weapon_stats
	var bullet := BULLET.instantiate()
	%Arrow.play("Shot")
	aim.call("recoil")   # gun kick

	bullet.global_position = %ShootingPoint.global_position
	bullet.rotation = %ShootingPoint.global_rotation + _random_spread(stats.spread_degrees)
	bullet.damage = stats.damage
	bullet.speed = stats.bullet_speed
	bullet.knockback = stats.knockback
	bullet.statuses = player.roll_bullet_statuses()
	get_tree().current_scene.add_child(bullet)

	Audio.play_sfx(stats.shot_sound, stats.shot_volume_db, stats.shot_pitch_variation,
		SHOT_SOUND_MAX_VOICES, SHOT_SOUND_MIN_INTERVAL)

# A random angle inside the cone, in radians. Most shots land near the center and fewer at the edges.
func _random_spread(total_degrees: float) -> float:
	if total_degrees <= 0.0:
		return 0.0
	var half := deg_to_rad(total_degrees) * 0.5
	return (randf() + randf() - 1.0) * half   # two random numbers added together cluster around the middle
