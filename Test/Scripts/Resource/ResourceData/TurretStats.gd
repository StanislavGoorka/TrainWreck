class_name TurretStats
extends EnemyStats

# Inherited from EnemyStats and used here:
#   attack_cooldown = seconds between shots
#   damage          = damage of one hit (1 = half a heart)
#   max_health      = health
# speed is not used, since a turret never moves.

@export_group("Turret")
@export var first_shot_delay: float = 0.6        # grace period when the room activates it
@export var turn_speed_degrees: float = 270.0    # how fast the barrel turns, 0 = instant

@export_group("Bullet")
@export var bullet_speed: float = 320.0
@export var bullet_lifetime: float = 4.0
