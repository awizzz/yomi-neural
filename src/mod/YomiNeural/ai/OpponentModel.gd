extends Reference

const BUCKETS := ["block", "attack", "movement", "grab", "jump", "burst", "other"]
const SMOOTHING := 1.0
# Exact moves. An old habit fades, and what someone did in a situation only
# counts for much once it has come up a few times: over recorded matches, betting
# on it any sooner lost more hit points than it won.
const FADING := 0.93
const FAVOURITES := 2
const TURNS_TO_TRUST := 30.0
# Where people send themselves when hit, x > 0 being towards the attacker, and
# how many sightings that is worth. Most players keep to one or two directions,
# nearly half never touch the wheel at all.
const USUAL_DI := [[0, 0, 1.4], [-100, 0, 0.6], [0, 100, 0.5], [0, -100, 0.5]]
const SAME_DI := 40.0
const DI_KEPT := 4
# How often people cancel a move they are in the middle of: [cancels, chances].
# Over seven recorded matches it was 5 times out of 41.
const USUAL_CANCELS := [1.0, 8.0]

var global_counts := {}
var distance_counts := {}
var transition_counts := {}
var last_bucket := ""
var moves := {}
var moves_by_situation := {}
var directions := USUAL_DI.duplicate(true)
var cancels := USUAL_CANCELS.duplicate()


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


# Where `rival` stands when choosing: how far, in the air, with me pinned or not.
func situation(rival, me) -> String:
	var gap = abs(float(rival.get_pos().x - me.get_pos().x))
	return "%s %s %s" % [
		_distance_band(gap),
		"air" if rival.get_pos().y < 0 else "ground",
		"pinning" if me.busy_interrupt else "even",
	]


func remember(action_name: String, where: String) -> void:
	for name in moves:
		moves[name] *= FADING
	moves[action_name] = float(moves.get(action_name, 0.0)) + 1.0
	if not moves_by_situation.has(where):
		moves_by_situation[where] = {}
	var here = moves_by_situation[where]
	here[action_name] = int(here.get(action_name, 0)) + 1


# `x` is relative to the attacker, like in USUAL_DI.
func remember_di(x: float, y: float) -> void:
	var seen = Vector2(x, y)
	for known in directions:
		known[2] *= FADING
	for known in directions:
		if seen.distance_to(Vector2(known[0], known[1])) < SAME_DI:
			known[2] += 1.0
			return
	directions.append([int(x), int(y), 1.0])


func remember_cancel(did: bool) -> void:
	cancels[1] += 1.0
	if did:
		cancels[0] += 1.0


# [x, y, chance], most likely first.
func expected_di() -> Array:
	var ranked = directions.duplicate(true)
	ranked.sort_custom(self, "_by_sightings")
	ranked = ranked.slice(0, DI_KEPT - 1)
	var total = 0.0
	for known in ranked:
		total += known[2]
	for known in ranked:
		known[2] /= total
	return ranked


func _by_sightings(left: Array, right: Array) -> bool:
	return left[2] > right[2]


# {"favourites": moves to always be ready for, "shares": how often each move came
# in this situation, "trust": how much to rely on that, from 0 to 1}
func recall(where: String) -> Dictionary:
	var ranked = []
	for name in moves:
		if moves[name] >= 1.0:
			ranked.append([moves[name], name])
	ranked.sort_custom(self, "_by_count")
	var favourites = []
	for item in ranked.slice(0, min(FAVOURITES, ranked.size()) - 1) if not ranked.empty() else []:
		favourites.append(item[1])
	var here = moves_by_situation.get(where, {})
	var total = 0.0
	for name in here:
		total += here[name]
	var shares = {}
	for name in here:
		shares[name] = here[name] / total
	return {
		"favourites": favourites,
		"shares": shares,
		"trust": total / (total + TURNS_TO_TRUST),
		"di": expected_di(),
		"cancel": cancels[0] / cancels[1],
	}


func _by_count(left: Array, right: Array) -> bool:
	return left[0] > right[0] if left[0] != right[0] else left[1] < right[1]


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
