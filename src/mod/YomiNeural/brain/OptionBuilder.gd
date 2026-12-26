extends Reference

# Lists what a fighter could reasonably do this turn, with concrete settings
# and a rough idea of how promising each option is. The strategist decides; this
# only makes sure it does not waste its time.

# Directions to be sent in, x > 0 meaning towards the attacker. The first few
# are the ones that usually break a combo.
const DI_WHEEL := [
	[-1, 0], [-0.71, -0.71], [1, 0], [0, 1],
	[0, -1], [-0.71, 0.71], [0.71, -0.71], [0.71, 0.71], [0, 0],
]
const STRIKE_GUESSES := [[0.0, 0.0], [-55.0, 7.0], [45.0, 12.0]]
const VARIANTS_PER_MOVE := 2
# From this many bars on, moves that only cost bars are worth a look.
const PLENTY_OF_BARS := 4
# Other aims to try around the one that looks right.
const TURNS := [0.26, -0.26, 0.52, -0.52]

var catalog = null
var settings = null
var atlas = null
var reflexes = null
var switches = null


func setup(next_catalog, next_settings, next_atlas, next_reflexes, next_switches) -> void:
	switches = next_switches
	catalog = next_catalog
	settings = next_settings
	atlas = next_atlas
	reflexes = next_reflexes


# Moves that could touch the rival, most promising first.
func strikes(fighter, rival) -> Array:
	var found = []
	for spot in catalog.spots(fighter):
		_find_strikes(found, fighter, rival, spot)
	found.sort_custom(self, "_by_value")
	return found


func _find_strikes(found: Array, fighter, rival, spot: Dictionary) -> void:
	var target = atlas.describe_target(fighter, rival, 0, spot)
	for state in catalog.legal_states(fighter, spot):
		var info = atlas.entry(fighter, state.state_name)
		if not atlas.can_hit(info):
			continue
		var best = -1000.0
		var contact = []
		# Where the rival is, or could be a moment later.
		for guess in STRIKE_GUESSES:
			var moved = target.duplicate()
			moved["x"] = target["x"] + guess[0]
			var touch = atlas.first_contact(info, moved)
			if touch.empty():
				continue
			var value = reflexes.strike_value(fighter, state, info, touch) - guess[1]
			if value > best:
				best = value
				contact = touch
		if contact.empty():
			if info.get("aimed", false) and info["reach"] >= abs(target["x"]):
				contact = [max(1, info["startup"]), info["damage"], info["throw"], false]
				best = float(info["damage"]) * 0.5 - 12.0
			elif info["projectile"]:
				contact = [max(1, info["startup"]) + 12, info["damage"], false, false]
				best = 6.0
			else:
				continue
		found.append({"state": state, "info": info, "contact": contact, "value": best, "spot": spot})


# Every option, best guesses first. `own_strikes` and `dangers` come from
# strikes() for each side, `usual_di` from the OpponentModel when it is known
# where this fighter likes to be sent.
func options(
	fighter, rival, own_strikes: Array, dangers: Array, limit: int, directions: int, usual_di := []
) -> Array:
	var list = []
	var hurt = fighter.current_state().is_hurt_state
	if hurt:
		var towards = fighter.get_opponent_dir()
		var wheel = usual_di.duplicate()
		if wheel.empty():
			for index in range(min(directions, DI_WHEEL.size())):
				wheel.append([DI_WHEEL[index][0] * 100, DI_WHEEL[index][1] * 100])
		for index in range(wheel.size()):
			var held = option(fighter, null, null, 60.0 - index, "di")
			held["extra"]["DI"] = {
				"x": int(round(wheel[index][0] * towards)), "y": int(round(wheel[index][1])),
			}
			held["wheel"] = wheel[index]
			if wheel[index].size() > 2:
				held["chance"] = wheel[index][2]
			list.append(held)
	else:
		list.append(option(fighter, null, null, 26.0, "hold"))

	var aim = reflexes.aim_at(fighter, rival)
	var known = {}
	for strike in own_strikes:
		if strike["spot"].empty():
			known[strike["state"].state_name] = true
			_add_strike(list, fighter, strike, aim)
		else:
			_add_strike_from_image(list, fighter, rival, strike)
		if strike["info"].get("bounces", false):
			_add_ricochet(list, fighter, rival, strike)
	for state in catalog.legal_states(fighter):
		if known.has(state.state_name):
			continue
		if state.get("IS_NEW_PARRY"):
			_add_blocks(list, fighter, state, dangers)
		else:
			_add_other(list, fighter, rival, state, dangers, hurt, aim)
	return _rank(list, limit)


