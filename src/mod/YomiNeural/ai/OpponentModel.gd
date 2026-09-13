extends Reference

const BUCKETS := ["block", "attack", "movement", "grab", "jump", "burst", "other"]
const SMOOTHING := 1.0

var global_counts := {}
var distance_counts := {}


func _init() -> void:
	global_counts = _empty_counts()
	distance_counts = {
		"close": _empty_counts(),
		"mid": _empty_counts(),
		"far": _empty_counts(),
	}


func observe(action_name: String, category: String = "", distance: float = -1.0) -> void:
	var bucket = _bucket(action_name, category)
	global_counts[bucket] = int(global_counts.get(bucket, 0)) + 1
	if distance >= 0.0:
		var band = _distance_band(distance)
		var local = distance_counts[band]
		local[bucket] = int(local.get(bucket, 0)) + 1


func probabilities(distance: float = -1.0) -> Dictionary:
	var counts = global_counts
	if distance >= 0.0:
		var local = distance_counts[_distance_band(distance)]
		if _count_total(local) >= 3:
			counts = local
	var denominator = float(_count_total(counts)) + SMOOTHING * float(BUCKETS.size())
	var result = {}
	for bucket in BUCKETS:
		result[bucket] = (float(int(counts.get(bucket, 0))) + SMOOTHING) / denominator
	return result


func snapshot(distance: float = -1.0) -> Dictionary:
	return {
		"global_counts": global_counts.duplicate(true),
		"probabilities": probabilities(distance),
		"distance_band": _distance_band(distance) if distance >= 0.0 else "global",
	}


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
	if "dash" in value or "walk" in value or "move" in value or "teleport" in value:
		return "movement"
	if (
		category.to_lower() == "attack"
		or "attack" in value
		or "strike" in value
		or "slash" in value
		or "kick" in value
		or "punch" in value
		or "shoot" in value
	):
		return "attack"
	return "other"


func _distance_band(distance: float) -> String:
	if distance < 80.0:
		return "close"
	if distance < 220.0:
		return "mid"
	return "far"


func _empty_counts() -> Dictionary:
	var result = {}
	for bucket in BUCKETS:
		result[bucket] = 0
	return result


func _count_total(counts: Dictionary) -> int:
	var total = 0
	for bucket in BUCKETS:
		total += int(counts.get(bucket, 0))
	return total
