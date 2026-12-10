extends Node2D

@onready var player: CharacterBody2D = get_node_or_null("/root/Game/Character1")

# One primary folder per room kind. Each contains one subfolder per biome.
const ROOM_FOLDERS := {
	"start": "res://Test/Scenes/Rooms/StartingRooms/",
	"intermediate": "res://Test/Scenes/Rooms/IntermediateRooms/",
	"end": "res://Test/Scenes/Rooms/EndingRooms/",
	"special": "res://Test/Scenes/Rooms/SpecialRooms/",
	"boss": "res://Test/Scenes/Rooms/BossRooms/",
}
const REQUIRED_KINDS: Array[String] = ["start", "intermediate", "end"]

@export var num_levels: int = 10             # rooms on FLOOR 1. Every later floor has one room less.
@export var floor_time_limit: float = 300.0  # seconds per floor
@export var first_floor_biome: String = ""   # folder name for floor 1. Empty = random.

var biomes := {}                # biome name -> {kind -> Array of PackedScene}
var generation_seed: int = 0

var current_rooms: Array[Node2D] = []
var transitioning := false
var fade_layer: CanvasLayer
var fade_rect: ColorRect

func _ready() -> void:
	if player == null:
		push_error("❌ Could not find the Player node! Make sure Character1 exists under /root/Game/")
		return

	_discover_biomes()
	if biomes.is_empty():
		push_error("❌ No usable biome found. Each biome needs Start, Intermediate and Ending rooms in subfolders of the room folders.")
		return

	var first_biome := first_floor_biome if GameState.current_biome == "" else GameState.current_biome
	var first_floor: int = maxi(num_levels, GameState.MIN_FLOOR_ROOMS)
	GameState.total_floors = first_floor - GameState.MIN_FLOOR_ROOMS + 1

	# One seed per run. Floors continue the same random sequence.
	generation_seed = randi()
	seed(generation_seed)
	print("🔁 Generation Seed:", generation_seed)

	_build_fade()
	GameState.floor_changed.connect(_on_floor_changed)

	var biome := _choose_biome(first_biome)
	GameState.current_biome = biome
	_spawn_floor(GameState.current_floor, biome)

# --- Biomes --------------------------------------------------------------

func _discover_biomes() -> void:
	biomes.clear()
	for kind in ROOM_FOLDERS:
		var folder: String = ROOM_FOLDERS[kind]
		var dir := DirAccess.open(folder)
		if dir == null:
			push_warning("⚠️ Missing folder: " + folder)
			continue
		if not ResourceFolder.list(folder, "tscn").is_empty():
			push_warning("⚠️ %s has rooms outside a biome folder. They are ignored." % folder)
		for biome_name in dir.get_directories():
			if biome_name.begins_with("."):
				continue
			if not biomes.has(biome_name):
				biomes[biome_name] = {}
			var scenes: Array = []
			for path in ResourceFolder.list(folder.path_join(biome_name), "tscn"):
				var scene = load(path)
				if scene:
					scenes.append(scene)
				else:
					push_warning("⚠️ Failed to load room scene: " + path)
			biomes[biome_name][kind] = scenes

	# A biome that can't build a floor is dropped, with the reason.
	for biome_name in biomes.keys():
		var pool: Dictionary = biomes[biome_name]
		var missing: Array[String] = []
		for kind in REQUIRED_KINDS:
			if not _has(pool, kind):
				missing.append(kind)
		if not missing.is_empty():
			push_warning("⚠️ Biome '%s' is skipped: no rooms for %s." % [biome_name, ", ".join(PackedStringArray(missing))])
			biomes.erase(biome_name)
			continue
		for optional_kind in ["special", "boss"]:
			if not _has(pool, optional_kind):
				push_warning("⚠️ Biome '%s' has no %s rooms, so its floors are built without them." % [biome_name, optional_kind])
		print("🌍 Biome '%s' loaded: %s" % [biome_name, _summary(pool)])

	GameState.available_biomes.clear()
	for biome_name in biomes.keys():
		GameState.available_biomes.append(biome_name)

func _summary(pool: Dictionary) -> String:
	var parts: Array[String] = []
	for kind in ROOM_FOLDERS:
		parts.append("%s %d" % [kind, (pool.get(kind, []) as Array).size()])
	return ", ".join(PackedStringArray(parts))

# The folder name that matches the wanted one (ignoring case), or "" if there is none.
func _resolve_biome(wanted: String) -> String:
	for biome_name in biomes.keys():
		if String(biome_name).to_lower() == wanted.to_lower():
			return biome_name
	return ""

func _choose_biome(wanted: String) -> String:
	var resolved := _resolve_biome(wanted)
	if resolved != "":
		return resolved
	if wanted != "":
		push_warning("⚠️ Biome '%s' not found. Available: %s. Using a random one." % [wanted, ", ".join(PackedStringArray(biomes.keys()))])
	var names := biomes.keys()
	return names[randi() % names.size()]

