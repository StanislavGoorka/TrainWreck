## Laureth's boss states (DirectionalSpinIdle, DirectionalSpinChase, DirectionalSpinAttack)
## and the AttackAreaDebug overlay they share.
extends "res://tests/helpers/tw_test_suite.gd"

const DirectionalSpinIdle := preload("res://Test/Scripts/States/BossScripts/DirectionalSpinIdle.gd")
const DirectionalSpinChase := preload("res://Test/Scripts/States/BossScripts/DirectionalSpinChase.gd")
const DirectionalSpinAttack := preload("res://Test/Scripts/States/BossScripts/DirectionalSpinAttack.gd")

const DIRECTIONS: Array[String] = ["Left", "Right", "Up", "Down"]
## WindUp<Direction> has 2 frames at 8 fps, SpinAttack<Direction> 4 frames at 8 fps.
const WINDUP_LENGTH := 0.25
const ATTACK_LENGTH := 0.5
const PLAYER_HEALTH := 20.0   # stays under StatLimits.MAX_HEALTH

var boss: Boss
var stats: DirectionalSpinBossStats
var player: Player
var requests: Array = []


func before_test() -> void:
	super.before_test()
	requests = []
	stats = Factory.directional_spin_boss_stats({
		"boss_name": "Test Boss", "speed": 200.0, "attack_cooldown": 2.0,
		"attack_trigger_range": 160.0, "attack_radius": 200.0, "attack_arc_degrees": 180.0,
		"attack_damage": 1.0, "recovery_time": 0.5, "windup_time": 0.375, "attack_time": 0.75,
	})
	boss = _make_boss(stats)
	add_child(boss)
	var machine: StateMachine = boss.get_node("StateMachine")
	machine.process_mode = Node.PROCESS_MODE_DISABLED
	for state: State in machine.states.values():
		state.transition_requested.connect(func(state_name: StringName, _msg := {}) -> void: requests.append(state_name))

	player = auto_free(Factory.player(Factory.character_stats(PLAYER_HEALTH)))
	add_child(player)
	player.set_physics_process(false)
	player.global_position = Vector2(1000, 0)


func _make_boss(boss_stats: EnemyStats) -> Boss:
	var result: Boss = auto_free(Factory.enemy(boss_stats, {
		"Idle": DirectionalSpinIdle, "Chase": DirectionalSpinChase,
		"Attack": DirectionalSpinAttack, "Dead": Factory.RecordingState,
	}, Boss))
	var frames: SpriteFrames = result.get_node("AnimatedSprite2D").sprite_frames
	for dir in DIRECTIONS:
		_add_animation(frames, "WindUp" + dir, 2)
		_add_animation(frames, "SpinAttack" + dir, 4)
	return result


static func _add_animation(frames: SpriteFrames, anim: String, frame_count: int) -> void:
	frames.add_animation(anim)
	frames.set_animation_loop(anim, false)
	frames.set_animation_speed(anim, 8.0)
	for i in frame_count:
		frames.add_frame(anim, Factory.texture(Vector2(8, 8)))


func _state(state_name: String) -> State:
	return boss.get_node("StateMachine/" + state_name)


func _sprite() -> AnimatedSprite2D:
	return boss.get_node("AnimatedSprite2D")


func _overlay() -> AttackAreaDebug:
	return boss.get_node("AttackAreaDebug")


## Puts the player at [param offset] from the boss and starts an attack (the windup).
func _attack_toward(offset: Vector2) -> State:
	boss.target = player
	player.global_position = boss.global_position + offset
	var attack := _state("Attack")
	attack.enter()
	return attack


## Steps [param attack] through the windup and the whole attack phase.
func _finish_attack(attack: State) -> void:
	attack.physics_update(WINDUP_LENGTH)
	for step in 4:
		attack.physics_update(0.125)   # 4 x 0.125 = ATTACK_LENGTH


# --- DirectionalSpinIdle -----------------------------------------------------------

func test_idle_stands_still_and_plays_idle() -> void:
	boss.velocity = Vector2(50, 0)
	_state("Idle").enter()
	assert_vector(boss.velocity).is_equal(Vector2.ZERO)
	assert_str(String(_sprite().animation)).is_equal("Idle")


func test_idle_waits_until_the_room_gives_it_a_target() -> void:
	var idle := _state("Idle")
	idle.physics_update(0.125)
	assert_array(requests).is_empty()
	boss.target = player
	idle.physics_update(0.125)
	assert_array(requests).contains_exactly(&"Chase")


