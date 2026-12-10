extends Node

signal meta_currency_changed(amount: int)

const SAVE_PATH := "user://save.json"
const MENU_SCENE := "res://Test/Scenes/UIScenes/UIFullScenes/main_menu.tscn"
const CREDITS_SCENE := "res://Test/Scenes/UIScenes/UIFullScenes/credits.tscn"
const HUB_SCENE := "res://Test/Scenes/Hub/hub.tscn"
const RUN_SCENE := "res://Test/Scenes/game.tscn"
const CHARACTER_FOLDER := "res://Test/Scripts/Character/"
const DEFAULT_CHARACTER_ID := "slinger"
const DEATH_SCREEN_TIME := 1.5

var characters: Dictionary = {}                 # id -> CharacterDefinition
var selected_character: CharacterDefinition
var selected_id: String = ""
var unlocked_characters: Array[String] = []
var meta_currency: int = 0
var unlocks: Dictionary = {}                    # generic flags for future unlocks
var lifetime_stats: Dictionary = {"runs": 0, "wins": 0, "deaths": 0, "abandoned": 0}
var dialogue_progress: Dictionary = {}   # speaker id -> number of lines already said

var game_over: bool = false
var run_active: bool = false
var last_run: Dictionary = {}                   # summary of the run that just ended
var current_biome: String = ""                # the biome of the floor being played
var available_biomes: Array[String] = []      # filled by rooms.gd from the folders
var floor_changing: bool = false              # true from the portal press until the new floor is ready


signal floor_changed(floor_number: int)

const MIN_FLOOR_ROOMS := 5     # start, special, boss, end, and at least one more
const FLOOR_NAMES: Array[String] = []   # optional, e.g. ["Depot", "Cargo Car"]. Empty = "Floor N"

var current_floor: int = 1
var total_floors: int = 0      # set by rooms.gd when it builds the run, 0 = unknown

var run_time: float = 0.0
var floor_time: float = 0.0
var floor_times: Array[float] = []
var clock_paused: bool = false

signal time_expired

var time_limit: float = 0.0     # 0 = no limit (the hub, test scenes)
var time_left: float = 0.0
var ending_reached: bool = false

func _ready() -> void:
	_load_characters()
	load_game()
	_ensure_defaults()

func _load_characters() -> void:
	for path in ResourceFolder.list(CHARACTER_FOLDER, "tres"):
		var def := load(path) as CharacterDefinition
		if def:
			characters[def.id] = def

# --- Progression ---------------------------------------------------------

func is_unlocked(id: String) -> bool:
	return unlocked_characters.has(id)

func unlock_character(id: String) -> bool:
	var def: CharacterDefinition = characters.get(id)
	if not def or is_unlocked(id) or meta_currency < def.unlock_cost:
		return false
	meta_currency -= def.unlock_cost
	unlocked_characters.append(id)
	meta_currency_changed.emit(meta_currency)
	save_game()
	return true

func select_character(id: String) -> void:
	if not characters.has(id) or not is_unlocked(id):
		return
	selected_id = id
	selected_character = characters[id]
	save_game()

func add_meta_currency(amount: int) -> void:
	meta_currency += amount
	meta_currency_changed.emit(meta_currency)

# --- Scene flow ----------------------------------------------------------

func go_to_hub() -> void:
	game_over = false
	run_active = false
	SceneLoader.change_scene(HUB_SCENE)

func start_run() -> void:
	current_biome = ""
	floor_changing = false
	if SceneLoader.busy:
		return
	game_over = false
	run_active = true
	current_floor = 1
	run_time = 0.0
	floor_time = 0.0
	floor_times.clear()
	clock_paused = false
	lifetime_stats["runs"] += 1
	save_game()
	SceneLoader.change_scene(RUN_SCENE)

# biome: the folder name to use for the next floor. Empty keeps the current biome.
func advance_floor(biome: String = "") -> void:
	if is_final_floor():
		end_run(true)
		return
	if floor_changing:
		return   # a second portal pressed during the fade
	floor_changing = true
	floor_times.append(floor_time)
	floor_time = 0.0
	current_floor += 1
	if biome != "":
		current_biome = biome   # rooms.gd resolves it and falls back safely if it doesn't exist
	floor_changed.emit(current_floor)

func has_biome(biome_name: String) -> bool:
	for b in available_biomes:
		if b.to_lower() == biome_name.to_lower():
			return true
	return false

