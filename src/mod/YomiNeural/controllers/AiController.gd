extends Node

signal status_changed(snapshot)

var config := {}
var controlled_player := "p2"
var game = null
var attached := false
var safety_gate = null
var state_extractor = null
var action_enumerator = null
var action_applier = null
var policy = null
var opponent_model = null
var telemetry = null
var overlay = null
var last_status := {}
var last_decision_signature := {}


func configure(next_config: Dictionary, debug_overlay) -> void:
	config = next_config
	overlay = debug_overlay
	controlled_player = str(config.get("ai", {}).get("controlled_player", "p2"))
	safety_gate = load(_base_dir() + "/../core/SafetyGate.gd").new()
	state_extractor = load(_base_dir() + "/../core/StateExtractor.gd").new()
	action_enumerator = load(_base_dir() + "/../core/ActionEnumerator.gd").new()
	action_applier = load(_base_dir() + "/../core/ActionApplier.gd").new()
	var policy_name = str(config.get("ai", {}).get("policy", "heuristic"))
	var policy_path = "/../ai/RandomPolicy.gd" if policy_name == "random" else "/../ai/HeuristicPolicy.gd"
	policy = load(_base_dir() + policy_path).new()
	policy.configure(config.get("ai", {}))
	opponent_model = load(_base_dir() + "/../ai/OpponentModel.gd").new()
	telemetry = load(_base_dir() + "/../telemetry/Telemetry.gd").new()
	telemetry.configure(config.get("debug", {}))
	set_process(true)


func _process(_delta: float) -> void:
	if attached:
		return
	if not _has_current_game():
		_publish({"state": "waiting_for_game"})
		return
	var gate = safety_gate.evaluate(get_tree())
	if not bool(gate.get("allowed", false)):
		_publish({"state": "blocked", "reason": gate.get("reason", "safety gate")})
		return
	_attach(Global.current_game)


func _attach(next_game) -> void:
	game = next_game
	if game == null:
		return
	if game.has_signal("player_actionable"):
		game.connect("player_actionable", self, "_on_player_actionable")
	else:
		_publish({"state": "incompatible", "reason": "player_actionable signal missing"})
		return
	attached = true
	_publish({"state": "attached", "reason": "offline/local safety gate passed"})
	call_deferred("_on_player_actionable")


func _on_player_actionable() -> void:
	if game == null or not attached:
		return
	var gate = safety_gate.evaluate(get_tree())
	if not bool(gate.get("allowed", false)):
		attached = false
		_publish({"state": "blocked", "reason": gate.get("reason", "safety gate")})
		return
	for player_id in _controlled_players():
		_decide_for_player(player_id)


func _decide_for_player(player_id: String) -> void:
	var fighter = game.p1 if player_id == "p1" else game.p2
	if not _fighter_actionable(fighter):
		return
	var buttons = action_enumerator.find_for_player(get_tree(), player_id)
	var actions = action_enumerator.enumerate(buttons, fighter)
	if actions.empty():
		_publish({"state": "no_actions", "reason": "no enabled action buttons found", "player": player_id})
		return
	var state = state_extractor.build(game, fighter)
	var signature = "%s:%s:%s:%s" % [
		player_id,
		str(state.get("tick", 0)),
		str(state.get("frame", 0)),
		str(state.get("self", {}).get("current_state", "")),
	]
	if str(last_decision_signature.get(player_id, "")) == signature:
		return
	last_decision_signature[player_id] = signature
	var selected = policy.choose(state, actions)
	if selected.empty():
		return
	var result = action_applier.apply(selected, fighter)
	var event = {
		"timestamp": OS.get_unix_time(),
		"tick": state.get("tick", 0),
		"player": player_id,
		"selected": selected.get("name", ""),
		"candidates": selected.get("candidates", []),
		"applied": result.get("applied", false),
		"apply_path": result.get("path", ""),
	}
	telemetry.emit(event)
	_publish({
		"state": "decision_applied" if result.get("applied", false) else "apply_failed",
		"player": player_id,
		"selected": selected.get("name", ""),
		"candidates": selected.get("candidates", []),
		"reason": result.get("error", "offline/local"),
	})


func _controlled_players() -> Array:
	if controlled_player == "both":
		return ["p1", "p2"]
	if controlled_player == "p1":
		return ["p1"]
	return ["p2"]


func _fighter_actionable(fighter) -> bool:
	if fighter == null:
		return false
	var interruptable = _read(fighter, "state_interruptable", null)
	if interruptable != null:
		return bool(interruptable)
	return true


func _has_current_game() -> bool:
	return typeof(Global) != TYPE_NIL and Global.current_game != null


func _publish(snapshot: Dictionary) -> void:
	if to_json(snapshot) == to_json(last_status):
		return
	last_status = snapshot.duplicate(true)
	if overlay != null and overlay.has_method("update_snapshot"):
		overlay.update_snapshot(last_status)
	emit_signal("status_changed", last_status)


func _read(target, property_name: String, fallback):
	if target == null:
		return fallback
	for info in target.get_property_list():
		if str(info.get("name", "")) == property_name:
			return target.get(property_name)
	return fallback


func _base_dir() -> String:
	return get_script().resource_path.get_base_dir()
