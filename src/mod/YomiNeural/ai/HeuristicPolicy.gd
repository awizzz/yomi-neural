extends Reference

var weights := {
	"damage": 1.2,
	"risk": 1.1,
	"kill": 8.0,
	"meter": 0.15,
}
var difficulty := "strong"
var mistake_rate := 0.035
var adaptation_strength := 0.75
var top_k := 3
var rng := RandomNumberGenerator.new()


func configure(config: Dictionary) -> void:
	var configured = config.get("weights", {})
	if configured is Dictionary:
		for key in configured.keys():
			weights[key] = configured[key]
	var profiles = load(get_script().resource_path.get_base_dir() + "/DifficultyProfiles.gd").new()
	var profile = profiles.resolve(str(config.get("difficulty", "strong")))
	difficulty = str(profile.get("name", "strong"))
	mistake_rate = float(profile.get("mistake_rate", 0.035))
	adaptation_strength = float(profile.get("adaptation_strength", 0.75))
	top_k = int(profile.get("top_k", 3))
	var scales = profile.get("weight_scale", {})
	if scales is Dictionary:
		for key in scales.keys():
			if weights.has(key):
				weights[key] = float(weights[key]) * float(scales[key])
	rng.seed = int(config.get("seed", 1337))


func choose(state: Dictionary, actions: Array, prediction: Dictionary = {}) -> Dictionary:
	if actions.empty():
		return {}
	var candidates = []
	for action in actions:
		var score = _score(state, action, prediction)
		candidates.append({"name": action.get("name", ""), "score": score})
	candidates.sort_custom(self, "_candidate_before")
	var selected_index = _select_candidate_index(candidates)
	var selected_name = str(candidates[selected_index]["name"])
	for action in actions:
		if str(action.get("name", "")) == selected_name:
			var result = action.duplicate(true)
			result["difficulty"] = difficulty
			result["candidates"] = candidates.slice(0, min(5, candidates.size()) - 1)
			return result
	return actions[0]


func _select_candidate_index(candidates: Array) -> int:
	if candidates.size() <= 1 or mistake_rate <= 0.0 or rng.randf() >= mistake_rate:
		return 0
	var upper = min(max(2, top_k), candidates.size()) - 1
	return rng.randi_range(1, upper)


func _score(state: Dictionary, action: Dictionary, prediction: Dictionary = {}) -> float:
	var me = state.get("self", {})
	var opponent = state.get("opponent", {})
	var distance = _distance(me.get("position", {}), opponent.get("position", {}))
	var damage = float(action.get("damage", 0) if action.get("damage") != null else 0)
	var startup = float(action.get("startup", 20) if action.get("startup") != null else 20)
	var recovery = float(action.get("recovery", 20) if action.get("recovery") != null else 20)
	var reach = float(action.get("range", 0) if action.get("range") != null else 0)
	var hit_probability = 0.15
	if reach > 0:
		hit_probability = clamp(1.0 - max(0.0, distance - reach) / max(1.0, reach), 0.05, 1.0)
	var score = damage * hit_probability * float(weights.get("damage", 1.2))
	score += max(-2.0, (20.0 - startup) / 10.0)
	var whiff_risk = max(0.0, distance - reach) / max(1.0, distance + 1.0)
	score -= (whiff_risk + recovery / 120.0) * float(weights.get("risk", 1.1)) * 5.0
	score -= float(action.get("meter_cost", 0)) * float(weights.get("meter", 0.15))
	if damage > 0 and damage >= float(opponent.get("hp", 999999)):
		score += float(weights.get("kill", 8.0))
	var category = str(action.get("category", ""))
	if category == "defense" and float(me.get("hp", 1)) / max(1.0, float(me.get("max_hp", 1))) < 0.35:
		score += 1.0
	if category == "movement" and distance > 200:
		score += 0.4
	# Continue/Hold is a valid fallback, but with incomplete runtime metadata it
	# was narrowly outscoring every real move and causing the AI to hold forever.
	# Penalize it only when ranking; if it is the sole legal action it still wins.
	var action_name = str(action.get("name", "")).to_lower()
	if action_name in ["continue", "wait", "hold"]:
		score -= 1.0
	score += _prediction_adjustment(category, prediction) * adaptation_strength
	return score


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
	if category == "attack":
		return movement * 0.7 - block * 0.5
	if category == "movement":
		return attack * 0.4
	return 0.0


func _candidate_before(a: Dictionary, b: Dictionary) -> bool:
	if float(a["score"]) == float(b["score"]):
		return str(a["name"]) < str(b["name"])
	return float(a["score"]) > float(b["score"])


func _distance(a: Dictionary, b: Dictionary) -> float:
	var dx = float(a.get("x", 0)) - float(b.get("x", 0))
	var dy = float(a.get("y", 0)) - float(b.get("y", 0))
	return sqrt(dx * dx + dy * dy)
