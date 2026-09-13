extends Reference

const GAME_SCENE_PATH := "res://Game.tscn"
const DEFAULT_MAX_TICKS := 120

var owner_node = null
var state_extractor = null


func configure(next_owner, next_state_extractor) -> void:
	owner_node = next_owner
	state_extractor = next_state_extractor


func capability(source_game) -> Dictionary:
	if owner_node == null or not is_instance_valid(owner_node):
		return _unsupported("simulation owner is unavailable")
	if source_game == null or not is_instance_valid(source_game):
		return _unsupported("source game is unavailable")
	for method_name in ["copy_to", "get_player", "simulate_one_tick", "is_waiting_on_player"]:
		if not source_game.has_method(method_name):
			return _unsupported("missing game method: %s" % method_name)
	if _read(source_game, "match_data", null) == null:
		return _unsupported("source game has no match_data")
	var scene = load(GAME_SCENE_PATH)
	if scene == null:
		return _unsupported("Game.tscn is unavailable")
	return {"supported": true, "reason": "native ghost primitives available"}


func simulate_pair(
	source_game,
	own_player_id: String,
	own_action: Dictionary,
	opponent_action,
	max_ticks: int = DEFAULT_MAX_TICKS
) -> Dictionary:
	var support = capability(source_game)
	if not bool(support.get("supported", false)):
		return {"ok": false, "error": support.get("reason", "simulation unsupported")}
	if own_action.empty():
		return {"ok": false, "error": "own action is empty"}

	var scene = load(GAME_SCENE_PATH)
	var ghost = scene.instance()
	if ghost == null:
		return {"ok": false, "error": "failed to instantiate Game.tscn"}

	ghost.is_ghost = true
	ghost.ghost_hidden = true
	owner_node.add_child(ghost)

	var match_data = _read(source_game, "match_data", {})
	if not (match_data is Dictionary):
		ghost.free()
		return {"ok": false, "error": "match_data is not a dictionary"}
	ghost.start_game(true, match_data.duplicate(true))
	if _read(ghost, "p1", null) == null or _read(ghost, "p2", null) == null:
		ghost.free()
		return {"ok": false, "error": "ghost fighters failed to initialize"}

	# The game's own prediction path creates Game.tscn, starts it, then copies
	# the live state into it. We use the same public game methods and never tick
	# the source match.
	source_game.copy_to(ghost)

	var own_id = 1 if own_player_id == "p1" else 2
	var opponent_id = 2 if own_id == 1 else 1
	var own_fighter = ghost.get_player(own_id)
	var opponent_fighter = ghost.get_player(opponent_id)
	_set_queued_action(own_fighter, own_action)
	if opponent_action is Dictionary and not opponent_action.empty():
		_set_queued_action(opponent_fighter, opponent_action)
	else:
		_clear_queued_action(opponent_fighter)
	own_fighter.is_ghost = true
	opponent_fighter.is_ghost = true

	var ticks = 0
	var reached_decision = false
	while ticks < max(1, max_ticks):
		ghost.simulate_one_tick()
		ticks += 1
		if ghost.is_waiting_on_player():
			reached_decision = true
			break

	var result_state = {}
	if state_extractor != null and state_extractor.has_method("build"):
		result_state = state_extractor.build(ghost, own_fighter)
	var result = {
		"ok": true,
		"ticks": ticks,
		"reached_decision": reached_decision,
		"state": result_state,
		"game_finished": bool(_read(ghost, "game_finished", false)),
	}
	ghost.free()
	return result


func _set_queued_action(fighter, action: Dictionary) -> void:
	if fighter == null:
		return
	fighter.queued_action = str(action.get("name", ""))
	fighter.queued_data = _duplicate_value(action.get("data"))
	fighter.queued_extra = _normalize_extra(action.get("extra", {}))


func _clear_queued_action(fighter) -> void:
	if fighter == null:
		return
	fighter.queued_action = null
	fighter.queued_data = null
	fighter.queued_extra = null


func _normalize_extra(extra) -> Dictionary:
	var result = extra.duplicate(true) if extra is Dictionary else {}
	var di = result.get("DI", result.get("di", {"x": 0, "y": 0}))
	if di is Dictionary:
		result["DI"] = {
			"x": str(int(di.get("x", 0))),
			"y": str(int(di.get("y", 0))),
		}
	if result.has("di"):
		result.erase("di")
	result["feint"] = bool(result.get("feint", false))
	result["reverse"] = bool(result.get("reverse", false))
	var prediction = result.get("prediction", -1)
	result["prediction"] = -1 if prediction == null or prediction is Dictionary else int(prediction)
	return result


func _duplicate_value(value):
	if value is Dictionary or value is Array:
		return value.duplicate(true)
	return value


func _unsupported(reason: String) -> Dictionary:
	return {"supported": false, "reason": reason}


func _read(target, property_name: String, fallback):
	if target == null:
		return fallback
	for info in target.get_property_list():
		if str(info.get("name", "")) == property_name:
			return target.get(property_name)
	return fallback
