class_name WeaponStats
extends Resource

@export var damage: float = 1.0
@export var fire_rate: float = 1.0      # seconds between shots
@export var bullet_speed: float = 800.0
@export var shoot_range: float = 600.0
@export var knockback: float = 100.0   # push speed in px/s, 450 moves an enemy about 50 px
@export_group("Sound")
@export var shot_sound: AudioStream
@export_range(-30.0, 6.0, 0.5, "suffix:dB") var shot_volume_db: float = -15.0
@export_range(0.0, 0.5, 0.01) var shot_pitch_variation: float = 0.08   # 0.08 = the pitch varies by up to 8% either way
@export_group("Accuracy")
@export_range(0.0, 45.0, 0.1, "suffix:°") var spread_degrees: float = 10.0   # total cone angle, so 3.0 means up to 1.5° either way
