extends Node

const GAME_HOOK_EXTENSION := "res://YomiNeural/hooks/YomiNeuralGameHooks.gd"
const CONFIG_SCHEMA := 2
const DEFAULT_CONFIG := {
	"schema": CONFIG_SCHEMA,
	"ai": {
		"policy": "search",
		"difficulty": "strong",
		"playstyle": "balanced",
		"controlled_player": "p1",
		"weights": {
			"damage": 1.2,
			"risk": 1.1,
			"kill": 8.0,
			"meter": 0.15,
			"distance": 0.15
		}
	},
	"debug": {"overlay": true, "telemetry": true, "log_level": "INFO"},
	"multiplayer": {
		"network_control_enabled": false,
		"experimental_private_matches_only": true
	}
}

var controller = null
var overlay = null
var config_panel = null
var config := {}
var _last_game_node = null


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
	overlay = load(_base_dir() + "/ui/DebugOverlay.gd").new()
	add_child(overlay)
	if overlay.has_method("set_overlay_enabled"):
		overlay.set_overlay_enabled(bool(config.get("debug", {}).get("overlay", true)))
	controller = load(_base_dir() + "/controllers/AiController.gd").new()
	add_child(controller)
	controller.configure(config, overlay)
	config_panel = load(_base_dir() + "/ui/ConfigPanel.gd").new()
	add_child(config_panel)
	config_panel.connect("start_requested", self, "_on_start_requested")
	config_panel.connect("pause_requested", self, "_on_pause_requested")
	config_panel.connect("override_requested", self, "_on_override_requested")
	print("YOMI Neural 0.0.16 loaded; native GameHooks runtime active; network control disabled")


func yomi_neural_game_started(game_node, match_data: Dictionary) -> void:
	if controller == null or not is_instance_valid(controller):
		return
	_last_game_node = game_node
	if config_panel != null and is_instance_valid(config_panel):
		controller.safety_gate.override_this_match = false
		config_panel.locked = not controller.may_play(game_node)
		if config_panel.locked:
			config_panel.hide_panel()
			controller.set_ai_enabled(false)
			controller.on_game_started(game_node, match_data)
			return
	# Replays and undos rebuild the match too. The AI carries on after an undo,
	# and nobody needs the setup panel on top of a replay.
	if _is_playback(match_data):
		return
	controller.set_ai_enabled(false)
	controller.on_game_started(game_node, match_data)
	if config_panel != null and is_instance_valid(config_panel):
		config_panel.show_for_match(config)


func _is_playback(match_data: Dictionary) -> bool:
	if match_data.has("replay"):
		return true
	var replays = get_node_or_null("/root/ReplayManager")
	return replays != null and bool(replays.playback)


func yomi_neural_player_actionable(game_node, player) -> void:
	if controller != null and is_instance_valid(controller):
		controller.on_player_actionable(game_node, player)


func yomi_neural_player_acted(game_node, player, action, data, extra) -> void:
	if controller != null and is_instance_valid(controller):
		controller.on_player_acted(game_node, player, action, data, extra)


func yomi_neural_game_ended(game_node, winner) -> void:
	if controller != null and is_instance_valid(controller):
		controller.on_game_ended(game_node, winner)
	if config_panel != null and is_instance_valid(config_panel):
		config_panel.hide_panel()


func _on_start_requested(settings: Dictionary) -> void:
	if controller == null or not is_instance_valid(controller):
		return
	var next_settings = settings.duplicate(true)
	var overlay_enabled = bool(next_settings.get("overlay", true))
	next_settings.erase("overlay")
	var ai_config = config.get("ai", {})
	if not (ai_config is Dictionary):
		ai_config = {}
	for key in next_settings.keys():
		ai_config[key] = next_settings[key]
	config["ai"] = ai_config
	var debug_config = config.get("debug", {})
	if not (debug_config is Dictionary):
		debug_config = {}
	debug_config["overlay"] = overlay_enabled
	config["debug"] = debug_config
	if overlay != null and is_instance_valid(overlay) and overlay.has_method("set_overlay_enabled"):
		overlay.set_overlay_enabled(overlay_enabled)
	controller.apply_runtime_settings(next_settings)
	_save_config()
	controller.set_ai_enabled(true)
	controller.resume_current_turn()


func _on_override_requested() -> void:
	if controller == null or not is_instance_valid(controller):
		return
	controller.safety_gate.override_this_match = true
	# Re-attach to the match that was refused.
	var g = _last_game_node if is_instance_valid(_last_game_node) else null
	if g != null:
		controller.on_game_started(g, {})
		if config_panel != null and is_instance_valid(config_panel):
			config_panel.show_for_match(config)


func _on_pause_requested() -> void:
	if controller != null and is_instance_valid(controller):
		controller.set_ai_enabled(false)


func _load_config() -> Dictionary:
	var path = "user://yomi_neural/config.json"
	var file = File.new()
	if not file.file_exists(path):
		return DEFAULT_CONFIG.duplicate(true)
	if file.open(path, File.READ) != OK:
		return DEFAULT_CONFIG.duplicate(true)
	var parsed = parse_json(file.get_as_text())
	file.close()
	if not (parsed is Dictionary):
		return DEFAULT_CONFIG.duplicate(true)
	return _merge_defaults(_upgrade_config(parsed), DEFAULT_CONFIG)


# Configs saved before the simulation engine existed all name the old policy.
func _upgrade_config(saved: Dictionary) -> Dictionary:
	if int(saved.get("schema", 1)) < CONFIG_SCHEMA:
		saved["schema"] = CONFIG_SCHEMA
		if saved.get("ai", null) is Dictionary:
			saved["ai"]["policy"] = DEFAULT_CONFIG["ai"]["policy"]
	return saved


func _save_config() -> void:
	var directory = Directory.new()
	var directory_error = directory.make_dir_recursive("user://yomi_neural")
	if directory_error != OK and directory_error != ERR_ALREADY_EXISTS:
		printerr("YOMI Neural config directory creation failed: %s" % directory_error)
		return
	var file = File.new()
	var error = file.open("user://yomi_neural/config.json", File.WRITE)
	if error != OK:
		printerr("YOMI Neural config save failed: %s" % error)
		return
	file.store_string(to_json(config))
	file.close()


func _merge_defaults(value: Dictionary, defaults: Dictionary) -> Dictionary:
	var merged = defaults.duplicate(true)
	for key in value.keys():
		if value[key] is Dictionary and merged.get(key, null) is Dictionary:
			merged[key] = _merge_defaults(value[key], merged[key])
		else:
			merged[key] = value[key]
	return merged


func _validate_safety_config(value: Dictionary) -> bool:
	var multiplayer = value.get("multiplayer", {})
	return (
		multiplayer.get("network_control_enabled", false) == false
		and multiplayer.get("experimental_private_matches_only", true) == true
	)


func _base_dir() -> String:
	return get_script().resource_path.get_base_dir()