# --- DirectionalSpinChase ----------------------------------------------------------

func test_chase_starts_the_attack_cooldown_and_plays_chase() -> void:
	var chase := _state("Chase")
	chase.enter()
	assert_float(chase.cooldown_left).is_equal(2.0)
	assert_str(String(_sprite().animation)).is_equal("Chase")


func test_a_slowed_boss_waits_longer_between_attacks() -> void:
	boss.attack_speed_mult = 0.5
	var chase := _state("Chase")
	chase.enter()
	assert_float(chase.cooldown_left).is_equal(4.0)


func test_chase_adds_a_single_idle_attack_area_overlay() -> void:
	_state("Chase").enter()
	_state("Chase").enter()
	var overlays := boss.get_children().filter(func(n: Node) -> bool: return n is AttackAreaDebug)
	assert_array(overlays).has_size(1)
	assert_int(overlays[0].mode).is_equal(AttackAreaDebug.Mode.IDLE)
	assert_object(overlays[0].stats).is_same(stats)


func test_chase_goes_idle_without_a_target() -> void:
	var chase := _state("Chase")
	chase.enter()
	chase.physics_update(0.125)
	assert_array(requests).contains_exactly(&"Idle")


func test_chase_moves_toward_the_target() -> void:
	var chase := _state("Chase")
	chase.enter()
	boss.target = player
	chase.physics_update(0.125)
	assert_vector(boss.velocity).is_equal_approx(Vector2(200, 0), Vector2.ONE * 0.01)


func test_chase_speed_follows_the_status_slow() -> void:
	var chase := _state("Chase")
	chase.enter()
	boss.target = player
	boss.speed_mult = 0.5
	chase.physics_update(0.125)
	assert_vector(boss.velocity).is_equal_approx(Vector2(100, 0), Vector2.ONE * 0.01)


func test_chase_does_not_attack_before_the_cooldown_ends() -> void:
	var chase := _state("Chase")
	chase.enter()
	boss.target = player
	player.global_position = boss.global_position + Vector2(50, 0)
	chase.physics_update(1.0)
	assert_array(requests).is_empty()


func test_chase_attacks_when_close_enough_after_the_cooldown() -> void:
	var chase := _state("Chase")
	chase.enter()
	boss.target = player
	player.global_position = boss.global_position + Vector2(100, 0)
	chase.physics_update(2.0)
	assert_array(requests).contains_exactly(&"Attack")


func test_chase_keeps_chasing_when_too_far_to_attack() -> void:
	var chase := _state("Chase")
	chase.enter()
	boss.target = player
	player.global_position = boss.global_position + Vector2(800, 0)
	chase.physics_update(3.0)
	assert_array(requests).is_empty()


## Chase state of a boss standing in a Factory.nav_room(), 128 px (in attack range) left of the
## player. Returns the transitions the chase asks for after its cooldown is over.
func _attack_requests_in_room(with_wall: bool) -> Array:
	var room: Node2D = auto_free(Factory.nav_room(Vector2i(8, 5)))
	add_child(room)
	room.global_position = Vector2(44000, 44000)
	if with_wall:
		Factory.nav_block(room, Vector2i(3, 0), Vector2i(3, 3))   # between the boss and the player
	var room_boss := _make_boss(stats)
	room.get_node("EnemiesSpawn").add_child(room_boss)
	room_boss.get_node("StateMachine").process_mode = Node.PROCESS_MODE_DISABLED
	room_boss.global_position = room.global_position + Factory.nav_cell(Vector2i(2, 2))
	player.global_position = room.global_position + Factory.nav_cell(Vector2i(4, 2))
	await wait_physics_frames(2)
	var chase: State = room_boss.get_node("StateMachine/Chase")
	var result := []
	chase.transition_requested.connect(func(state_name: StringName, _msg := {}) -> void: result.append(state_name))
	chase.enter()
	room_boss.target = player
	chase.physics_update(2.0)
	return result


func test_chase_attacks_a_player_in_plain_sight_inside_a_room() -> void:
	assert_array(await _attack_requests_in_room(false)).contains_exactly(&"Attack")


func test_chase_does_not_attack_a_player_behind_a_wall() -> void:
	assert_array(await _attack_requests_in_room(true)).is_empty()


