class_name DirectionalSpinBossStats
extends BossStats

# attack_cooldown (seconds of chasing between attacks) comes from EnemyStats, so set it on the resource.

@export_group("Directional Spin")
@export var attack_trigger_range: float = 200.0     # how close you must be for it to start an attack
@export var attack_radius: float = 220.0            # reach of the half circle
@export_range(30.0, 360.0, 1.0) var attack_arc_degrees: float = 180.0   # 180 = a half circle
@export var attack_damage: float = 1.0              # 1 = half a heart
@export var recovery_time: float = 0.6              # standing still after an attack

@export_group("Timing fallbacks")
# The windup and the attack last as long as their animations. These are used only when an animation is missing.
@export var windup_time: float = 0.6
@export var attack_time: float = 0.5

@export_group("Damage window")
# Which part of the attack animation can hurt, as a fraction of its length.
@export_range(0.0, 1.0, 0.01) var damage_start: float = 0.0
@export_range(0.0, 1.0, 0.01) var damage_end: float = 1.0

@export_group("Debug")
@export var show_attack_area: bool = false          # draws the half circle in red during the attack
