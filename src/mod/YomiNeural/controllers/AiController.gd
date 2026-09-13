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
var opponent_models := {}
var telemetry = null
var overlay = null
var last_status := {}
var last_decision_signature := {}
var match_finished := false
var match_started_unix := 0
var decision_counts := {"p1": 0, "p2": 0}
var action_counts := {"p1": {}, "p2": {}}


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
	for player_id in ["p1", "p2"]:
		opponent_models[player_id] = load(_base_dir() + "/../ai/OpponentModel.gd").new()
	telemetry = load(_base_dir() + "/../telemetry/Telemetry.gd").new()
	telemetry.configure(config.get("debug", {}))
	set_process(true)


func _process(_delta: float) -> void:
	if attached:
		return
	var current_game = _current_game()
	if current_game == null:
		_publish({"state": "waiting_for_game"})
		return
	if not bool(_read(current_game, "game_started", false)):
		_publish({"state": "waiting_for_game_start"})
		return
	var gate = safety_gate.evaluate(get_tree())
	if not bool(gate.get("allowed", false)):
		_publish({"state": "blocked", "reason": gate.get("reason", "safety gate")})
		return
	_attach(current_game)


func _attach(next_game) -> void:
	if next_game == null or not is_instance_valid(next_game):
		return
	game = next_game
	if game.has_signal("player_actionable"):
		if not game.is_connected("player_actionable", self, "_on_player_actionable"):
			game.connect("player_actionable", self, "_on_player_actionable")
	else:
		_publish({"state": "incompatible", "reason": "player_actionable signal missing"})
		return
	_connect_action_observers()
	_connect_match_observers()
	_reset_match_stats()
	attached = true
	_publish({"state": "attached", "reason": "offline/local safety gate passed"})


func _on_player_actionable() -> void:
	if game == null or not is_instance_valid(game) or not attached:
		attached = false
		game = null
		return
	var gate = safety_gate.evaluate(get_tree())
	if not bool(gate.get("allowed", false)):
		attached = false
		_publish({"state": "blocked", "reason": gate.get("reason", "safety gate")})
		return
	for player_id in _controlled_players():
		_decide_for_player(player_id)


func _decide_for_player(player_id: String) -> void:
	if game == null or not is_instance_valid(game):
		return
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
	var prediction = _opponent_prediction(player_id, state)
	var selected = policy.choose(state, actions, prediction)
	if selected.empty():
		return
	var result = action_applier.apply(selected, fighter)
	var event = {
		"type": "decision",
		"timestamp": OS.get_unix_time(),
		"tick": state.get("tick", 0),
		"player": player_id,
		"selected": selected.get("name", ""),
		"candidates": selected.get("candidates", []),
		"opponent_prediction": prediction,
		"difficulty": selected.get("difficulty", config.get("ai", {}).get("difficulty", "strong")),
		"applied": result.get("applied", false),
		"apply_path": result.get("path", ""),
	}
	telemetry.emit(event)
	if bool(result.get("applied", false)):
		_record_ai_decision(player_id, str(selected.get("name", "")))
	_publish({
		"state": "decision_applied" if result.get("applied", false) else "apply_failed",
		"player": player_id,
		"selected": selected.get("name", ""),
		"candidates": selected.get("candidates", []),
		"opponent_prediction": prediction,
		"reason": result.get("error", "offline/local"),
	})


func _connect_match_observers() -> void:
	if game == null or not is_instance_valid(game):
		return
	if game.has_signal("game_won") and not game.is_connected("game_won", self, "_on_game_won"):
		game.connect("game_won", self, "_on_game_won")
	if game.has_signal("game_ended") and not game.is_connected("game_ended", self, "_on_game_ended"):
		game.connect("game_ended", self, "_on_game_ended")


func _reset_match_stats() -> void:
	match_finished = false
	match_started_unix = OS.get_unix_time()
	decision_counts = {"p1": 0, "p2": 0}
	action_counts = {"p1": {}, "p2": {}}


func _record_ai_decision(player_id: String, action_name: String) -> void:
	decision_counts[player_id] = int(decision_counts.get(player_id, 0)) + 1
	var player_actions = action_counts.get(player_id, {})
	player_actions[action_name] = int(player_actions.get(action_name, 0)) + 1
	action_counts[player_id] = player_actions


func _on_game_won(winner) -> void:
	_finalize_match(winner)


func _on_game_ended() -> void:
	# The game normally follows game_ended with game_won. Deferring gives that
	# signal a chance to provide an explicit winner first.
	call_deferred("_finalize_match", null)


