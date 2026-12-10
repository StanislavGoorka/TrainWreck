class_name Portal
extends Interactable

@export var biome: String = ""                    # folder name of the biome this portal leads to. Empty = stay in the current biome.
@export var destination_label: String = ""        # shown in the prompt. Empty = the biome name.
@export var prompt_format: String = "Descend to {biome}"

var used := false

func _ready() -> void:
	prompt_text = _build_prompt()
	super()
	if biome != "" and not GameState.has_biome(biome):
		push_warning("Portal '%s' leads to biome '%s', which doesn't exist. Available: %s" % [name, biome, ", ".join(PackedStringArray(GameState.available_biomes))])

func _build_prompt() -> String:
	var label := destination_label if destination_label != "" else biome
	if label == "":
		return "Descend"
	return prompt_format.replace("{biome}", label)

func can_interact() -> bool:
	return not used and not GameState.floor_changing

func interact(_player: Player) -> void:
	used = true             # stops a second press during the fade
	refresh_prompt()
	GameState.advance_floor(biome)
