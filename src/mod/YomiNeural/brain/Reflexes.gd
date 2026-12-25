extends Reference

# Cheap, sensible choices for both sides once a simulation is past the pair of
# actions being tested: finish the combo, punish what is punishable, block what
# is coming. Without them every simulation would stop at the first contact and
# a blocked or whiffed attack would look free.

const COMBO_REPEAT_COST := 18.0
const THROW_DAMAGE := 100.0
const PROJECTILE_REACH := 130.0
const PROMISE_WEIGHT := 0.8
const CHASE_REACH := 95.0
const FASTEST_STRIKE := 5
const FOLLOW_UPS := 4
const SHORTEST_FOLLOW_UP := 20.0
const STRIKING_DISTANCE := 32.0
const OTHERS_KEPT := 3
const LENIENCE := 24.0
const DOUBT_COST := 25.0
# Costs a bar and lets a hit be followed by anything.
const CANCEL := "InstantCancel"

# After respond(): the strikes that came close to being chosen, ready to play.
var other_strikes := []
# Where the rival is expected to send themselves when hit: their id, then [x, y].
var rival_id := 0
var rival_di := []

var catalog = null
var settings = null
var atlas = null
var judge = null
var combos = null
var switches = null


func setup(next_catalog, next_settings, next_atlas, next_judge, next_combos, next_switches) -> void:
	catalog = next_catalog
	settings = next_settings
	atlas = next_atlas
	judge = next_judge
	combos = next_combos
	switches = next_switches


func respond(fighter) -> Dictionary:
	other_strikes = []
	if fighter.busy_interrupt:
		return hold(fighter)
	var rival = fighter.opponent
	var target = atlas.describe_target(fighter, rival)
	var danger = incoming(fighter)
	var landing = _contact_of_current_move(fighter)
	if not landing.empty() and (danger.empty() or landing[0] <= danger[0]):
		return hold(fighter)
	if rival.busy_interrupt:
		var time_left = judge.ticks_until_free(rival)
		var strike = best_strike(fighter, target, time_left)
		var approach = chase(fighter, target, time_left)
		if not approach.empty():
			other_strikes.append(approach)
		if strike.empty():
			strike = approach
		if not strike.empty() and (danger.empty() or strike["contact"] < danger[0]):
			return strike
	if not danger.empty():
		return defend(fighter, danger)
	return hold(fighter)


func hold(fighter) -> Dictionary:
	return {"name": "Continue", "data": null, "extra": plain_extra(fighter)}


# Nudges away from the attacker by default: it is what shortens most combos.
func plain_extra(fighter) -> Dictionary:
	var di = [-100, 0]
	if fighter.id == rival_id and not rival_di.empty():
		di = rival_di
	var extra = switches.instinct(fighter)
	extra["DI"] = {"x": int(di[0] * fighter.get_opponent_dir()), "y": int(di[1])}
	extra["reverse"] = false
	extra["feint"] = false
	extra["prediction"] = -1
	return extra


# The most rewarding move that connects before the rival can act again.
func best_strike(fighter, target: Dictionary, deadline: int) -> Dictionary:
	var found = []
	for spot in catalog.spots(fighter):
		var seen = target
		if not spot.empty():
			seen = atlas.describe_target(fighter, fighter.opponent, 0, spot)
		for state in catalog.legal_states(fighter, spot):
			var info = atlas.entry(fighter, state.state_name)
			if not atlas.can_hit(info):
				continue
			var contact = atlas.first_contact(info, seen)
			if contact.empty() or contact[0] > deadline:
				continue
			var value = strike_value(fighter, state, info, contact)
			if value > 0.0:
				found.append([value, state, contact[0], spot])
	if found.empty():
		return {}
	found.sort_custom(self, "_by_first")
	for item in found.slice(1, min(OTHERS_KEPT, found.size() - 1)) if found.size() > 1 else []:
		other_strikes.append(_strike(fighter, item))
	return _strike(fighter, found[0])