# --- DirectionalSpinAttack ---------------------------------------------------------

func test_attack_faces_the_side_the_player_is_on(offset: Vector2, expected: String, test_parameters := [
	[Vector2(150, 40), "Right"],
	[Vector2(-150, 40), "Left"],
	[Vector2(30, -150), "Up"],
	[Vector2(30, 150), "Down"],
]) -> void:
	var attack := _attack_toward(offset)
	assert_str(attack.SUFFIXES[attack.dir]).is_equal(expected)
	assert_str(String(_sprite().animation)).is_equal("WindUp" + expected)
	assert_vector(_overlay().facing).is_equal(attack.DIRECTIONS[attack.dir])


func test_attack_without_a_target_faces_down() -> void:
	var attack := _state("Attack")
	attack.enter()
	assert_str(attack.SUFFIXES[attack.dir]).is_equal("Down")


func test_attack_starts_with_a_harmless_windup() -> void:
	boss.velocity = Vector2(40, 0)
	_sprite().flip_h = true
	_sprite().rotation = 1.0
	var attack := _attack_toward(Vector2(100, 0))
	assert_int(attack.phase).is_equal(attack.Phase.WINDUP)
	assert_vector(boss.velocity).is_equal(Vector2.ZERO)
	# Left and Right are separate animations, so the sprite is neither mirrored nor rotated.
	assert_bool(_sprite().flip_h).is_false()
	assert_float(_sprite().rotation).is_equal(0.0)
	assert_int(_overlay().mode).is_equal(AttackAreaDebug.Mode.WINDUP)
	attack.physics_update(0.125)
	assert_float(player.health).is_equal(PLAYER_HEALTH)
	assert_bool(_overlay().damage_active).is_false()


func test_windup_lasts_as_long_as_its_animation_then_the_attack_plays() -> void:
	var attack := _attack_toward(Vector2(100, 0))
	assert_float(attack.phase_length).is_equal(WINDUP_LENGTH)
	attack.physics_update(0.125)
	assert_int(attack.phase).is_equal(attack.Phase.WINDUP)
	attack.physics_update(0.125)
	assert_int(attack.phase).is_equal(attack.Phase.ATTACK)
	assert_str(String(_sprite().animation)).is_equal("SpinAttackRight")
	assert_float(attack.phase_length).is_equal(ATTACK_LENGTH)
	assert_int(_overlay().mode).is_equal(AttackAreaDebug.Mode.ATTACK)


func test_missing_animations_fall_back_to_the_stats_timings() -> void:
	var frames := _sprite().sprite_frames
	frames.remove_animation(&"WindUpRight")
	frames.remove_animation(&"SpinAttackRight")
	var attack := _attack_toward(Vector2(100, 0))
	assert_float(attack.phase_length).is_equal(stats.windup_time)
	attack.physics_update(stats.windup_time)
	assert_int(attack.phase).is_equal(attack.Phase.ATTACK)
	assert_float(attack.phase_length).is_equal(stats.attack_time)


func test_attack_hits_a_player_in_front_only_once() -> void:
	var attack := _attack_toward(Vector2(100, 0))
	_finish_attack(attack)
	assert_float(player.health).is_equal(PLAYER_HEALTH - stats.attack_damage)
	assert_bool(attack.hit_landed).is_true()


func test_attack_misses_a_player_out_of_reach() -> void:
	var attack := _attack_toward(Vector2(stats.attack_radius + 50.0, 0))
	_finish_attack(attack)
	assert_float(player.health).is_equal(PLAYER_HEALTH)
	assert_bool(attack.hit_landed).is_false()


func test_the_attack_direction_is_locked_when_the_windup_starts() -> void:
	var attack := _attack_toward(Vector2(100, 0))   # faces right
	player.global_position = boss.global_position + Vector2(-100, 0)   # steps behind the boss
	_finish_attack(attack)
	assert_float(player.health).is_equal(PLAYER_HEALTH)


func test_the_arc_decides_how_far_to_the_side_the_attack_reaches(arc: float, hit: bool, test_parameters := [
	[180.0, true],
	[90.0, false],
]) -> void:
	stats.attack_arc_degrees = arc
	var attack := _attack_toward(Vector2(100, 0))   # faces right
	player.global_position = boss.global_position + Vector2(60, 100)   # 59 degrees off to the side
	_finish_attack(attack)
	assert_float(player.health).is_equal(PLAYER_HEALTH - stats.attack_damage if hit else PLAYER_HEALTH)