func _finalize_match(winner = null) -> void:
	if match_finished or game == null or not is_instance_valid(game):
		return
	match_finished = true
	var winner_id = _normalize_winner(winner)
	telemetry.emit({
		"type": "match_end",
		"timestamp": OS.get_unix_time(),
		"started_at": match_started_unix,
		"winner": winner_id,
		"policy": config.get("ai", {}).get("policy", "heuristic"),
		"difficulty": config.get("ai", {}).get("difficulty", "strong"),
		"end_tick": int(_read(game, "current_tick", 0)),
		"p1_hp": int(_read(game.p1, "hp", 0)),
		"p2_hp": int(_read(game.p2, "hp", 0)),
		"decision_counts": decision_counts.duplicate(true),
		"action_counts": action_counts.duplicate(true),
	})


func _normalize_winner(winner) -> String:
	if winner == 1 or str(winner).to_lower() == "p1":
		return "p1"
	if winner == 2 or str(winner).to_lower() == "p2":
		return "p2"
	if game == null or not is_instance_valid(game):
		return "draw"
	var p1_hp = int(_read(game.p1, "hp", 0))
	var p2_hp = int(_read(game.p2, "hp", 0))
	if p1_hp > p2_hp:
		return "p1"
	if p2_hp > p1_hp:
		return "p2"
	return "draw"


func _connect_action_observers() -> void:
	if game == null or not is_instance_valid(game):
		return
	for actor_id in ["p1", "p2"]:
		var fighter = game.p1 if actor_id == "p1" else game.p2
		if fighter == null or not is_instance_valid(fighter) or not fighter.has_signal("action_selected"):
			continue
		if not fighter.is_connected("action_selected", self, "_on_fighter_action_selected"):
			fighter.connect("action_selected", self, "_on_fighter_action_selected", [actor_id])


func _on_fighter_action_selected(action, _data, _extra, actor_id: String) -> void:
	if game == null or not is_instance_valid(game):
		return
	for observer_id in ["p1", "p2"]:
		if observer_id == actor_id or not opponent_models.has(observer_id):
			continue
		var observer = game.p1 if observer_id == "p1" else game.p2
		var actor = game.p1 if actor_id == "p1" else game.p2
		var distance = _fighter_distance(observer, actor)
		opponent_models[observer_id].observe(str(action), "", distance)


func _opponent_prediction(player_id: String, state: Dictionary) -> Dictionary:
	if not opponent_models.has(player_id):
		return {}
	var me = state.get("self", {}).get("position", {})
	var opponent = state.get("opponent", {}).get("position", {})
	var dx = float(me.get("x", 0)) - float(opponent.get("x", 0))
	var dy = float(me.get("y", 0)) - float(opponent.get("y", 0))
	return opponent_models[player_id].probabilities(sqrt(dx * dx + dy * dy))


func _fighter_distance(a, b) -> float:
	if (
		a == null
		or b == null
		or not is_instance_valid(a)
		or not is_instance_valid(b)
		or not a.has_method("get_pos")
		or not b.has_method("get_pos")
	):
		return -1.0
	var a_pos = a.get_pos()
	var b_pos = b.get_pos()
	return a_pos.distance_to(b_pos)


func _controlled_players() -> Array:
	if controlled_player == "both":
		return ["p1", "p2"]
	if controlled_player == "p1":
		return ["p1"]
	return ["p2"]


func _fighter_actionable(fighter) -> bool:
	if fighter == null or not is_instance_valid(fighter):
		return false
	var interruptable = _read(fighter, "state_interruptable", null)
	if interruptable != null:
		return bool(interruptable)
	return true


func _current_game():
	if typeof(Global) == TYPE_NIL:
		return null
	var candidate = Global.current_game
	return candidate if is_instance_valid(candidate) else null


func _has_current_game() -> bool:
	return _current_game() != null


func _publish(snapshot: Dictionary) -> void:
	if to_json(snapshot) == to_json(last_status):
		return
	last_status = snapshot.duplicate(true)
	if overlay != null and is_instance_valid(overlay) and overlay.has_method("update_snapshot"):
		overlay.update_snapshot(last_status)
	emit_signal("status_changed", last_status)


func _read(target, property_name: String, fallback):
	if target == null or not is_instance_valid(target):
		return fallback
	for info in target.get_property_list():
		if str(info.get("name", "")) == property_name:
			return target.get(property_name)
	return fallback


func _base_dir() -> String:
	return get_script().resource_path.get_base_dir()
