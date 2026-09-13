extends Reference

const GAME_SCENE_PATH := "res://Game.tscn"
const DEFAULT_MAX_TICKS := 120
const REQUIRED_GAME_METHODS := ["copy_to", "get_player", "simulate_one_tick", "is_waiting_on_player"]
const REQUIRED_FIGHTER_PROPERTIES := ["hp", "queued_action", "queued_data", "queued_extra"]

var owner_node = null
var state_extractor = null


func configure(next_owner, next_state_extractor) -> void:
	owner_node = next_owner
	state_extractor = next_state_extractor


func capability(source_game) -> Dictionary:
	var checks = diagnostics(source_game)
	for check in checks:
		if not bool(check.get("ok", false)):
			return _unsupported(str(check.get("reason", "runtime contract failed")), checks)
	return {
		"supported": true,
		"reason": "native ghost primitives available",
		"checks": checks,
	}


func diagnostics(source_game) -> Array:
	var checks = []
	if owner_node == null or not is_instance_valid(owner_node):
		checks.append(_check(false, "simulation owner is unavailable"))
		return checks
	var tree = owner_node.get_tree()
	checks.append(_check(tree != null, "scene tree unavailable"))
	if tree == null:
		return checks
	checks.append(_check(tree.network_peer == null, "network peer active"))
	checks.append(_check(source_game != null and is_instance_valid(source_game), "source game unavailable"))
	if source_game == null or not is_instance_valid(source_game):
		return checks
	checks.append(_check(bool(_read(source_game, "game_started", false)), "source game not started"))
	for method_name in REQUIRED_GAME_METHODS:
		checks.append(_check(source_game.has_method(method_name), "missing game method: %s" % method_name))
	var match_data = _read(source_game, "match_data", null)
	checks.append(_check(match_data is Dictionary, "source game match_data is not a dictionary"))
	if match_data is Dictionary:
		checks.append(_check(match_data.has("selected_characters"), "match_data missing selected_characters"))
		checks.append(_check(match_data.has("seed"), "match_data missing seed"))
	var p1 = _read(source_game, "p1", null)
	var p2 = _read(source_game, "p2", null)
	checks.append(_check(p1 != null and p2 != null, "source fighters unavailable"))
	if p1 != null:
		checks.append(_fighter_contract(p1, "p1"))
	if p2 != null:
		checks.append(_fighter_contract(p2, "p2"))
	checks.append(_check(load(GAME_SCENE_PATH) != null, "Game.tscn is unavailable"))
	return checks


func simulate_pair(
	source_game,
	own_player_id: String,
	own_action: Dictionary,
	opponent_action,
	max_ticks: int = DEFAULT_MAX_TICKS
) -> Dictionary:
	var support = capability(source_game)
	if not bool(support.get("supported", false)):
		return {
			"ok": false,
			"error": support.get("reason", "simulation unsupported"),
			"checks": support.get("checks", []),
		}
	if own_action.empty():
		return {"ok": false, "error": "own action is empty"}
	if own_player_id != "p1" and own_player_id != "p2":
		return {"ok": false, "error": "own_player_id must be p1 or p2"}

	var source_signature = _state_signature(source_game)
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
	# the source match. The stock UI defers this copy, so a synchronous mismatch
	# is treated as a hard experimental failure rather than guessed around.
	source_game.copy_to(ghost)
	var ghost_signature = _state_signature(ghost)
	if not _copy_matches(source_signature, ghost_signature):
		ghost.free()
		return {
			"ok": false,
			"error": "copy verification failed",
			"source_signature": source_signature,
			"ghost_signature": ghost_signature,
		}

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
		"source_signature": source_signature,
		"ghost_signature": _state_signature(ghost),
	}
	ghost.free()

	var source_after = _state_signature(source_game)
	if to_json(source_after) != to_json(source_signature):
		return {
			"ok": false,
			"error": "live source mutated during ghost simulation",
			"source_before": source_signature,
			"source_after": source_after,
		}
	return result


func _fighter_contract(fighter, label: String) -> Dictionary:
	for property_name in REQUIRED_FIGHTER_PROPERTIES:
		if not _has_property(fighter, property_name):
			return _check(false, "%s missing fighter property: %s" % [label, property_name])
	return _check(true, "%s fighter contract available" % label)


func _state_signature(target_game) -> Dictionary:
	if target_game == null:
		return {}
	var p1 = _read(target_game, "p1", null)
	var p2 = _read(target_game, "p2", null)
	return {
		"tick": int(_read(target_game, "current_tick", -999999)),
		"p1": _fighter_signature(p1),
		"p2": _fighter_signature(p2),
		"objects": _object_count(target_game),
	}


func _fighter_signature(fighter) -> Dictionary:
	if fighter == null:
		return {}
	var pos = fighter.get_pos() if fighter.has_method("get_pos") else Vector2.ZERO
	return {
		"hp": int(_read(fighter, "hp", -1)),
		"x": int(pos.x),
		"y": int(pos.y),
	}


func _object_count(target_game) -> int:
	var objects = _read(target_game, "objects", [])
	if not (objects is Array):
		return -1
	var count = 0
	for obj in objects:
		if obj != null and is_instance_valid(obj) and not bool(_read(obj, "disabled", false)):
			count += 1
	return count


func _copy_matches(source_signature: Dictionary, ghost_signature: Dictionary) -> bool:
	return to_json(source_signature) == to_json(ghost_signature)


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


func _check(ok: bool, reason: String) -> Dictionary:
	return {"ok": ok, "reason": reason}


func _unsupported(reason: String, checks: Array = []) -> Dictionary:
	return {"supported": false, "reason": reason, "checks": checks}


func _has_property(target, property_name: String) -> bool:
	if target == null:
		return false
	for info in target.get_property_list():
		if str(info.get("name", "")) == property_name:
			return true
	return false


func _read(target, property_name: String, fallback):
	if target == null:
		return fallback
	for info in target.get_property_list():
		if str(info.get("name", "")) == property_name:
			return target.get(property_name)
	return fallback