func test_a_dashing_player_is_not_hit_and_the_hit_is_not_used_up() -> void:
	var attack := _attack_toward(Vector2(100, 0))
	attack.physics_update(WINDUP_LENGTH)
	player.invulnerable = true
	attack.physics_update(0.125)
	assert_float(player.health).is_equal(PLAYER_HEALTH)
	assert_bool(attack.hit_landed).is_false()
	player.invulnerable = false
	attack.physics_update(0.125)
	assert_float(player.health).is_equal(PLAYER_HEALTH - stats.attack_damage)


func test_only_the_damage_window_of_the_attack_hurts() -> void:
	stats.damage_start = 0.5
	var attack := _attack_toward(Vector2(100, 0))
	attack.physics_update(WINDUP_LENGTH)
	attack.physics_update(0.125)   # 25 % of the attack
	assert_float(player.health).is_equal(PLAYER_HEALTH)
	assert_bool(_overlay().damage_active).is_false()
	attack.physics_update(0.125)   # 50 %
	assert_float(player.health).is_equal(PLAYER_HEALTH - stats.attack_damage)


func test_a_player_who_steps_in_after_the_damage_window_is_safe() -> void:
	stats.damage_end = 0.25
	var attack := _attack_toward(Vector2(100, 0))   # faces right
	player.global_position = boss.global_position + Vector2(stats.attack_radius + 200.0, 0)
	attack.physics_update(WINDUP_LENGTH)
	attack.physics_update(0.125)   # 25 %: still dangerous, but the player is out of reach
	player.global_position = boss.global_position + Vector2(100, 0)
	attack.physics_update(0.125)   # 50 %: the window is over
	attack.physics_update(0.125)
	attack.physics_update(0.125)
	assert_float(player.health).is_equal(PLAYER_HEALTH)


func test_attack_ignores_a_target_that_cannot_take_damage() -> void:
	var dummy: Node2D = auto_free(Node2D.new())
	add_child(dummy)
	dummy.global_position = boss.global_position + Vector2(100, 0)
	boss.target = dummy
	var attack := _state("Attack")
	attack.enter()
	_finish_attack(attack)
	assert_bool(attack.hit_landed).is_false()


func test_attack_ends_in_a_recovery_and_returns_to_the_chase() -> void:
	var attack := _attack_toward(Vector2(100, 0))
	_finish_attack(attack)
	assert_int(attack.phase).is_equal(attack.Phase.RECOVER)
	assert_str(String(_sprite().animation)).is_equal("Idle")
	assert_int(_overlay().mode).is_equal(AttackAreaDebug.Mode.RECOVER)
	assert_bool(_overlay().damage_active).is_false()
	attack.physics_update(0.25)
	assert_array(requests).is_empty()
	attack.physics_update(0.25)
	assert_array(requests).contains_exactly(&"Chase")


func test_every_attack_can_hit_again() -> void:
	var attack := _attack_toward(Vector2(100, 0))
	_finish_attack(attack)
	attack.exit()
	attack.enter()
	attack.physics_update(WINDUP_LENGTH)
	assert_bool(attack.hit_landed).is_false()
	attack.physics_update(0.125)
	assert_float(player.health).is_equal(PLAYER_HEALTH - 2.0 * stats.attack_damage)


func test_leaving_the_attack_switches_the_overlay_off() -> void:
	var attack := _attack_toward(Vector2(100, 0))
	attack.physics_update(WINDUP_LENGTH)
	attack.physics_update(0.125)
	assert_bool(_overlay().damage_active).is_true()
	attack.exit()
	assert_int(_overlay().mode).is_equal(AttackAreaDebug.Mode.IDLE)
	assert_bool(_overlay().damage_active).is_false()


# --- AttackAreaDebug ---------------------------------------------------------------

func test_attack_area_overlay_is_created_once_per_boss() -> void:
	var first := AttackAreaDebug.get_for(boss, stats)
	var other_stats := Factory.directional_spin_boss_stats()
	var second := AttackAreaDebug.get_for(boss, other_stats)
	assert_object(second).is_same(first)
	assert_object(second.stats).is_same(other_stats)
	assert_str(String(first.name)).is_equal("AttackAreaDebug")
	assert_object(first.get_parent()).is_same(boss)