# What could come next against a rival who cannot act: every strike that connects
# in time, those that only just miss on paper (the atlas is a rough guide, a
# simulation will tell), and a way to follow a rival sent flying.
func next_hits(fighter, count: int) -> Array:
	var target = atlas.describe_target(fighter, fighter.opponent)
	var deadline = judge.ticks_until_free(fighter.opponent)
	var found = []
	for spot in catalog.spots(fighter):
		var seen = target
		if not spot.empty():
			seen = atlas.describe_target(fighter, fighter.opponent, 0, spot)
		var easier = seen.duplicate()
		easier["half_width"] += LENIENCE
		easier["half_height"] += LENIENCE
		for state in catalog.legal_states(fighter, spot):
			var info = atlas.entry(fighter, state.state_name)
			if not atlas.can_hit(info):
				continue
			var contact = atlas.first_contact(info, seen)
			var doubt = 0.0
			if contact.empty() or contact[0] > deadline:
				contact = atlas.first_contact(info, easier)
				doubt = DOUBT_COST
			if contact.empty() or contact[0] > deadline + 3:
				continue
			var value = strike_value(fighter, state, info, contact) - doubt
			if value > 0.0:
				found.append([value, state, contact[0], spot])
	found.sort_custom(self, "_by_first")
	var hits = []
	for item in found.slice(0, min(count, found.size()) - 1) if not found.empty() else []:
		hits.append(_strike(fighter, item))
	var approach = chase(fighter, target, deadline)
	if not approach.empty():
		hits.append(approach)
	for state in catalog.legal_states(fighter):
		if state.state_name == CANCEL:
			hits.append({"name": CANCEL, "data": null, "extra": plain_extra(fighter)})
	return hits


# Moves that hit nobody but leave the fighter in a good place to hit from while
# the rival is still helpless: dashes, jumps, teleports, hooks. A move with a
# wheel can stop in front of them or go past.
func follow_ups(fighter) -> Array:
	var target = atlas.describe_target(fighter, fighter.opponent)
	var deadline = judge.ticks_until_free(fighter.opponent)
	var found = []
	for state in catalog.legal_states(fighter):
		if state.type == CharacterState.ActionType.Defense or state.state_name == CANCEL:
			continue
		var info = atlas.entry(fighter, state.state_name)
		if info.empty() or atlas.can_hit(info) or info["free_at"] + FASTEST_STRIKE > deadline:
			continue
		var travel = Vector2(info["path_x"][-1], info["path_y"][-1])
		var reach = travel.length()
		if reach < SHORTEST_FOLLOW_UP:
			continue
		var goal = atlas.target_after(target, info["free_at"])
		var price = info["free_at"] * 1.5 + judge.price(fighter, bars_used(state))
		var ends = [travel]
		if info["aimed"]:
			ends = []
			for side in [-STRIKING_DISTANCE, STRIKING_DISTANCE]:
				var to = goal + Vector2(side, 0)
				ends.append(to.normalized() * min(to.length(), reach))
		for end in ends:
			if goal.distance_to(end) > CHASE_REACH:
				continue
			var aim = end / reach
			found.append([-goal.distance_to(end) - price, {
				"name": state.state_name,
				"data": settings.aimed_value(
					fighter, state, Vector2(aim.x * fighter.get_opponent_dir(), aim.y)
				),
				"extra": plain_extra(fighter),
				"contact": info["free_at"] + FASTEST_STRIKE,
			}])
	found.sort_custom(self, "_by_first")
	var moves = []
	for item in found.slice(0, min(FOLLOW_UPS, found.size()) - 1) if not found.empty() else []:
		moves.append(item[1])
	return moves


# A way to follow a rival who was sent out of reach: the quickest move that
# ends close enough to hit them before they recover.
func chase(fighter, target: Dictionary, deadline: int) -> Dictionary:
	var best = {}
	var best_cost = CHASE_REACH
	for state in catalog.legal_states(fighter):
		if state.type != CharacterState.ActionType.Movement:
			continue
		var info = atlas.entry(fighter, state.state_name)
		if info.empty() or atlas.can_hit(info) or info["free_at"] + FASTEST_STRIKE > deadline:
			continue
		var travel = Vector2(info["path_x"][-1], info["path_y"][-1])
		var goal = atlas.target_after(target, info["free_at"])
		# A move with a direction wheel goes where it is pointed.
		if info["aimed"]:
			travel = goal.normalized() * min(goal.length(), travel.length())
		var cost = goal.distance_to(travel) + info["free_at"] * 1.5
		if cost < best_cost and goal.length() > goal.distance_to(travel) + 15.0:
			best_cost = cost
			var aim = Vector2(goal.x * fighter.get_opponent_dir(), goal.y).normalized()
			best = {
				"name": state.state_name,
				"data": settings.aimed_value(fighter, state, aim),
				"extra": plain_extra(fighter),
				"contact": info["free_at"] + FASTEST_STRIKE,
			}
	return best


