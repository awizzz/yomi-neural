extends Reference

const DEFAULT_WEIGHTS := {
	"damage": 1.2,
	"risk": 1.1,
	"kill": 8.0,
	"meter": 0.15,
	"distance": 0.15,
}

var weights := DEFAULT_WEIGHTS.duplicate(true)
var difficulty := "strong"
var playstyle := "balanced"
var mistake_rate := 0.035
var adaptation_strength := 0.75
var top_k := 3
var rng := RandomNumberGenerator.new()
var recent_actions := {"p1": [], "p2": []}
var stagnation_counts := {"p1": 0, "p2": 0}
var last_snapshots := {}


func configure(config: Dictionary) -> void:
	weights = DEFAULT_WEIGHTS.duplicate(true)
	var configured = config.get("weights", {})
	if configured is Dictionary:
		for key in configured.keys():
			weights[key] = configured[key]
	var profiles = load(get_script().resource_path.get_base_dir() + "/DifficultyProfiles.gd").new()
	var profile = profiles.resolve(str(config.get("difficulty", "strong")))
	difficulty = str(profile.get("name", "strong"))
	playstyle = str(config.get("playstyle", "balanced")).strip_edges().to_lower()
	if not playstyle in ["balanced", "aggressive", "mobile", "defensive"]:
		playstyle = "balanced"
	mistake_rate = float(profile.get("mistake_rate", 0.035))
	adaptation_strength = float(profile.get("adaptation_strength", 0.75))
	top_k = int(profile.get("top_k", 3))
	var scales = profile.get("weight_scale", {})
	if scales is Dictionary:
		for key in scales.keys():
			if weights.has(key):
				weights[key] = float(weights[key]) * float(scales[key])
	rng.seed = int(config.get("seed", 1337))
	recent_actions = {"p1": [], "p2": []}
	stagnation_counts = {"p1": 0, "p2": 0}
	last_snapshots = {}


func choose(state: Dictionary, actions: Array, prediction: Dictionary = {}) -> Dictionary:
	if actions.empty():
		return {}
	var player_id = str(state.get("self", {}).get("id", "p1"))
	if not recent_actions.has(player_id):
		recent_actions[player_id] = []
		stagnation_counts[player_id] = 0
	_update_tactical_memory(player_id, state)
	var candidates = []
	for action in actions:
		var score = _score(state, action, prediction, player_id)
		candidates.append({
			"name": action.get("name", ""),
			"category": action.get("category", ""),
			"score": score,
			"startup": action.get("startup"),
			"damage": action.get("damage"),
			"range": action.get("range"),
			"repeat_count": _trailing_repeat_count(player_id, str(action.get("name", "")).to_lower()),
			"stagnation": int(stagnation_counts.get(player_id, 0)),
		})
	candidates.sort_custom(self, "_candidate_before")
	var selected_index = _select_candidate_index(candidates)
	var selected_name = str(candidates[selected_index]["name"])
	for action in actions:
		if str(action.get("name", "")) == selected_name:
			_record_action(player_id, selected_name)
			var result = action.duplicate(true)
			result["difficulty"] = difficulty
			result["playstyle"] = playstyle
			result["candidates"] = candidates.slice(0, min(7, candidates.size()) - 1)
			result["stagnation"] = int(stagnation_counts.get(player_id, 0))
			return result
	return actions[0]


func _select_candidate_index(candidates: Array) -> int:
	if candidates.size() <= 1 or mistake_rate <= 0.0 or rng.randf() >= mistake_rate:
		return 0
	var upper = min(max(2, top_k), candidates.size()) - 1
	return rng.randi_range(1, upper)


