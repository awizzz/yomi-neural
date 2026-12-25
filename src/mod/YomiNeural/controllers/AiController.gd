extends Node

# Runs one or both fighters of a local match: waits for YOMI to open a turn,
# lets the strategist think, locks the choice in.

signal status_changed(snapshot)

const PLAYER_IDS := {"p1": 1, "p2": 2}
# After this long, the overlay says who is being waited for.
const RIVAL_IS_SLOW_MSEC := 800
# Milliseconds per frame the AI may think. Less while a human is still choosing,
# so the menus stay smooth.
const SHARED_FRAME_MSEC := 10.0
const IDLE_FRAME_MSEC := 28.0
const CLOCK_SHARE := 0.5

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
var strategist = null
var policy = null
var opponent_models := {}
var telemetry = null
var overlay = null
var last_status := {}
var match_finished := false
var match_started_unix := 0
var decision_counts := {"p1": 0, "p2": 0}
var action_counts := {"p1": {}, "p2": {}}

var _turn_requested := false
var _thinking := false
var _decided_tick := {"p1": -1, "p2": -1}
var _unread_actions := []
var _hidden_report := {}


func configure(next_config: Dictionary, debug_overlay) -> void:
	config = next_config
	overlay = debug_overlay
	controlled_player = str(config.get("ai", {}).get("controlled_player", "p1"))
	safety_gate = load(_base_dir() + "/../core/SafetyGate.gd").new()
	state_extractor = load(_base_dir() + "/../core/StateExtractor.gd").new()
	action_enumerator = load(_base_dir() + "/../core/ActionEnumerator.gd").new()
	action_applier = load(_base_dir() + "/../core/ActionApplier.gd").new()
	strategist = load(_base_dir() + "/../brain/Strategist.gd").new()
	strategist.setup(self)
	_create_policy()
	_forget_opponents()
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
	if ai_enabled:
		_disable_native_dummy_for_controlled()
	else:
		_turn_requested = false
	_publish({
		"state": "armed" if ai_enabled else "paused",
		"reason": "offline/local",
		"player": controlled_player,
		"difficulty": config.get("ai", {}).get("difficulty", "strong"),
		"playstyle": config.get("ai", {}).get("playstyle", "balanced"),
	})


# The setup panel can be confirmed after the turn already opened.
func resume_current_turn() -> void:
	if not ai_enabled or not _game_is_alive():
		return
	_disable_native_dummy_for_controlled()
	_decided_tick = {"p1": -1, "p2": -1}
	_request_turn()


func may_play(next_game) -> bool:
	return bool(safety_gate.evaluate(get_tree(), next_game).get("allowed", false))