# `item` is [value, state, ticks to contact, spot].
func _strike(fighter, item: Array) -> Dictionary:
	var spot = item[3]
	var extra = plain_extra(fighter)
	for key in spot.get("extra", {}):
		extra[key] = spot["extra"][key]
	return {
		"name": item[1].state_name,
		"data": settings.aimed_value(
			fighter, item[1], aim_at(fighter, fighter.opponent, spot), facing_from(fighter, spot)
		),
		"extra": extra,
		"contact": item[2],
	}


func _by_first(left: Array, right: Array) -> bool:
	return left[0] > right[0]


func strike_value(fighter, state, info: Dictionary, contact: Array) -> float:
	var value = float(info["damage"])
	if info["throw"]:
		value = max(value, THROW_DAMAGE)
	value = max(value, 12.0)
	value -= float(contact[0]) * 0.8
	value -= judge.price(fighter, bars_used(state))
	value -= float(fighter.combo_moves_used.get(state.state_name, 0)) * COMBO_REPEAT_COST
	return value + combos.promise(fighter, state.state_name) * PROMISE_WEIGHT


# The game keeps the cost of a move in one of two places.
func bars_used(state) -> int:
	var own = state.get("super_level")
	return int(max(state.super_level_, own if own != null else 0))


func aim_at(fighter, rival, spot: Dictionary = {}) -> Vector2:
	var aim = rival.get_hurtbox_center_float() - _center(fighter, spot)
	return aim.normalized() if aim.length() > 1.0 else Vector2(fighter.get_opponent_dir(), 0)


# Same, for a shot that reaches the rival after bouncing off the floor. It
# arrives later than a straight one, which beats a dodge.
func aim_off_the_floor(fighter, rival, spot: Dictionary = {}) -> Vector2:
	var theirs = rival.get_hurtbox_center_float()
	return (Vector2(theirs.x, -theirs.y) - _center(fighter, spot)).normalized()


func facing_from(fighter, spot: Dictionary) -> int:
	if spot.empty():
		return 0
	return 1 if fighter.opponent.get_pos().x >= spot["pos"].x else -1


func _center(fighter, spot: Dictionary) -> Vector2:
	var center = fighter.get_hurtbox_center_float()
	if not spot.empty():
		var here = fighter.get_pos()
		center += Vector2(spot["pos"].x - here.x, spot["pos"].y - here.y)
	return center


# Earliest thing about to hit this fighter: [ticks, damage, is throw, is low].
func incoming(fighter) -> Array:
	var rival = fighter.opponent
	var danger = _contact_of_current_move(rival)
	var here = fighter.get_hurtbox_center_float()
	for object in fighter.objs_map.values():
		if object == null or not is_instance_valid(object) or object == fighter or object == rival:
			continue
		var state = object.current_state()
		if object.disabled or object.id == fighter.id or state == null or not state.has_hitboxes:
			continue
		var offset = here - object.get_center_position_float()
		if abs(offset.x) < PROJECTILE_REACH and abs(offset.y) < PROJECTILE_REACH:
			var wait = 1 + int(offset.length() / 16.0)
			if danger.empty() or wait < danger[0]:
				danger = [wait, 40, false, false]
	return danger


func _contact_of_current_move(attacker) -> Array:
	var state = attacker.current_state()
	if state.is_hurt_state:
		return []
	var info = atlas.current_entry(attacker)
	if not atlas.can_hit(info):
		return []
	var target = atlas.describe_target(attacker, attacker.opponent, attacker.get_facing_int())
	return atlas.first_contact(info, target, int(state.current_tick) + 1)


func defend(fighter, danger: Array) -> Dictionary:
	var options = catalog.legal_states(fighter)
	if danger[2]:
		for name in ["Jump", "DoubleJump", "Roll", "SpotDodge"]:
			for state in options:
				if state.state_name == name:
					return {
						"name": name,
						"data": settings.aimed_value(
							fighter, state, Vector2(-fighter.get_opponent_dir(), -1).normalized()
						),
						"extra": plain_extra(fighter),
					}
	for state in options:
		if state.get("IS_NEW_PARRY") and not state.push:
			return {
				"name": state.state_name,
				"data": block_data(danger[0], danger[3]),
				"extra": plain_extra(fighter),
			}
	return hold(fighter)


func block_data(timing: int, low: bool) -> Dictionary:
	return {
		"Block Height": {"x": 0, "y": 1 if low else 0},
		"Melee Parry Timing": {"count": int(clamp(timing, 1, 20))},
	}
