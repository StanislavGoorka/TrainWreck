class_name RageFlyingEnemy
extends EnemyStats

# speed (inherited) = the base speed of each lunge. Progress toward the player is about speed × cos(angle).

@export_group("Zigzag")
@export var leg_time_min: float = 0.14         # shortest lunge, in seconds
@export var leg_time_max: float = 0.30         # longest lunge. Each leg picks a random length in between
@export_range(10.0, 85.0, 1.0) var angle_min_degrees: float = 35.0   # how far each lunge leans off the straight path
@export_range(10.0, 85.0, 1.0) var angle_max_degrees: float = 60.0
@export var acceleration: float = 12000.0      # how sharply it changes speed. High = it snaps
@export var leg_burst: float = 0.5             # extra speed at the start of a lunge (0.5 = 50% faster)
@export var burst_time: float = 0.12           # how long the burst takes to fade
@export_range(0.0, 0.9, 0.05) var leg_slowdown: float = 0.35   # how much speed it loses by the end of a lunge
@export var pause_between_legs: float = 0.04   # the coil before the next lunge. 0 = no pause
@export var straighten_range: float = 160.0    # closer than this, the lunges straighten so it can land the hit