func _score(state: Dictionary, action: Dictionary, prediction: Dictionary, player_id: String) -> float:
	var me = state.get("self", {})
	var opponent = state.get("opponent", {})
	var distance = _distance(me.get("position", {}), opponent.get("position", {}))
	var damage = float(action.get("damage", 0) if action.get("damage") != null else 0)
	var startup = float(action.get("startup", 18) if action.get("startup") != null else 18)
	var recovery = float(action.get("recovery", 20) if action.get("recovery") != null else 20)
	var reach = float(action.get("range", 0) if action.get("range") != null else 0)
	var category = str(action.get("category", "attack")).to_lower()
	var action_name = str(action.get("name", "")).to_lower()
	var attack_prediction = float(prediction.get("attack", 0.0))
	var block_prediction = float(prediction.get("block", 0.0))
	var movement_prediction = float(prediction.get("movement", 0.0))
	var stagnation = int(stagnation_counts.get(player_id, 0))
	var repeat_count = _trailing_repeat_count(player_id, action_name)

	var score = 0.0
	if category in ["attack", "special", "super"]:
		# Raw hitbox extents are optimistic as a spacing estimate. Use a safety
		# margin so no-mercy does not repeatedly swing at the very edge of a
		# nominal hitbox and whiff forever.
		var effective_reach = (reach * 0.72) if reach > 0 else 72.0
		var outside = max(0.0, distance - effective_reach)
		var hit_probability = 1.0
		if outside > 0.0:
			hit_probability = clamp(1.0 - outside / max(30.0, effective_reach * 0.65), 0.02, 0.82)
		else:
			hit_probability = clamp(1.0 - (distance / max(1.0, effective_reach)) * 0.18, 0.72, 1.0)
		score += damage * hit_probability * float(weights.get("damage", 1.2)) / 18.0
		score += max(-2.5, (18.0 - startup) / 8.0)
		var whiff_risk = outside / max(1.0, effective_reach)
		score -= (whiff_risk * 8.0 + recovery / 90.0) * float(weights.get("risk", 1.1))
		if outside > 0.0:
			score -= min(8.0, 1.5 + outside / 22.0)
		if category == "super":
			score += 0.6
		elif category == "special":
			score += 0.25
		# Repeating an attack is fine while it is changing the position/HP state,
		# but becomes increasingly bad when both fighters are stuck in place.
		if repeat_count > 0:
			score -= float(repeat_count) * _repeat_scale() * 0.45
		if stagnation >= 3:
			score -= min(12.0, float(stagnation - 2) * 0.85 + float(repeat_count) * 2.1)
			if distance > 95.0:
				score -= 2.0
	elif category == "movement":
		score += _movement_score(action_name, distance, attack_prediction, stagnation)
	elif category == "defense":
		score += _defense_score(action_name, distance, attack_prediction)
	elif category == "grab":
		score += 3.0 + block_prediction * 5.0 if distance <= 78.0 else -6.0 - distance / 150.0

	score -= float(action.get("meter_cost", 0)) * float(weights.get("meter", 0.15))
	if damage > 0 and damage >= float(opponent.get("hp", 999999)):
		score += float(weights.get("kill", 8.0))
	if action_name in ["continue", "wait", "hold", "fall"]:
		score -= 2.0 if distance > 120.0 else 0.75

	var opponent_state = str(opponent.get("current_state", "")).to_lower()
	if category in ["attack", "special", "super"] and ("hurt" in opponent_state or "stun" in opponent_state):
		score += 1.4

	score += _prediction_adjustment(category, prediction) * adaptation_strength
	score += _playstyle_adjustment(category, action_name, distance)
	score += float(_stable_name_value(action_name)) / 100000.0
	return score


func _movement_score(action_name: String, distance: float, attack_prediction: float, stagnation: int) -> float:
	var score = 0.0
	var forward = (
		"forward" in action_name
		or "chargedash" in action_name
		or "teleport" in action_name
		or action_name.begins_with("airdash")
	)
	var evasive = "back" in action_name or "roll" in action_name
	if distance > 320.0:
		score += 5.0 if forward else 1.5
	elif distance > 190.0:
		score += 3.0 if forward else 1.0
	elif distance < 95.0:
		score += attack_prediction * 3.0 if evasive else -0.5
	else:
		score += 0.8
	if "teleport" in action_name:
		score += 0.7
	if stagnation >= 3:
		var breaker = min(10.0, 2.5 + float(stagnation - 2) * 1.1)
		score += breaker if forward else breaker * 0.45
	return score


func _defense_score(action_name: String, distance: float, attack_prediction: float) -> float:
	var score = attack_prediction * 7.0
	if distance > 180.0:
		score -= 3.0
	elif distance < 110.0:
		score += 0.7
	if "parry" in action_name:
		score += attack_prediction * 4.0
	if "burst" in action_name:
		score -= 1.5
	return score


