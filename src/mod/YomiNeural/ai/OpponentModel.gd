extends Reference

const BUCKETS := ["block", "attack", "movement", "grab", "jump", "burst", "other"]
const SMOOTHING := 1.0

var global_counts := {}
var distance_counts := {}
var transition_counts := {}
var last_bucket := ""


func _init() -> void:
	global_counts = _empty_counts()
	distance_counts = {
		"close": _empty_counts(),
		"mid": _empty_counts(),
		"far": _empty_counts(),
	}
	for bucket in BUCKETS:
		transition_counts[bucket] = _empty_counts()


func observe(action_name: String, category: String = "", distance: float = -1.0) -> void:
	var normalized = action_name.strip_edges().to_lower()
	# Continue/Wait are mostly engine continuation states, not choices. Counting
	# them all made long animations teach the model that the opponent was ~90%
	# "other". They only count from someone who was free to act.
	var passive = normalized in ["continue", "continueauto", "wait", "hold", "fall", ""]
	if passive and category != "idle":
		return
	var bucket = "other" if passive else _bucket(action_name, "")
	global_counts[bucket] = int(global_counts.get(bucket, 0)) + 1
	if distance >= 0.0:
		var band = _distance_band(distance)
		var local = distance_counts[band]
		local[bucket] = int(local.get(bucket, 0)) + 1
	if last_bucket != "":
		var transitions = transition_counts[last_bucket]
		transitions[bucket] = int(transitions.get(bucket, 0)) + 1
	last_bucket = bucket


func probabilities(distance: float = -1.0) -> Dictionary:
	var counts = global_counts
	if last_bucket != "":
		var transitions = transition_counts[last_bucket]
		if _count_total(transitions) >= 3:
			counts = transitions
		elif distance >= 0.0:
			counts = _distance_or_global(distance)
	elif distance >= 0.0:
		counts = _distance_or_global(distance)
	var denominator = float(_count_total(counts)) + SMOOTHING * float(BUCKETS.size())
	var result = {}
	for bucket in BUCKETS:
		result[bucket] = (float(int(counts.get(bucket, 0))) + SMOOTHING) / denominator
	return result


func snapshot(distance: float = -1.0) -> Dictionary:
	var source = "global"
	if last_bucket != "" and _count_total(transition_counts[last_bucket]) >= 3:
		source = "after:%s" % last_bucket
	elif distance >= 0.0 and _has_local_sample(distance):
		source = "distance:%s" % _distance_band(distance)
	return {
		"global_counts": global_counts.duplicate(true),
		"last_bucket": last_bucket,
		"source": source,
		"probabilities": probabilities(distance),
	}


func _distance_or_global(distance: float) -> Dictionary:
	var local = distance_counts[_distance_band(distance)]
	return local if _count_total(local) >= 3 else global_counts


func _has_local_sample(distance: float) -> bool:
	return _count_total(distance_counts[_distance_band(distance)]) >= 3


func _bucket(action_name: String, category: String) -> String:
	var normalized_category = category.to_lower()
	var value = (category + " " + action_name).to_lower()
	if "burst" in value:
		return "burst"
	if "block" in value or "parry" in value or "guard" in value:
		return "block"
	if "grab" in value or "throw" in value:
		return "grab"
	if "jump" in value:
		return "jump"
	if (
		"dash" in value
		or "walk" in value
		or "move" in value
		or "teleport" in value
		or "roll" in value
		or "slide" in value
		or "step" in value
	):
		return "movement"
	if "cancel" in value or "feint" in value:
		return "other"
	if (
		normalized_category in ["attack", "special", "super"]
		or "attack" in value
		or "strike" in value
		or "slash" in value
		or "kick" in value
		or "punch" in value
		or "shoot" in value
		or "bolt" in value
		or "geyser" in value
		or "conjure" in value
		or "spike" in value
	):
		return "attack"
	# GameHooks only gives us the native action name here. Most remaining
	# non-passive character actions are offensive; treating them as attack is
	# substantially more useful than letting every custom move collapse into
	# "other" forever.
	return "attack" if action_name.strip_edges() != "" else "other"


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
