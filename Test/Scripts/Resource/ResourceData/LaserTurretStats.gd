class_name LaserTurretStats
extends TurretStats

# attack_cooldown here = the rest after a beam ends, before the next charge starts.
# damage here = damage per hit while standing in the beam.

@export_group("Laser")
@export var laser_charge_time: float = 1.0      # the telegraph line
@export var laser_lock_time: float = 0.35       # the last part of the charge where the aim is frozen
@export var laser_duration: float = 1.2
@export var laser_width: float = 14.0
@export var laser_tick_interval: float = 0.25
@export var laser_lock_on_fire: bool = true     # false = the beam slowly follows the player
@export var laser_color: Color = Color(1.0, 0.25, 0.25)
