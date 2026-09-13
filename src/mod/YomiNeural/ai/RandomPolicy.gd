extends Reference

var rng := RandomNumberGenerator.new()


func configure(config: Dictionary) -> void:
	var seed_value = int(config.get("seed", 1337))
	rng.seed = seed_value


func choose(_state: Dictionary, actions: Array, _prediction: Dictionary = {}) -> Dictionary:
	if actions.empty():
		return {}
	var index = rng.randi_range(0, actions.size() - 1)
	var selected = actions[index].duplicate(true)
	selected["candidates"] = []
	return selected