func end_run(won: bool, abandoned: bool = false, reason: String = "") -> void:
	if not run_active:
		return   # also stops repeated death signals from firing this twice
	run_active = false

	floor_times.append(floor_time)   # the floor the run ended on

	var player := get_tree().get_first_node_in_group("Players") as Player
	var earned: int = player.currency if player else 0
	add_meta_currency(earned)

	var result_key := "wins" if won else ("abandoned" if abandoned else "deaths")
	lifetime_stats[result_key] += 1
	last_run = {
		"won": won,
		"abandoned": abandoned,
		"coins": earned,
		"items": player.inventory.size() if player else 0,
		"run_time": run_time,
		"floor_times": floor_times.duplicate(),
		"reason": reason,
	}
	save_game()

	if abandoned:
		go_to_hub()
		return

	game_over = true
	get_tree().paused = true
	if won:
		var victory := VictoryScreen.new()
		victory.setup(last_run)
		get_tree().root.add_child(victory)
	else:
		var screen := GameOverScreen.new()
		screen.setup(false, last_run)
		get_tree().root.add_child(screen)

func _process(delta: float) -> void:
	if not run_active or game_over or clock_paused:
		return
	run_time += delta
	floor_time += delta
	if time_limit > 0.0 and not ending_reached:
		time_left = maxf(time_left - delta, 0.0)
		if time_left <= 0.0:
			time_expired.emit()
			end_run(false, false, "time")

func start_floor_timer(seconds: float) -> void:
	time_limit = seconds
	time_left = seconds
	ending_reached = false

func reach_ending() -> void:
	ending_reached = true   # the clock stops counting down. It resets on the next floor.

func is_final_floor() -> bool:
	return total_floors > 0 and current_floor >= total_floors

func floor_title(n: int) -> String:
	var title := "Floor %d" % n
	if n - 1 < FLOOR_NAMES.size() and FLOOR_NAMES[n - 1] != "":
		title += ": " + FLOOR_NAMES[n - 1]
	return title

func format_time(seconds: float) -> String:
	var hours := floori(seconds / 3600.0)
	var minutes := floori(fmod(seconds, 3600.0) / 60.0)
	var secs := floori(fmod(seconds, 60.0))
	if hours > 0:
		return "%d:%02d:%02d" % [hours, minutes, secs]
	return "%02d:%02d" % [minutes, secs]


func go_to_menu() -> void:
	game_over = false
	run_active = false
	SceneLoader.change_scene(MENU_SCENE)
	
func go_to_credits() -> void:
	SceneLoader.change_scene(CREDITS_SCENE)

# --- Save / load ---------------------------------------------------------

func save_game() -> void:
	var data := {
		"version": 1,
		"meta_currency": meta_currency,
		"selected_id": selected_id,
		"unlocked_characters": unlocked_characters,
		"unlocks": unlocks,
		"lifetime_stats": lifetime_stats,
		"dialogue_progress": dialogue_progress,
	}
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(data, "\t"))

func load_game() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if not file:
		return
	var parsed = JSON.parse_string(file.get_as_text())
	if not parsed is Dictionary:
		return
	meta_currency = int(parsed.get("meta_currency", 0))
	selected_id = str(parsed.get("selected_id", ""))
	unlocked_characters.clear()
	for id in parsed.get("unlocked_characters", []):
		unlocked_characters.append(str(id))
	unlocks = parsed.get("unlocks", {})
	lifetime_stats.merge(parsed.get("lifetime_stats", {}), true)
	dialogue_progress = parsed.get("dialogue_progress", {})

# Wipes all saved progress and returns to a fresh save. Settings (audio, fullscreen) are kept.
func reset_save() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	meta_currency = 0
	unlocks = {}
	dialogue_progress = {}
	lifetime_stats = {"runs": 0, "wins": 0, "deaths": 0, "abandoned": 0}
	unlocked_characters.clear()
	selected_id = ""
	last_run = {}
	_ensure_defaults()
	meta_currency_changed.emit(meta_currency)
	print("🗑️ Save reset.")

# The default character is always available, and a valid one is always selected.
func _ensure_defaults() -> void:
	for def in characters.values():
		if def.unlocked_by_default and not unlocked_characters.has(def.id):
			unlocked_characters.append(def.id)
	if characters.has(DEFAULT_CHARACTER_ID) and not unlocked_characters.has(DEFAULT_CHARACTER_ID):
		unlocked_characters.append(DEFAULT_CHARACTER_ID)
	if not characters.has(selected_id) or not is_unlocked(selected_id):
		selected_id = DEFAULT_CHARACTER_ID if characters.has(DEFAULT_CHARACTER_ID) else ""
	selected_character = characters.get(selected_id)

# Editor-only shortcut: F9 resets the save while testing. It doesn't exist in exported builds.
func _unhandled_input(event: InputEvent) -> void:
	if OS.has_feature("editor") and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F9:
		reset_save()