func on_game_started(next_game, match_data: Dictionary = {}) -> void:
	if next_game == null or not is_instance_valid(next_game):
		return
	var next_id = int(next_game.get_instance_id())
	if attached and match_instance_id == next_id and _game_is_alive():
		return
	var gate = safety_gate.evaluate(get_tree(), next_game)
	if not bool(gate.get("allowed", false)):
		attached = false
		game = null
		match_instance_id = 0
		_publish({"state": "blocked", "reason": gate.get("reason", "safety gate")})
		return
	game = next_game
	match_instance_id = next_id
	attached = true
	if not game.is_connected("tree_exiting", self, "_on_match_left"):
		game.connect("tree_exiting", self, "_on_match_left", [next_id])
	_reset_match_stats()
	_forget_opponents()
	_disable_native_dummy_for_controlled()
	telemetry.emit({
		"type": "runtime_game_started",
		"timestamp": OS.get_unix_time(),
		"game_instance_id": match_instance_id,
		"controlled_player": controlled_player,
		"difficulty": config.get("ai", {}).get("difficulty", "strong"),
		"playstyle": config.get("ai", {}).get("playstyle", "balanced"),
		"policy": _policy_name(),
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
	var gate = safety_gate.evaluate(get_tree(), game)
	if not bool(gate.get("allowed", false)):
		attached = false
		_publish({"state": "blocked", "reason": gate.get("reason", "safety gate")})
		return
	telemetry.emit({
		"type": "player_actionable",
		"timestamp": OS.get_unix_time(),
		"tick": int(_read(game, "current_tick", 0)),
		"player": _player_id(fighter),
		"game_waiting": _game_waiting(),
	})
	_request_turn()


# Kept aside until the next turn: a human may lock in while the AI is still
# thinking, and what they just picked must not influence it.
func on_player_acted(next_game, actor, action, _data = null, extra = null) -> void:
	if not _ensure_game(next_game):
		return
	var actor_id = _player_id(actor)
	if actor_id == "":
		return
	_unread_actions.append({
		"actor": actor_id,
		"action": str(action),
		"free": not actor.busy_interrupt and not actor.current_state().is_hurt_state,
		"distance": _fighter_distance(game.p1, game.p2),
		"chose": not actor.busy_interrupt,
		"situation": opponent_models[actor_id].situation(actor, actor.opponent),
		"di": _di_when_hit(actor, extra),
	})
	if not _controls_player(actor_id):
		strategist.frame_msec = IDLE_FRAME_MSEC
		_reveal_report()


func on_game_ended(next_game, winner) -> void:
	if next_game == null or not is_instance_valid(next_game):
		return
	if not _game_is_alive() or int(next_game.get_instance_id()) != match_instance_id:
		game = next_game
		match_instance_id = int(next_game.get_instance_id())
	_reveal_report()
	_finalize_match(winner)
	attached = false
	ai_enabled = false
	game = null
	match_instance_id = 0
	_turn_requested = false
	strategist.release()
	_publish({"state": "waiting_for_game_hook", "reason": "match ended"})


# Back to the menu, or replaced by an undo, without ever being won.
func _on_match_left(instance_id: int) -> void:
	if instance_id != match_instance_id:
		return
	attached = false
	game = null
	match_instance_id = 0
	_turn_requested = false
	_hidden_report = {}
	strategist.release()
	_publish({"state": "waiting_for_game_hook", "reason": "match left"})


func _ensure_game(next_game) -> bool:
	if next_game == null or not is_instance_valid(next_game):
		return false
	var next_id = int(next_game.get_instance_id())
	if attached and _game_is_alive() and match_instance_id == next_id:
		return true
	on_game_started(next_game, {})
	return attached and _game_is_alive() and match_instance_id == next_id


func _game_is_alive() -> bool:
	return game != null and is_instance_valid(game)


# --------------------------------------------------------------- thinking ---

func _request_turn() -> void:
	_turn_requested = true
	if not _thinking:
		_thinking = true
		call_deferred("_think")


func _think() -> void:
	while ai_enabled and _turn_requested and _game_is_alive():
		_turn_requested = false
		var opening = _wait_for_open_turn()
		if opening is GDScriptFunctionState:
			opening = yield(opening, "completed")
		if not opening:
			continue
		_read_opponents()
		_reveal_report()
		strategist.frame_msec = SHARED_FRAME_MSEC if _human_is_choosing() else IDLE_FRAME_MSEC
		var tick = int(game.current_tick)
		# Everyone decides from the same position before anyone locks in.
		var decisions = {}
		for player_id in _players_to_move(tick):
			_publish({"state": "thinking", "reason": "offline/local", "player": player_id})
			var decision = _decide_for_player(player_id)
			if decision is GDScriptFunctionState:
				decision = yield(decision, "completed")
			if not ai_enabled or not _game_is_alive() or int(game.current_tick) != tick:
				decisions = {}
				break
			if not decision.empty():
				decisions[player_id] = decision
		for player_id in decisions.keys():
			_lock_in(player_id, decisions[player_id], tick)
	_thinking = false


# YOMI offers the turn to one fighter per physics frame and opens the panels
# later still. Thinking before both are done would see half a turn. Online, the
# panels stay shut until the other player's game has shown the whole turn too,
# which can take seconds: there is no giving up before the turn is over.
func _wait_for_open_turn():
	var started = OS.get_ticks_msec()
	while ai_enabled and _game_is_alive() and not _turn_requested:
		var tick = int(game.current_tick)
		if _has_decided(tick):
			return false
		if bool(game.p1_turn) and bool(game.p2_turn):
			if not _players_to_move(tick).empty():
				return true
			if OS.get_ticks_msec() - started > RIVAL_IS_SLOW_MSEC:
				_publish({"state": "waiting_for_rival", "reason": "offline/local"})
		yield(get_tree(), "idle_frame")
	return false


func _has_decided(tick: int) -> bool:
	for player_id in PLAYER_IDS:
		if _controls_player(player_id) and int(_decided_tick[player_id]) != tick:
			return false
	return true


func _players_to_move(tick: int) -> Array:
	var ready = []
	for player_id in ["p1", "p2"]:
		if not _controls_player(player_id) or int(_decided_tick[player_id]) == tick:
			continue
		if _panel_is_actionable(_panel(player_id)):
			ready.append(player_id)
	return ready


func _decide_for_player(player_id: String):
	var habits = _opponent_prediction(player_id)
	var decision = {}
	if _policy_name() == "search":
		strategist.clock_msec = _clock_msec(player_id)
		decision = strategist.decide(
			game, PLAYER_IDS[player_id], habits, _known_moves(player_id)
		)
		if decision is GDScriptFunctionState:
			decision = yield(decision, "completed")
		if not decision.empty():
			decision["prediction"] = habits
			return decision
		if not _game_is_alive() or not strategist.last_report.has("error"):
			return {}
		# The match cannot be simulated (a broken modded character, usually).
		# Playing on with the simple policy beats freezing the match.
		telemetry.emit({
			"type": "simulation_unavailable",
			"timestamp": OS.get_unix_time(),
			"player": player_id,
			"reason": strategist.last_report["error"],
		})
	return _decide_without_simulation(player_id, habits)


func _decide_without_simulation(player_id: String, habits: Dictionary) -> Dictionary:
	var fighter = _fighter(player_id)
	var actions = action_enumerator.enumerate(_panel(player_id), fighter)
	var state = state_extractor.build(game, fighter)
	if actions.empty() or state.empty():
		_publish({"state": "no_actions", "reason": "no enabled action buttons found", "player": player_id})
		return {}
	var decision = policy.choose(state, actions, habits)
	if not decision.empty():
		decision["prediction"] = habits
	return decision


func _lock_in(player_id: String, decision: Dictionary, tick: int) -> void:
	var gate = safety_gate.evaluate(get_tree(), game)
	if not bool(gate.get("allowed", false)):
		attached = false
		_publish({"state": "blocked", "reason": gate.get("reason", "safety gate")})
		return
	var fighter = _fighter(player_id)
	var mine = fighter.get_pos()
	var theirs = fighter.opponent.get_pos()
	var my_state = str(fighter.current_state().state_name)
	var their_state = str(fighter.opponent.current_state().state_name)
	var result = action_applier.apply(decision, fighter, _panel(player_id))
	var applied = bool(result.get("applied", false))
	if applied:
		_decided_tick[player_id] = tick
		_record_ai_decision(player_id, str(decision.get("name", "")))
	var event = {
		"type": "decision",
		"timestamp": OS.get_unix_time(),
		"tick": tick,
		"player": player_id,
		"selected": decision.get("name", ""),
		"selected_category": decision.get("category", ""),
		"data": decision.get("data"),
		"extra": decision.get("extra"),
		"candidates": decision.get("candidates", []),
		"opponent_prediction": decision.get("prediction", {}),
		"simulations": decision.get("simulations", 0),
		"thinking_msec": decision.get("msec", 0),
		"difficulty": config.get("ai", {}).get("difficulty", "strong"),
		"playstyle": config.get("ai", {}).get("playstyle", "balanced"),
		"self_position": {"x": int(mine.x), "y": int(mine.y)},
		"opponent_position": {"x": int(theirs.x), "y": int(theirs.y)},
		"distance": _fighter_distance(game.p1, game.p2),
		"self_state": my_state,
		"opponent_state": their_state,
		"applied": applied,
		"apply_path": result.get("path", ""),
		"error": result.get("error", ""),
	}
	telemetry.emit(event)
	var report = {
		"state": "decision_applied" if applied else "apply_failed",
		"player": player_id,
		"selected": event["selected"],
		"selected_category": event["selected_category"],
		"candidates": event["candidates"],
		"simulations": event["simulations"],
		"thinking_msec": event["thinking_msec"],
		"opponent_prediction": event["opponent_prediction"],
		"self_position": event["self_position"],
		"opponent_position": event["opponent_position"],
		"distance": event["distance"],
		"reason": result.get("error", "offline/local"),
	}
	if controlled_player == "both" or not applied:
		_publish(report)
	else:
		# The human still has to choose: showing the AI's move would spoil it.
		_hidden_report = report
		_publish({"state": "locked_in", "reason": "your turn", "player": player_id})


func _reveal_report() -> void:
	if _hidden_report.empty():
		return
	var report = _hidden_report
	_hidden_report = {}
	_publish(report)


# -------------------------------------------------------------- opponents ---

func _forget_opponents() -> void:
	_unread_actions = []
	_hidden_report = {}
	for player_id in ["p1", "p2"]:
		opponent_models[player_id] = load(_base_dir() + "/../ai/OpponentModel.gd").new()


func _read_opponents() -> void:
	for seen in _unread_actions:
		var observer_id = "p2" if seen["actor"] == "p1" else "p1"
		if strategist.rival_could_cancel and strategist.my_id == PLAYER_IDS[observer_id] and not seen["chose"]:
			opponent_models[observer_id].remember_cancel(seen["action"] != "Continue")
		opponent_models[observer_id].observe(
			seen["action"], "idle" if seen["free"] else "", seen["distance"]
		)
		if seen["chose"]:
			opponent_models[observer_id].remember(seen["action"], seen["situation"])
		if not seen["di"].empty():
			opponent_models[observer_id].remember_di(seen["di"][0], seen["di"][1])
	_unread_actions = []


# Where someone being hit sends themselves, relative to the attacker.
func _di_when_hit(actor, extra) -> Array:
	if not actor.current_state().is_hurt_state or not (extra is Dictionary and extra.get("DI") is Dictionary):
		return []
	return [float(extra["DI"]["x"]) * actor.get_opponent_dir(), float(extra["DI"]["y"])]


func _opponent_prediction(player_id: String) -> Dictionary:
	if not opponent_models.has(player_id):
		return {}
	return opponent_models[player_id].probabilities(_fighter_distance(game.p1, game.p2))


func _known_moves(player_id: String) -> Dictionary:
	if not opponent_models.has(player_id):
		return {}
	var me = game.get_player(PLAYER_IDS[player_id])
	var model = opponent_models[player_id]
	return model.recall(model.situation(me.opponent, me))


# ----------------------------------------------------------------- helpers ---

func _panel(player_id: String):
	return action_enumerator.find_for_player(get_tree(), player_id)


func _panel_is_actionable(panel) -> bool:
	if panel == null or not is_instance_valid(panel):
		return false
	return bool(_read(panel, "active", false))


# Half of what is left on the turn timer, when the match has one.
func _clock_msec(player_id: String) -> int:
	var layer = get_tree().get_root().find_node("UILayer", true, false)
	var timer = layer.get(player_id + "_turn_timer") if layer != null else null
	if timer == null or timer.is_stopped() or timer.paused:
		return 1 << 30
	return int(timer.time_left * 1000.0 * CLOCK_SHARE)


func _human_is_choosing() -> bool:
	for player_id in PLAYER_IDS:
		if not _controls_player(player_id) and _panel_is_actionable(_panel(player_id)):
			return true
	return false


func _fighter(player_id: String):
	return game.p1 if player_id == "p1" else game.p2


func _disable_native_dummy_for_controlled() -> void:
	if not _game_is_alive():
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
	if not _game_is_alive():
		return false
	return bool(game.call("is_waiting_on_player"))


func _policy_name() -> String:
	return str(config.get("ai", {}).get("policy", "search"))


func _create_policy() -> void:
	var ai_config = config.get("ai", {})
	var policy_path = "/../ai/RandomPolicy.gd" if _policy_name() == "random" else "/../ai/HeuristicPolicy.gd"
	policy = load(_base_dir() + policy_path).new()
	policy.configure(ai_config)
	var profiles = load(_base_dir() + "/../ai/DifficultyProfiles.gd").new()
	var profile = profiles.resolve(str(ai_config.get("difficulty", "strong")))
	for key in ["simulations", "max_think_msec"]:
		if int(ai_config.get(key, 0)) > 0:
			profile[key] = int(ai_config[key])
	strategist.configure(profile, ai_config)


func _reset_match_stats() -> void:
	match_finished = false
	match_started_unix = OS.get_unix_time()
	decision_counts = {"p1": 0, "p2": 0}
	action_counts = {"p1": {}, "p2": {}}
	_decided_tick = {"p1": -1, "p2": -1}


func _record_ai_decision(player_id: String, action_name: String) -> void:
	decision_counts[player_id] = int(decision_counts.get(player_id, 0)) + 1
	var player_actions = action_counts.get(player_id, {})
	player_actions[action_name] = int(player_actions.get(action_name, 0)) + 1
	action_counts[player_id] = player_actions


func _finalize_match(winner = null) -> void:
	if match_finished or not _game_is_alive():
		return
	match_finished = true
	telemetry.emit({
		"type": "match_end",
		"timestamp": OS.get_unix_time(),
		"started_at": match_started_unix,
		"winner": _normalize_winner(winner),
		"policy": _policy_name(),
		"controlled_player": controlled_player,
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
	if not _game_is_alive():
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


func _fighter_distance(a, b) -> float:
	if a == null or b == null or not is_instance_valid(a) or not is_instance_valid(b):
		return -1.0
	var a_pos = a.get_pos()
	var b_pos = b.get_pos()
	if not (a_pos is Dictionary) or not (b_pos is Dictionary):
		return -1.0
	var dx = float(a_pos.get("x", 0)) - float(b_pos.get("x", 0))
	var dy = float(a_pos.get("y", 0)) - float(b_pos.get("y", 0))
	return sqrt(dx * dx + dy * dy)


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
	var value = target.get(property_name)
	return fallback if value == null else value


func _base_dir() -> String:
	return get_script().resource_path.get_base_dir()
