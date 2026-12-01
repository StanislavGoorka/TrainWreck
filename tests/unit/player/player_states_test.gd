extends "res://tests/helpers/tw_test_suite.gd"

const IdleState := preload("res://Placeholders/Scripts/State Machine/State/Character/Idle.gd")
const MoveState := preload("res://Placeholders/Scripts/State Machine/State/Character/Move.gd")
const DashState := preload("res://Placeholders/Scripts/State Machine/State/Character/Dash.gd")

var player: Player
var requests: Array = []


func before_test() -> void:
	super.before_test()
	requests = []
	player = auto_free(Factory.player(Factory.character_stats(10.0, 300.0, 300.0)))
	add_child(player)


func _state(script: GDScript) -> PlayerState:
	var state: PlayerState = auto_free(script.new())
	state.actor = player
	state.transition_requested.connect(func(state_name: StringName, msg := {}) -> void: requests.append([state_name, msg]))
	return state


func _requested_names() -> Array:
	return requests.map(func(r: Array) -> StringName: return r[0])


# --- Idle --------------------------------------------------------------------------

func test_idle_plays_the_idle_animations() -> void:
	_state(IdleState).enter()
	assert_str(String(player.get_node("Body").animation)).is_equal("Idle")
	assert_str(String(player.get_node("Head").animation)).is_equal("Idle")
	assert_bool(player.get_node("Body").is_playing()).is_true()


func test_idle_slides_to_a_stop_without_input() -> void:
	var idle := _state(IdleState)
	player.velocity = Vector2(300, 0)
	idle.physics_update(0.05)   # friction = 300 / 0.1 s = 3000 px/s^2 -> loses 150 px/s
	assert_float(player.velocity.x).is_equal_approx(150.0, 0.5)
	idle.physics_update(1.0)
	assert_vector(player.velocity).is_equal(Vector2.ZERO)
	assert_array(requests).is_empty()


func test_idle_switches_to_move_on_movement_input() -> void:
	var idle := _state(IdleState)
	Input.action_press("MoveRight")
	idle.physics_update(0.016)
	assert_array(_requested_names()).contains_exactly(&"Move")


func test_idle_dashes_in_the_last_move_direction() -> void:
	var idle := _state(IdleState)
	player.last_move_direction = Vector2.UP
	Input.action_press("Dash")
	idle.physics_update(0.016)
	assert_array(requests).is_equal([[&"Dash", {"direction": Vector2.UP}]])


func test_idle_does_not_dash_while_on_cooldown() -> void:
	var idle := _state(IdleState)
	player.dash_cooldown_remaining = 1.0
	Input.action_press("Dash")
	idle.physics_update(0.016)
	assert_array(_requested_names()).not_contains(&"Dash")


# --- Move --------------------------------------------------------------------------

func test_move_goes_idle_without_input() -> void:
	_state(MoveState).physics_update(0.016)
	assert_array(_requested_names()).contains_exactly(&"Idle")


func test_move_walks_at_character_speed() -> void:
	var move := _state(MoveState)
	Input.action_press("MoveRight")
	move.physics_update(0.016)
	assert_vector(player.velocity).is_equal_approx(Vector2(300, 0), Vector2.ONE * 0.01)
	assert_vector(player.last_move_direction).is_equal(Vector2.RIGHT)
	assert_str(String(player.get_node("Body").animation)).is_equal("NewRun")
	assert_str(String(player.get_node("Head").animation)).is_equal("NewRun")


func test_move_flips_the_body_when_walking_left() -> void:
	var move := _state(MoveState)
	Input.action_press("MoveLeft")
	move.physics_update(0.016)
	assert_bool(player.get_node("Body").flip_h).is_true()
	Input.action_release("MoveLeft")
	Input.action_press("MoveRight")
	move.physics_update(0.016)
	assert_bool(player.get_node("Body").flip_h).is_false()


func test_move_diagonal_input_is_normalized() -> void:
	var move := _state(MoveState)
	Input.action_press("MoveRight")
	Input.action_press("MoveDown")
	move.physics_update(0.016)
	assert_float(player.velocity.length()).is_equal_approx(300.0, 0.5)
	assert_float(player.last_move_direction.length()).is_equal_approx(1.0, 0.001)


func test_move_dashes_in_the_input_direction() -> void:
	var move := _state(MoveState)
	Input.action_press("MoveDown")
	Input.action_press("Dash")
	move.physics_update(0.016)
	assert_array(requests).is_equal([[&"Dash", {"direction": Vector2.DOWN}]])


# --- Dash --------------------------------------------------------------------------

