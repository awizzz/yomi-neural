extends Node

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
var simulation_probe = null
var overlay = null
var config := {}


func _init(_mod_loader = null) -> void:
	pass


func _ready() -> void:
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
		simulation_probe = load(_base_dir() + "/controllers/SimulationProbe.gd").new()
		add_child(simulation_probe)
		simulation_probe.configure(config, overlay)
	print("YOMI Neural 0.0.2 loaded; network control is disabled")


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
