extends Node

signal status_changed(snapshot)

var config := {}
var controlled_player := "p1"
var ai_enabled := false
var game = null
var attached := false
var match_instance_id := 0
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
var pending_players := []
var decision_drain_running := false


func configure(next_config: Dictionary, debug_overlay) -> void:
	config = next_config
	overlay = debug_overlay
	controlled_player = str(config.get("ai", {}).get("controlled_player", "p1"))
	safety_gate = load(_base_dir() + "/../core/SafetyGate.gd").new()
	state_extractor = load(_base_dir() + "/../core/StateExtractor.gd").new()
	action_enumerator = load(_base_dir() + "/../core/ActionEnumerator.gd").new()
	action_applier = load(_base_dir() + "/../core/ActionApplier.gd").new()
	_create_policy()
	for player_id in ["p1", "p2"]:
		opponent_models[player_id] = load(_base_dir() + "/../ai/OpponentModel.gd").new()
	telemetry = load(_base_dir() + "/../telemetry/Telemetry.gd").new()
	telemetry.configure(config.get("debug", {}))
	ai_enabled = false
	set_process(false)
	_publish({"state": "waiting_for_game_hook", "reason": "native GameHooks registered"})


func apply_runtime_settings(settings: Dictionary) -> void:
	var ai_config = config.get("ai", {})
	if not (ai_config is Dictionary):
		ai_config = {}
	for key in settings.keys():
		ai_config[key] = settings[key]
	config["ai"] = ai_config
	controlled_player = str(ai_config.get("controlled_player", "p1"))
	_create_policy()
	last_decision_signature = {}
	_disable_native_dummy_for_controlled()
	_publish({
		"state": "configured",
		"reason": "waiting for Start AI",
		"player": controlled_player,
		"difficulty": ai_config.get("difficulty", "strong"),
		"playstyle": ai_config.get("playstyle", "balanced"),
	})


func set_ai_enabled(value: bool) -> void:
	ai_enabled = value
	last_decision_signature = {}
	if ai_enabled:
		_disable_native_dummy_for_controlled()
	else:
		pending_players = []
	_publish({
		"state": "armed" if ai_enabled else "paused",
		"reason": "offline/local",
		"player": controlled_player,
		"difficulty": config.get("ai", {}).get("difficulty", "strong"),
		"playstyle": config.get("ai", {}).get("playstyle", "balanced"),
	})


func resume_current_turn() -> void:
	if not ai_enabled or game == null or not is_instance_valid(game):
		return
	_disable_native_dummy_for_controlled()
	# The setup panel can be confirmed after GameHooks.player_actionable already
	# fired. Resume only panels that YOMI currently marks active.
	if controlled_player in ["p1", "both"]:
		_queue_if_actionable("p1")
	if controlled_player in ["p2", "both"]:
		_queue_if_actionable("p2")


func on_game_started(next_game, match_data: Dictionary = {}) -> void:
	if next_game == null or not is_instance_valid(next_game):
		return
	var next_id = int(next_game.get_instance_id())
	if attached and match_instance_id == next_id and game != null and is_instance_valid(game):
		return
	var gate = safety_gate.evaluate(get_tree())
	if not bool(gate.get("allowed", false)):
		attached = false
		game = null
		match_instance_id = 0
		_publish({"state": "blocked", "reason": gate.get("reason", "safety gate")})
		return
	game = next_game
	match_instance_id = next_id
	attached = true
	last_decision_signature = {}
	_reset_match_stats()
	_disable_native_dummy_for_controlled()
	telemetry.emit({
		"type": "runtime_game_started",
		"timestamp": OS.get_unix_time(),
		"game_instance_id": match_instance_id,
		"controlled_player": controlled_player,
		"difficulty": config.get("ai", {}).get("difficulty", "strong"),
		"playstyle": config.get("ai", {}).get("playstyle", "balanced"),
		"singleplayer": bool(_read(game, "singleplayer", false)),
		"p2_dummy_setting": match_data.get("p2_dummy", null),
		"p1_dummy_runtime": bool(_read(game.p1, "dummy", false)),
		"p2_dummy_runtime": bool(_read(game.p2, "dummy", false)),
	})
	_publish({
		"state": "attached" if ai_enabled else "paused",
		"reason": "native game_started hook",
		"game_instance_id": match_instance_id,
	})
	print("YOMI Neural native hook: game_started (%s)" % match_instance_id)


func on_player_actionable(next_game, fighter) -> void:
	if not _ensure_game(next_game):
		return
	if fighter == null or not is_instance_valid(fighter):
		return
	if not ai_enabled:
		_publish({"state": "paused", "reason": "configure YOMI Neural, then press Start AI"})
		return
	var gate = safety_gate.evaluate(get_tree())
	if not bool(gate.get("allowed", false)):
		attached = false
		_publish({"state": "blocked", "reason": gate.get("reason", "safety gate")})
		return
	var player_id = _player_id(fighter)
	if not _controls_player(player_id):
		return
	telemetry.emit({
		"type": "player_actionable",
		"timestamp": OS.get_unix_time(),
		"tick": int(_read(game, "current_tick", 0)),
		"player": player_id,
		"p1_interruptable": bool(_read(game.p1, "state_interruptable", false)),
		"p2_interruptable": bool(_read(game.p2, "state_interruptable", false)),
		"game_waiting": _game_waiting(),
	})
	_queue_decision(player_id)