func option(fighter, state, data, prior: float, kind: String) -> Dictionary:
	var extra = settings.default_extra(fighter, state)
	var habit = switches.instinct(fighter)
	for key in habit:
		extra[key] = habit[key]
	extra["DI"] = {"x": -100 * fighter.get_opponent_dir(), "y": 0}
	extra["feint"] = state != null and fighter.feints > 0 and state.can_feint()
	return {
		"name": "Continue" if state == null else state.state_name,
		"data": data,
		"extra": extra,
		"prior": prior,
		"kind": kind,
		"state": state,
		# Another way to use a move that may already be listed.
		"way": "",
	}


# Same move with one of the character's switches flipped, best record first.
func switched(fighter, chosen: Dictionary, limit: int) -> Array:
	var result = []
	for choice in switches.choices(fighter, chosen["state"], chosen["extra"]):
		if result.size() >= limit:
			break
		var variant = _copy(chosen)
		for key in choice["extra"]:
			variant["extra"][key] = choice["extra"][key]
		variant["label"] = choice["label"]
		result.append(variant)
	return result


# Same move, other settings: a little higher, a little shorter, the far end of
# the slider... And with the free cancel on or off, or facing the other way.
func retuned(fighter, chosen: Dictionary, limit: int) -> Array:
	var result = []
	var state = chosen["state"]
	if state == null:
		return result
	if state.can_feint():
		var flipped = _copy(chosen)
		flipped["extra"]["feint"] = not chosen["extra"]["feint"]
		result.append(flipped)
	# Striking backwards, for a rival about to end up on the other side.
	if state.reversible and state.flip_allowed() and atlas.can_hit(atlas.entry(fighter, state.state_name)):
		var turned = _copy(chosen)
		turned["extra"]["reverse"] = not chosen["extra"]["reverse"]
		turned["label"] = "reverse"
		result.append(turned)
	var aims = []
	var data = chosen["data"]
	if data is Dictionary and data.has("x") and data.has("y"):
		var aim = Vector2(data["x"], data["y"]) / 100.0
		if aim.length() > 0.05:
			for turn in TURNS:
				aims.append(aim.rotated(turn))
			aims.append(aim * 0.5)
	var found = []
	for value in settings.options(fighter, state, aims) + settings.options(fighter, state):
		var key = to_json(value)
		if key != to_json(data) and not key in found and result.size() < limit:
			found.append(key)
			var variant = _copy(chosen)
			variant["data"] = value
			result.append(variant)
	return result


func _copy(chosen: Dictionary) -> Dictionary:
	var state = chosen["state"]
	var copied = chosen.duplicate()
	copied["extra"] = chosen["extra"].duplicate(true)
	copied["state"] = state
	copied.erase("line")
	copied.erase("label")
	return copied


func _add_strike(list: Array, fighter, strike: Dictionary, aim: Vector2) -> void:
	var state = strike["state"]
	var values = [settings.aimed_value(fighter, state, aim)]
	for value in settings.options(fighter, state, [aim]):
		if to_json(value) != to_json(values[0]):
			values.append(value)
	for index in range(values.size()):
		var added = option(
			fighter, state, values[index], 40.0 + strike["value"] * 0.4 - index * 9.0, "strike"
		)
		added["throw"] = strike["info"]["throw"]
		if "Burst" in state.state_name and fighter.current_state().is_hurt_state:
			added["kind"] = "burst"
		list.append(added)


func _add_strike_from_image(list: Array, fighter, rival, strike: Dictionary) -> void:
	var state = strike["state"]
	var spot = strike["spot"]
	var added = option(fighter, state, settings.aimed_value(
		fighter, state, reflexes.aim_at(fighter, rival, spot), reflexes.facing_from(fighter, spot)
	), 40.0 + strike["value"] * 0.4, "strike")
	for key in spot["extra"]:
		added["extra"][key] = spot["extra"][key]
	added["throw"] = strike["info"]["throw"]
	added["way"] = "image"
	list.append(added)