func test_dash_makes_the_player_invulnerable_and_ghost_through_enemies() -> void:
	player.collision_layer = 2
	player.collision_mask = 1 | 4
	_state(DashState).enter({"direction": Vector2.RIGHT})
	assert_bool(player.invulnerable).is_true()
	assert_int(player.collision_layer).is_zero()
	assert_bool(player.get_collision_mask_value(DashState.ENEMY_LAYER)).is_false()
	assert_bool(player.get_collision_mask_value(1)).is_true()


func test_dash_plans_its_full_distance_in_open_space() -> void:
	var dash := _state(DashState)
	dash.enter({"direction": Vector2.RIGHT})
	assert_float(dash.distance).is_equal_approx(player.current_stats.dash_distance, 0.01)
	assert_float(dash.duration).is_equal_approx(dash.distance / DashState.DASH_SPEED, 0.0001)


func test_dash_starts_the_cooldown() -> void:
	_state(DashState).enter({"direction": Vector2.RIGHT})
	assert_bool(player.can_dash()).is_false()
	assert_float(player.dash_cooldown_remaining).is_equal(player.current_stats.dash_cooldown)


func test_dash_moves_at_the_fixed_dash_speed() -> void:
	var dash := _state(DashState)
	dash.enter({"direction": Vector2(0, -2)})
	dash.physics_update(0.01)
	assert_vector(player.velocity).is_equal_approx(Vector2(0, -DashState.DASH_SPEED), Vector2.ONE * 0.01)


func test_dash_without_direction_uses_the_last_move_direction() -> void:
	player.last_move_direction = Vector2.LEFT
	var dash := _state(DashState)
	dash.enter({})
	assert_vector(dash.dash_direction).is_equal(Vector2.LEFT)
	assert_bool(player.get_node("Body").flip_h).is_true()


func test_dash_trims_the_last_step_to_the_planned_distance() -> void:
	var dash := _state(DashState)
	dash.enter({"direction": Vector2.RIGHT})
	player.global_position = dash.dash_start + Vector2(dash.distance - 10.0, 0.0)
	dash.physics_update(0.125)
	assert_vector(player.velocity).is_equal_approx(Vector2(10.0 / 0.125, 0.0), Vector2.ONE * 0.01)


func test_dash_ends_in_idle_or_move_once_the_distance_is_covered(input_action: String, expected: StringName, test_parameters := [
	["", &"Idle"],
	["MoveUp", &"Move"],
]) -> void:
	var dash := _state(DashState)
	dash.enter({"direction": Vector2.RIGHT})
	if input_action != "":
		Input.action_press(input_action)
	dash.physics_update(0.01)
	assert_array(requests).is_empty()
	player.global_position = dash.dash_start + Vector2.RIGHT * dash.distance
	dash.physics_update(0.01)
	assert_array(_requested_names()).contains_exactly(expected)


func test_dash_is_cut_off_after_the_safety_time() -> void:
	var dash := _state(DashState)
	dash.enter({"direction": Vector2.RIGHT})
	dash.physics_update(dash.duration + DashState.SAFETY_TIME)
	assert_array(_requested_names()).contains_exactly(&"Idle")


func test_dash_animation_fits_the_dash_duration() -> void:
	var dash := _state(DashState)
	dash.enter({"direction": Vector2.RIGHT})
	for sprite_name in ["Body", "Head"]:
		var sprite: AnimatedSprite2D = player.get_node(sprite_name)
		var frames := sprite.sprite_frames
		var cycle := frames.get_frame_count(&"Dash") / frames.get_animation_speed(&"Dash")
		assert_str(String(sprite.animation)).is_equal("Dash")
		assert_float(sprite.speed_scale).is_equal_approx(cycle / dash.duration, 0.001)
	dash.exit()
	assert_float(player.get_node("Body").speed_scale).is_equal(1.0)
	assert_float(player.get_node("Head").speed_scale).is_equal(1.0)


# --- Dash: walls, holes and room edges ----------------------------------------------
# The room is a Factory.nav_room() far from the origin; 10 x 6 cells of 64 px. The test
# player's body is a circle of radius 12.

const DASH_ORIGIN := Vector2(20000, 20000)
const WALLS := 1
const HOLES := 32
const PLAYER_RADIUS := 12.0


func _dash_room(blocks := []) -> Node2D:
	var room: Node2D = auto_free(Factory.nav_room(Vector2i(10, 6)))
	add_child(room)
	room.global_position = DASH_ORIGIN
	for block: Array in blocks:
		Factory.nav_block(room, block[0], block[1], block[2])
	return room