func on_player_acted(next_game, actor, action, _data = null, _extra = null) -> void:
	if not _ensure_game(next_game):
		return
	if actor == null or not is_instance_valid(actor):
		return
	var actor_id = _player_id(actor)
	if actor_id == "":
		return
	for observer_id in ["p1", "p2"]:
		if observer_id == actor_id or not opponent_models.has(observer_id):
			continue
		var observer = game.p1 if observer_id == "p1" else game.p2
		var distance = _fighter_distance(observer, actor)
		opponent_models[observer_id].observe(str(action), "", distance)


func on_game_ended(next_game, winner) -> void:
	if next_game == null or not is_instance_valid(next_game):
		return
	if game == null or not is_instance_valid(game) or int(next_game.get_instance_id()) != match_instance_id:
		game = next_game
		match_instance_id = int(next_game.get_instance_id())
	_finalize_match(winner)
	attached = false
	ai_enabled = false
	game = null
	match_instance_id = 0
	last_decision_signature = {}
	pending_players = []
	decision_drain_running = false
	_publish({"state": "waiting_for_game_hook", "reason": "match ended"})


func _ensure_game(next_game) -> bool:
	if next_game == null or not is_instance_valid(next_game):
		return false
	var next_id = int(next_game.get_instance_id())
	if attached and game != null and is_instance_valid(game) and match_instance_id == next_id:
		return true
	on_game_started(next_game, {})
	return attached and game != null and is_instance_valid(game) and match_instance_id == next_id


func _queue_if_actionable(player_id: String) -> void:
	var buttons = action_enumerator.find_for_player(get_tree(), player_id)
	if _panel_is_actionable(buttons):
		_queue_decision(player_id)


func _queue_decision(player_id: String) -> void:
	if not ai_enabled or not _controls_player(player_id):
		return
	if not pending_players.has(player_id):
		pending_players.append(player_id)
	if not decision_drain_running:
		decision_drain_running = true
		call_deferred("_drain_pending_decisions")


func _drain_pending_decisions() -> void:
	while ai_enabled and not pending_players.empty():
		var player_id = str(pending_players.pop_front())
		if game == null or not is_instance_valid(game):
			break
		var fighter = game.p1 if player_id == "p1" else game.p2
		var buttons = action_enumerator.find_for_player(get_tree(), player_id)
		if _panel_is_actionable(buttons):
			var decision_state = _decide_for_player(player_id, fighter, buttons)
			if decision_state is GDScriptFunctionState:
				yield(decision_state, "completed")
		# Let YOMI finish the current UI/simulation frame before another fighter
		# is allowed to begin selecting a move.
		yield(get_tree(), "idle_frame")
	decision_drain_running = false


func _panel_is_actionable(buttons) -> bool:
	if buttons == null or not is_instance_valid(buttons):
		return false
	return bool(_read(buttons, "active", false))