func _playstyle_adjustment(category: String, action_name: String, distance: float) -> float:
	match playstyle:
		"aggressive":
			if category in ["attack", "special", "super", "grab"]:
				return 1.2
			if category == "defense":
				return -0.5
		"mobile":
			if category == "movement":
				return 2.0 if distance > 130.0 else 0.8
			if "dash" in action_name or "teleport" in action_name:
				return 1.0
		"defensive":
			if category == "defense":
				return 2.0
			if category == "movement":
				return 0.5
	return 0.0


func _prediction_adjustment(category: String, prediction: Dictionary) -> float:
	if prediction.empty():
		return 0.0
	var attack = float(prediction.get("attack", 0.0))
	var block = float(prediction.get("block", 0.0))
	var movement = float(prediction.get("movement", 0.0))
	if category == "defense":
		return attack * 2.0
	if category == "grab":
		return block * 2.4
	if category in ["attack", "special", "super"]:
		return movement * 0.7 - block * 0.5
	if category == "movement":
		return attack * 0.4
	return 0.0


func _update_tactical_memory(player_id: String, state: Dictionary) -> void:
	var me = state.get("self", {})
	var opponent = state.get("opponent", {})
	var me_pos = me.get("position", {})
	var opp_pos = opponent.get("position", {})
	var snapshot = {
		"self_x": int(me_pos.get("x", 0)),
		"self_y": int(me_pos.get("y", 0)),
		"opp_x": int(opp_pos.get("x", 0)),
		"opp_y": int(opp_pos.get("y", 0)),
		"self_hp": int(me.get("hp", 0)),
		"opp_hp": int(opponent.get("hp", 0)),
	}
	if last_snapshots.has(player_id):
		var previous = last_snapshots[player_id]
		var moved = (
			abs(int(previous.get("self_x", 0)) - int(snapshot["self_x"]))
			+ abs(int(previous.get("self_y", 0)) - int(snapshot["self_y"]))
			+ abs(int(previous.get("opp_x", 0)) - int(snapshot["opp_x"]))
			+ abs(int(previous.get("opp_y", 0)) - int(snapshot["opp_y"]))
		)
		var hp_changed = (
			int(previous.get("self_hp", 0)) != int(snapshot["self_hp"])
			or int(previous.get("opp_hp", 0)) != int(snapshot["opp_hp"])
		)
		if moved <= 4 and not hp_changed:
			stagnation_counts[player_id] = int(stagnation_counts.get(player_id, 0)) + 1
		else:
			stagnation_counts[player_id] = 0
	last_snapshots[player_id] = snapshot


func _record_action(player_id: String, action_name: String) -> void:
	var normalized = action_name.to_lower()
	if normalized in ["continue", "continueauto", "wait", "hold", "fall"]:
		return
	var history = recent_actions.get(player_id, [])
	history.append(normalized)
	while history.size() > 8:
		history.pop_front()
	recent_actions[player_id] = history


func _trailing_repeat_count(player_id: String, action_name: String) -> int:
	if action_name == "" or action_name in ["continue", "continueauto", "wait", "hold", "fall"]:
		return 0
	var history = recent_actions.get(player_id, [])
	var count = 0
	for i in range(history.size() - 1, -1, -1):
		if str(history[i]) != action_name:
			break
		count += 1
	return count


func _repeat_scale() -> float:
	match difficulty:
		"no-mercy":
			return 2.7
		"monster":
			return 2.0
		"strong":
			return 1.2
		_:
			return 0.55


func _candidate_before(a: Dictionary, b: Dictionary) -> bool:
	if abs(float(a["score"]) - float(b["score"])) < 0.000001:
		return str(a["name"]) < str(b["name"])
	return float(a["score"]) > float(b["score"])


func _stable_name_value(value: String) -> int:
	var total = 0
	for i in range(value.length()):
		total = (total * 31 + value.ord_at(i)) % 997
	return total


func _distance(a: Dictionary, b: Dictionary) -> float:
	var dx = float(a.get("x", 0)) - float(b.get("x", 0))
	var dy = float(a.get("y", 0)) - float(b.get("y", 0))
	return sqrt(dx * dx + dy * dy)
