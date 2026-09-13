extends Node

const GAME_HOOK_EXTENSION := "res://YomiNeural/hooks/YomiNeuralGameHooks.gd"
const DEFAULT_CONFIG := {
	"ai": {
		"policy": "heuristic",
		"difficulty": "strong",
		"controlled_player": "p2",
		"weights": {
			"damage": 1.2,
			"risk": 1.1,
			"kill": 8.0,
			"meter": 0.15
		}
	},
	"debug": {"overlay": true, "telemetry": true, "simulation_probe": false, "log_level": "INFO"},
	"multiplayer": {
		"network_control_enabled": false,
		"experimental_private_matches_only": true
	}
}

var controller = null
var overlay = null
var config := {}


func _init(mod_loader = null) -> void:
	if mod_loader == null or not mod_loader.has_method("installScriptExtension"):
		printerr("YOMI Neural could not register GameHooks extension")
		return
	mod_loader.installScriptExtension(GAME_HOOK_EXTENSION)
	print("YOMI Neural registered native GameHooks extension")


func _ready() -> void:
	add_to_group("yomi_neural_runtime")
	config = _load_config()
	if not _validate_safety_config(config):
		printerr("YOMI Neural refused to start: unsafe multiplayer configuration")
		return
	if bool(config.get("debug", {}).get("overlay", true)):
		overlay = load(_base_dir() + "/ui/DebugOverlay.gd").new()
		add_child(overlay)
	controller = load(_base_dir() + "/controllers/AiController.gd").new()
	add_child(controller)
	controller.configure(config, overlay)
	if bool(config.get("debug", {}).get("simulation_probe", false)):
		print("YOMI Neural simulation probe is disabled in the hook-runtime build")
	print("YOMI Neural 0.0.3 loaded; native GameHooks runtime active; network control disabled")


func yomi_neural_game_started(game_node, match_data: Dictionary) -> void:
	if controller != null and is_instance_valid(controller):
		controller.on_game_started(game_node, match_data)


func yomi_neural_player_actionable(game_node, player) -> void:
	if controller != null and is_instance_valid(controller):
		controller.on_player_actionable(game_node, player)


func yomi_neural_player_acted(game_node, player, action, data, extra) -> void:
	if controller != null and is_instance_valid(controller):
		controller.on_player_acted(game_node, player, action, data, extra)


func yomi_neural_game_ended(game_node, winner) -> void:
	if controller != null and is_instance_valid(controller):
		controller.on_game_ended(game_node, winner)


func _load_config() -> Dictionary:
	var path = "user://yomi_neural/config.json"
	var file = File.new()
	if not file.file_exists(path):
		return DEFAULT_CONFIG.duplicate(true)
	if file.open(path, File.READ) != OK:
		return DEFAULT_CONFIG.duplicate(true)
	var parsed = parse_json(file.get_as_text())
	file.close()
	return parsed if parsed is Dictionary else DEFAULT_CONFIG.duplicate(true)


func _validate_safety_config(value: Dictionary) -> bool:
	var multiplayer = value.get("multiplayer", {})
	return (
		multiplayer.get("network_control_enabled", false) == false
		and multiplayer.get("experimental_private_matches_only", true) == true
	)


func _base_dir() -> String:
	return get_script().resource_path.get_base_dir()