func _decide_for_player(player_id: String, fighter, buttons = null):
	if not ai_enabled:
		return
	if game == null or not is_instance_valid(game) or fighter == null or not is_instance_valid(fighter):
		return
	if buttons == null:
		buttons = action_enumerator.find_for_player(get_tree(), player_id)
	if not _panel_is_actionable(buttons):
		return
	var actions = action_enumerator.enumerate(buttons, fighter)
	if actions.empty():
		_publish({"state": "no_actions", "reason": "no enabled action buttons found", "player": player_id})
		return
	var state = state_extractor.build(game, fighter)
	if state.empty():
		_publish({"state": "state_unavailable", "player": player_id})
		return
	var signature = "%s:%s:%s:%s" % [
		player_id,
		str(state.get("tick", 0)),
		str(state.get("frame", 0)),
		str(state.get("self", {}).get("current_state", "")),
	]
	if str(last_decision_signature.get(player_id, "")) == signature:
		return
	var prediction = _opponent_prediction(player_id, state)
	var selected = policy.choose(state, actions, prediction)
	if selected.empty():
		return

	var apply_value = action_applier.apply(selected, fighter, buttons)
	var result = {}
	if apply_value is GDScriptFunctionState:
		var completed = yield(apply_value, "completed")
		if completed is Dictionary:
			result = completed
	elif apply_value is Dictionary:
		result = apply_value
	else:
		result = {"applied": false, "error": "native apply returned no result"}

	if bool(result.get("applied", false)):
		last_decision_signature[player_id] = signature
	var self_state = state.get("self", {})
	var opponent_state = state.get("opponent", {})
	var self_position = self_state.get("position", {})
	var opponent_position = opponent_state.get("position", {})
	var distance = _dictionary_distance(self_position, opponent_position)
	var commit_state = result.get("commit_state", {})
	if not (commit_state is Dictionary):
		commit_state = {}
	commit_state = commit_state.duplicate(true)
	commit_state["game_waiting"] = _game_waiting()
	commit_state["game_tick"] = int(_read(game, "current_tick", 0))
	commit_state["p1_interruptable"] = bool(_read(game.p1, "state_interruptable", false))
	commit_state["p2_interruptable"] = bool(_read(game.p2, "state_interruptable", false))

	var event = {
		"type": "decision",
		"timestamp": OS.get_unix_time(),
		"tick": state.get("tick", 0),
		"player": player_id,
		"selected": selected.get("name", ""),
		"selected_category": selected.get("category", ""),
		"candidates": selected.get("candidates", []),
		"opponent_prediction": prediction,
		"difficulty": selected.get("difficulty", config.get("ai", {}).get("difficulty", "strong")),
		"playstyle": selected.get("playstyle", config.get("ai", {}).get("playstyle", "balanced")),
		"self_position": self_position,
		"opponent_position": opponent_position,
		"distance": distance,
		"self_state": self_state.get("current_state", ""),
		"opponent_state": opponent_state.get("current_state", ""),
		"applied": result.get("applied", false),
		"apply_path": result.get("path", ""),
		"commit_state": commit_state,
	}
	telemetry.emit(event)
	if bool(result.get("applied", false)):
		telemetry.emit({
			"type": "action_committed",
			"timestamp": OS.get_unix_time(),
			"player": player_id,
			"selected": selected.get("name", ""),
			"commit_state": commit_state,
		})
		_record_ai_decision(player_id, str(selected.get("name", "")))
	_publish({
		"state": "decision_applied" if result.get("applied", false) else "apply_failed",
		"player": player_id,
		"selected": selected.get("name", ""),
		"selected_category": selected.get("category", ""),
		"candidates": selected.get("candidates", []),
		"opponent_prediction": prediction,
		"self_position": self_position,
		"opponent_position": opponent_position,
		"distance": distance,
		"reason": result.get("error", "offline/local"),
	})


func _disable_native_dummy_for_controlled() -> void:
	if game == null or not is_instance_valid(game):
		return
	if not controlled_player in ["p2", "both"]:
		return
	var fighter = game.p2
	if fighter == null or not is_instance_valid(fighter):
		return
	if bool(_read(fighter, "dummy", false)):
		fighter.set("dummy", false)
		if telemetry != null:
			telemetry.emit({
				"type": "native_dummy_disabled",
				"timestamp": OS.get_unix_time(),
				"player": "p2",
			})


func _game_waiting() -> bool:
	if game == null or not is_instance_valid(game):
		return false
	if game.has_method("is_waiting_on_player"):
		return bool(game.call("is_waiting_on_player"))
	return bool(_read(game.p1, "state_interruptable", false)) or bool(_read(game.p2, "state_interruptable", false))


func _create_policy() -> void:
	var policy_name = str(config.get("ai", {}).get("policy", "heuristic"))
	var policy_path = "/../ai/RandomPolicy.gd" if policy_name == "random" else "/../ai/HeuristicPolicy.gd"
	policy = load(_base_dir() + policy_path).new()
	policy.configure(config.get("ai", {}))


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
		"playstyle": config.get("ai", {}).get("playstyle", "balanced"),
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


func _player_id(fighter) -> String:
	if fighter == null or not is_instance_valid(fighter):
		return ""
	var id = int(_read(fighter, "id", 0))
	if id == 1:
		return "p1"
	if id == 2:
		return "p2"
	return ""


func _controls_player(player_id: String) -> bool:
	if controlled_player == "both":
		return player_id in ["p1", "p2"]
	return controlled_player == player_id


func _opponent_prediction(player_id: String, state: Dictionary) -> Dictionary:
	if not opponent_models.has(player_id):
		return {}
	var me = state.get("self", {}).get("position", {})
	var opponent = state.get("opponent", {}).get("position", {})
	return opponent_models[player_id].probabilities(_dictionary_distance(me, opponent))


func _dictionary_distance(a: Dictionary, b: Dictionary) -> float:
	var dx = float(a.get("x", 0)) - float(b.get("x", 0))
	var dy = float(a.get("y", 0)) - float(b.get("y", 0))
	return sqrt(dx * dx + dy * dy)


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
	if not (a_pos is Dictionary) or not (b_pos is Dictionary):
		return -1.0
	return _dictionary_distance(a_pos, b_pos)


func _on_fighter_action_selected(action, data, extra, actor_id: String) -> void:
	if game == null or not is_instance_valid(game):
		return
	var actor = game.p1 if actor_id == "p1" else game.p2
	on_player_acted(game, actor, action, data, extra)


func _on_game_won(winner) -> void:
	on_game_ended(game, winner)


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