func _add_ricochet(list: Array, fighter, rival, strike: Dictionary) -> void:
	var state = strike["state"]
	var spot = strike["spot"]
	var added = option(fighter, state, settings.aimed_value(
		fighter, state, reflexes.aim_off_the_floor(fighter, rival, spot), reflexes.facing_from(fighter, spot)
	), 36.0 + strike["value"] * 0.4, "strike")
	for key in spot.get("extra", {}):
		added["extra"][key] = spot["extra"][key]
	# Bullets lean towards the DI of the shooter when they bounce.
	var straight = reflexes.aim_at(fighter, rival, spot) * 100.0
	added["extra"]["DI"] = {"x": int(straight.x), "y": int(straight.y)}
	added["throw"] = false
	added["way"] = "bounce" if spot.empty() else "image bounce"
	list.append(added)


func _add_other(list: Array, fighter, rival, state, dangers: Array, hurt: bool, aim: Vector2) -> void:
	var info = atlas.entry(fighter, state.state_name)
	var prior = 24.0
	var kind = "move"
	if "Burst" in state.state_name:
		prior = 34.0 if hurt else 8.0
		kind = "burst"
	elif atlas.can_hit(info):
		# Swinging at thin air.
		prior = 2.0
		kind = "whiff"
	elif state.type == CharacterState.ActionType.Defense:
		prior = 30.0 if not dangers.empty() else 12.0
		kind = "dodge"
	elif state.type == CharacterState.ActionType.Super:
		prior = 22.0 if fighter.supers_available >= PLENTY_OF_BARS else 10.0
		if state.state_name == reflexes.CANCEL and rival.busy_interrupt:
			prior = 36.0
		kind = "super"
	elif state.type == CharacterState.ActionType.Special:
		prior = 14.0
		kind = "setup"
	var forward = fighter.get_opponent_dir()
	var distance = abs(float(rival.get_pos().x - fighter.get_pos().x))
	var values = settings.options(fighter, state, _travel_aims(forward, aim))
	for index in range(values.size()):
		var lean = 0.0
		if kind == "move" and distance > 230.0:
			lean = 8.0 * _forwardness(values[index], forward)
		list.append(option(fighter, state, values[index], prior + lean - index * 2.5, kind))


func _travel_aims(forward: int, aim: Vector2) -> Array:
	return [
		Vector2(forward, -1).normalized(),
		Vector2(forward, -0.35).normalized(),
		Vector2(-forward, -1).normalized(),
		aim,
		Vector2(0, -1),
		Vector2(forward, 0.5).normalized(),
	]


func _forwardness(value, forward: int) -> float:
	if value is Dictionary:
		if value.has("x"):
			return clamp(float(value["x"]) * forward / 100.0, -1.0, 1.0)
		if value.has("Distance") and value["Distance"] is Dictionary:
			return float(value["Distance"].get("x", 0)) / 100.0
	return 0.0


# One block per height, timed on the most likely hit of that height.
func _add_blocks(list: Array, fighter, state, dangers: Array) -> void:
	if state.push or state.state_name == "ParrySuper":
		list.append(option(fighter, state, reflexes.block_data(8, false), 12.0, "block"))
		return
	var timing = {false: 0, true: 0}
	for danger in dangers:
		var low = bool(danger["contact"][3])
		if not danger["info"]["throw"] and timing[low] == 0:
			timing[low] = danger["contact"][0]
	list.append(option(
		fighter, state, reflexes.block_data(timing[false] if timing[false] > 0 else 8, false),
		44.0 if timing[false] > 0 else 16.0, "block"
	))
	if timing[true] > 0:
		list.append(option(fighter, state, reflexes.block_data(timing[true], true), 40.0, "block"))


# Best first, without letting one move's settings crowd out the other moves.
func _rank(list: Array, limit: int) -> Array:
	list.sort_custom(self, "_by_prior")
	var kept = []
	var spare = []
	var per_name = {}
	for candidate in list:
		var name = candidate["name"] + candidate["way"]
		var count = int(per_name.get(name, 0))
		if kept.size() < limit and (count < VARIANTS_PER_MOVE or candidate["kind"] == "di"):
			per_name[name] = count + 1
			kept.append(candidate)
		else:
			spare.append(candidate)
	for candidate in spare:
		if kept.size() >= limit:
			break
		kept.append(candidate)
	return kept


func _by_value(left: Dictionary, right: Dictionary) -> bool:
	return left["value"] > right["value"]


func _by_prior(left: Dictionary, right: Dictionary) -> bool:
	return left["prior"] > right["prior"]
