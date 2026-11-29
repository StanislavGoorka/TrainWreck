extends State

enum Phase { WINDUP, ATTACK, RECOVER }
enum Dir { LEFT, RIGHT, UP, DOWN }

const SUFFIXES: Array[String] = ["Left", "Right", "Up", "Down"]
const DIRECTIONS: Array[Vector2] = [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]

var phase: Phase = Phase.WINDUP
var phase_time := 0.0
var phase_length := 0.0
var dir: Dir = Dir.DOWN
var hit_landed := false
var debug_view: AttackAreaDebug

func enter(_msg := {}) -> void:
	var s := actor.stats as DirectionalSpinBossStats
	if s == null:
		push_error("%s needs a DirectionalSpinBossStats resource assigned to Stats! It has: %s" % [actor.name, actor.stats])
		return
	actor.velocity = Vector2.ZERO
	dir = _pick_direction()

	# Left and Right are separate animations, so the sprite must not be mirrored.
	var sprite := _sprite()
	sprite.flip_h = false
	sprite.rotation = 0.0

	debug_view = AttackAreaDebug.get_for(actor, s)
	debug_view.facing = DIRECTIONS[dir]
	print("[SpinAttack] started, direction ", SUFFIXES[dir])
	_start_phase(Phase.WINDUP)

func exit() -> void:
	if debug_view:
		debug_view.mode = AttackAreaDebug.Mode.IDLE
		debug_view.damage_active = false

func physics_update(delta: float) -> void:
	var s := actor.stats as DirectionalSpinBossStats
	if s == null:
		return
	phase_time += delta
	match phase:
		Phase.WINDUP:
			if phase_time >= phase_length:
				_start_phase(Phase.ATTACK)
		Phase.ATTACK:
			_check_hit(s)
			if phase_time >= phase_length:
				_start_phase(Phase.RECOVER)
		Phase.RECOVER:
			if phase_time >= phase_length:
				transition_requested.emit(&"Chase")

func _start_phase(new_phase: Phase) -> void:
	var s := actor.stats as DirectionalSpinBossStats
	phase = new_phase
	phase_time = 0.0
	match phase:
		Phase.WINDUP:
			phase_length = _play("WindUp", s.windup_time)
			debug_view.mode = AttackAreaDebug.Mode.WINDUP
			debug_view.damage_active = false
			debug_view.hit_landed = false
		Phase.ATTACK:
			phase_length = _play("SpinAttack", s.attack_time)
			hit_landed = false
			debug_view.mode = AttackAreaDebug.Mode.ATTACK
			debug_view.hit_landed = false
		Phase.RECOVER:
			phase_length = s.recovery_time
			debug_view.mode = AttackAreaDebug.Mode.RECOVER
			debug_view.damage_active = false
			actor.play_anim(&"Idle")

# The side the player is on: whichever axis they are farther along.
func _pick_direction() -> Dir:
	var target: Node2D = actor.target
	if not is_instance_valid(target):
		return Dir.DOWN
	var d: Vector2 = target.global_position - actor.global_position
	if absf(d.x) > absf(d.y):
		return Dir.LEFT if d.x < 0.0 else Dir.RIGHT
	return Dir.UP if d.y < 0.0 else Dir.DOWN

# The player is hit when they are inside the radius AND inside the arc around the attack direction.
func _check_hit(s: DirectionalSpinBossStats) -> void:
	var ratio: float = phase_time / maxf(phase_length, 0.001)
	var in_window: bool = ratio >= s.damage_start and ratio <= s.damage_end
	debug_view.damage_active = in_window
	debug_view.hit_landed = hit_landed

	if hit_landed or not in_window:
		return
	var target: Node2D = actor.target
	if not is_instance_valid(target) or not target.has_method("take_damage"):
		return
	if target.get("invulnerable"):
		return   # dashing through the attack, so the hit isn't used up

	var to_target: Vector2 = target.global_position - actor.global_position
	if to_target.length() > s.attack_radius:
		return
	var direction: Vector2 = DIRECTIONS[dir]
	var angle: float = absf(rad_to_deg(direction.angle_to(to_target)))
	if angle > s.attack_arc_degrees * 0.5:
		return

	target.take_damage(s.attack_damage)
	hit_landed = true   # once per attack
	debug_view.hit_landed = true

# Plays "<prefix><Direction>" (for example WindUpLeft) and returns how long it lasts.
func _play(prefix: String, fallback: float) -> float:
	var anim := StringName(prefix + SUFFIXES[dir])
	var sprite := _sprite()
	if sprite.sprite_frames and sprite.sprite_frames.has_animation(anim):
		sprite.play(anim)
		return maxf(_anim_length(sprite, anim), 0.05)
	push_warning("The boss has no animation named '%s' (using a %.1fs fallback)." % [anim, fallback])
	return fallback

func _anim_length(sprite: AnimatedSprite2D, anim: StringName) -> float:
	var frames := sprite.sprite_frames
	var fps: float = frames.get_animation_speed(anim)
	if fps <= 0.0:
		return 0.0
	var total := 0.0
	for i in frames.get_frame_count(anim):
		total += frames.get_frame_duration(anim, i)
	return total / fps

func _sprite() -> AnimatedSprite2D:
	return actor.get_node("AnimatedSprite2D") as AnimatedSprite2D
