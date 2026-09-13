extends Node

var config := {}
var overlay = null
var safety_gate = null
var state_extractor = null
var simulation_adapter = null
var telemetry = null
var finished := false


func configure(next_config: Dictionary, debug_overlay) -> void:
	config = next_config
	overlay = debug_overlay
	if not bool(config.get("debug", {}).get("simulation_probe", true)):
		finished = true
		set_process(false)
		return
	safety_gate = load(_base_dir() + "/../core/SafetyGate.gd").new()
	state_extractor = load(_base_dir() + "/../core/StateExtractor.gd").new()
	simulation_adapter = load(_base_dir() + "/../core/NativeSimulationAdapter.gd").new()
	simulation_adapter.configure(self, state_extractor)
	telemetry = load(_base_dir() + "/../telemetry/Telemetry.gd").new()
	telemetry.configure(config.get("debug", {}))
	set_process(true)


func _process(_delta: float) -> void:
	if finished:
		return
	var current_game = _current_game()
	if current_game == null:
		return
	var gate = safety_gate.evaluate(get_tree())
	if not bool(gate.get("allowed", false)):
		_finish({
			"supported": false,
			"reason": gate.get("reason", "safety gate"),
			"checks": [],
		})
		return
	var probe = simulation_adapter.capability(current_game)
	if (
		not bool(probe.get("supported", false))
		and str(probe.get("reason", "")) == "source game not started"
	):
		return
	_finish(probe)


func _finish(probe: Dictionary) -> void:
	finished = true
	set_process(false)
	if overlay != null and is_instance_valid(overlay) and overlay.has_method("set_simulation_capability"):
		overlay.set_simulation_capability(probe)
	if telemetry != null:
		telemetry.emit({
			"type": "simulation_capability",
			"timestamp": OS.get_unix_time(),
			"supported": probe.get("supported", false),
			"reason": probe.get("reason", ""),
			"checks": probe.get("checks", []),
		})
	print("YOMI Neural ghost simulation probe: %s" % probe)


func _current_game():
	if typeof(Global) == TYPE_NIL:
		return null
	var candidate = Global.current_game
	return candidate if is_instance_valid(candidate) else null


func _has_current_game() -> bool:
	return _current_game() != null


func _base_dir() -> String:
	return get_script().resource_path.get_base_dir()
