extends Reference

const BUCKETS := ["block", "attack", "movement", "grab", "jump", "burst", "other"]
var counts := {}


func _init() -> void:
	for bucket in BUCKETS:
		counts[bucket] = 0


func observe(action_name: String, category: String) -> void:
	var bucket = _bucket(action_name, category)
	counts[bucket] = int(counts.get(bucket, 0)) + 1


func probabilities() -> Dictionary:
	var total = BUCKETS.size()
	for bucket in BUCKETS:
		total += int(counts.get(bucket, 0))
	var result = {}
	for bucket in BUCKETS:
		result[bucket] = float(int(counts.get(bucket, 0)) + 1) / float(total)
	return result


func _bucket(action_name: String, category: String) -> String:
	var value = (category + " " + action_name).to_lower()
	if "burst" in value:
		return "burst"
	if "block" in value or "parry" in value or "guard" in value:
		return "block"
	if "grab" in value or "throw" in value:
		return "grab"
	if "jump" in value:
		return "jump"
	if "dash" in value or "walk" in value or "move" in value:
		return "movement"
	if category == "attack":
		return "attack"
	return "other"