func _has(pool: Dictionary, kind: String) -> bool:
	return not (pool.get(kind, []) as Array).is_empty()

func _pick(pool: Dictionary, kind: String) -> PackedScene:
	var list: Array = pool.get(kind, [])
	return list[randi() % list.size()]

# --- Floors --------------------------------------------------------------

func _floor_room_count(floor_number: int) -> int:
	var first_floor: int = maxi(num_levels, GameState.MIN_FLOOR_ROOMS)
	return maxi(first_floor - (floor_number - 1), GameState.MIN_FLOOR_ROOMS)

func _spawn_floor(floor_number: int, biome: String) -> void:
	var pool: Dictionary = biomes[biome]
	var count: int = _floor_room_count(floor_number)
	var boss_index: int = count - 2
	print("🚂 Floor %d (%s): %d rooms" % [floor_number, biome, count])
	GameState.start_floor_timer(floor_time_limit)

	# One slot for the special room: anywhere except the start, the boss and the end.
	var special_index := -1
	if _has(pool, "special"):
		var valid_indices: Array[int] = []
		for i in range(1, count - 1):
			if i != boss_index:
				valid_indices.append(i)
		if not valid_indices.is_empty():
			special_index = valid_indices[randi() % valid_indices.size()]

	var previous_right_door_global := global_position
	for i in range(count):
		var room_scene: PackedScene
		if i == 0:
			room_scene = _pick(pool, "start")
		elif i == count - 1:
			room_scene = _pick(pool, "end")
		elif i == boss_index and _has(pool, "boss"):
			room_scene = _pick(pool, "boss")
		elif i == special_index:
			room_scene = _pick(pool, "special")
		else:
			room_scene = _pick(pool, "intermediate")

		var room: Node2D = room_scene.instantiate()
		if i == count - 1:
			room.set("is_ending_room", true)
		add_child(room)

		var left_door = room.get_node_or_null("Connector/Left")
		if left_door == null:
			push_error("❌ Room #" + str(i) + " (" + room.name + ") is missing Connector/Left.")
			room.queue_free()
			continue

		var left_door_local_offset = left_door.global_position - room.global_position
		room.global_position = previous_right_door_global - left_door_local_offset
		current_rooms.append(room)

		var right_door = room.get_node_or_null("Connector/Right")
		if right_door:
			previous_right_door_global = right_door.global_position
		else:
			push_warning("⚠️ Room #" + str(i) + " missing Connector/Right, using fallback offset.")
			previous_right_door_global += Vector2(256, 0)

		if i == 0:
			var spawn_pos = room.get_node_or_null("PlayerSpawnPos")
			if spawn_pos:
				_place_player(spawn_pos.global_position)
			else:
				push_error("❌ Start room missing PlayerSpawnPos")

func _place_player(pos: Vector2) -> void:
	player.global_position = pos
	player.velocity = Vector2.ZERO
	var cam := player.get_node_or_null("Camera2D") as Camera2D
	if cam:
		cam.reset_smoothing()

func _clear_rooms() -> void:
	for room in current_rooms:
		if is_instance_valid(room):
			remove_child(room)   # out of the tree at once, so old rooms never overlap the new ones
			room.queue_free()
	current_rooms.clear()

func _on_floor_changed(floor_number: int) -> void:
	if transitioning:
		return
	transitioning = true
	GameState.clock_paused = true   # the fade is not counted in the floor time
	player.process_mode = Node.PROCESS_MODE_DISABLED
	await _fade(1.0, 0.5)

	_clear_rooms()
	var biome := _choose_biome(GameState.current_biome)
	GameState.current_biome = biome
	_spawn_floor(floor_number, biome)
	await get_tree().process_frame

	player.process_mode = Node.PROCESS_MODE_INHERIT
	await _fade(0.0, 0.5)
	GameState.clock_paused = false
	GameState.floor_changing = false
	transitioning = false

# --- Fade ----------------------------------------------------------------

func _build_fade() -> void:
	fade_layer = CanvasLayer.new()
	fade_layer.layer = 90   # above the HUD, below the game over screen
	fade_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	fade_rect = ColorRect.new()
	fade_rect.color = Color.BLACK
	fade_rect.modulate.a = 0.0
	fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade_layer.add_child(fade_rect)
	add_child(fade_layer)
	fade_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _fade(to_alpha: float, time: float) -> void:
	var tween := create_tween()
	tween.tween_property(fade_rect, "modulate:a", to_alpha, time)
	await tween.finished

# --- Debug reset ---------------------------------------------------------

func _process(_delta: float) -> void:
	if Input.is_action_just_pressed("Reset"):
		restart_game()

func restart_game() -> void:
	print("🔄 Restarting game...")
	GameState.current_floor = 1
	GameState.current_biome = ""
	get_tree().reload_current_scene()