## Puts the player at a room-local position and waits until physics queries see the blocks.
func _place_player(local_pos: Vector2) -> void:
	player.global_position = DASH_ORIGIN + local_pos
	player.collision_mask = 97   # walls, holes and objects, as character_1.tscn
	await wait_physics_frames(2)


func test_dash_stops_in_front_of_a_wall() -> void:
	_dash_room([[Vector2i(6, 0), Vector2i(6, 5), WALLS]])   # wall face at x = 384
	await _place_player(Vector2(160, 160))
	var dash := _state(DashState)
	dash.enter({"direction": Vector2.RIGHT})
	assert_float(dash.distance).is_equal_approx(384.0 - PLAYER_RADIUS - 160.0, 1.5)


func test_dash_blocked_right_away_does_not_happen_or_use_the_cooldown() -> void:
	_dash_room([[Vector2i(3, 0), Vector2i(3, 5), WALLS]])   # wall face at x = 192
	await _place_player(Vector2(192.0 - PLAYER_RADIUS - 3.0, 160))
	var dash := _state(DashState)
	dash.enter({"direction": Vector2.RIGHT})
	assert_float(dash.distance).is_zero()
	assert_bool(player.can_dash()).is_true()
	dash.physics_update(0.01)
	assert_array(_requested_names()).contains_exactly(&"Idle")


func test_dash_stays_inside_the_room() -> void:
	_dash_room()
	await _place_player(Vector2(544, 160))
	var dash := _state(DashState)
	dash.enter({"direction": Vector2.RIGHT})
	assert_float(dash.distance).is_equal_approx(640.0 - PLAYER_RADIUS - 544.0, 0.01)


func test_dash_crosses_a_hole_it_can_clear() -> void:
	_dash_room([[Vector2i(4, 0), Vector2i(4, 5), HOLES]])   # hole from x = 256 to 320
	await _place_player(Vector2(160, 160))
	var dash := _state(DashState)
	dash.enter({"direction": Vector2.RIGHT})
	assert_bool(dash.crossing).is_true()
	assert_float(dash.distance).is_equal_approx(player.current_stats.dash_distance, 0.01)
	assert_bool(player.get_collision_mask_value(DashState.GROUND_LAYER)).is_false()
	dash.exit()
	assert_int(player.collision_mask).is_equal(97)


func test_dash_stops_at_the_edge_of_a_hole_it_cannot_clear() -> void:
	_dash_room([[Vector2i(4, 0), Vector2i(9, 5), HOLES]])   # hole from x = 256 to the room edge
	await _place_player(Vector2(160, 160))
	var dash := _state(DashState)
	dash.enter({"direction": Vector2.RIGHT})
	assert_bool(dash.crossing).is_false()
	assert_float(dash.distance).is_equal_approx(256.0 - PLAYER_RADIUS - 160.0, 1.5)
	assert_bool(player.get_collision_mask_value(DashState.GROUND_LAYER)).is_true()


func test_dash_stopped_over_a_hole_returns_the_player_to_its_start() -> void:
	_dash_room([[Vector2i(4, 0), Vector2i(4, 5), HOLES]])
	await _place_player(Vector2(160, 160))
	var dash := _state(DashState)
	dash.enter({"direction": Vector2.RIGHT})
	player.global_position = DASH_ORIGIN + Vector2(288, 160)   # in the middle of the hole
	dash.exit()
	assert_vector(player.global_position).is_equal(DASH_ORIGIN + Vector2(160, 160))


func test_dash_that_lands_past_a_hole_keeps_its_position() -> void:
	_dash_room([[Vector2i(4, 0), Vector2i(4, 5), HOLES]])
	await _place_player(Vector2(160, 160))
	var dash := _state(DashState)
	dash.enter({"direction": Vector2.RIGHT})
	player.global_position = DASH_ORIGIN + Vector2(460, 160)
	dash.exit()
	assert_vector(player.global_position).is_equal(DASH_ORIGIN + Vector2(460, 160))


func test_dash_exit_restores_collision_and_caps_speed() -> void:
	player.collision_layer = 2
	player.collision_mask = 1 | 4
	var dash := _state(DashState)
	dash.enter({"direction": Vector2.RIGHT})
	dash.physics_update(0.01)
	dash.exit()
	assert_bool(player.invulnerable).is_false()
	assert_int(player.collision_layer).is_equal(2)
	assert_int(player.collision_mask).is_equal(1 | 4)
	assert_float(player.velocity.length()).is_less_equal(player.current_stats.speed + 0.01)


func test_player_state_exposes_the_actor_as_player() -> void:
	var state := _state(IdleState)
	assert_object(state.player).is_same(player)
