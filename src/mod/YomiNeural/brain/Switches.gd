extends Reference

# The switches that go with any move: fly this way, push the orb there, armour
# up, juke, pull the hook, set the bomb off... Each character has its own, and
# MoveSettings reads them off the game's panel. This keeps track of which ones
# pay, and flips the obvious ones when an exchange is finished by instinct.

# Trials a switch is worth before its own record speaks for it.
const DOUBT := 3.0
const HOPE := 14.0
const LARGEST_LESSON := 150.0
# Below this it is left alone, bar one time in ten.
const HOPELESS := -15.0
const SECOND_CHANCE := 0.1
const NEAR_BOMB := 70.0
const ORB_ARRIVED := 25.0

var settings = null
var rng = RandomNumberGenerator.new()

# Character -> what the switch does -> [trials, hit points gained in all].
var _records := {}


func setup(next_settings) -> void:
	settings = next_settings


# What can be flipped along with `state` now, the most promising first. Each is
# {"label", "extra"}, with only the keys that differ from the panel's defaults.
func choices(fighter, state, flipped: Dictionary = {}) -> Array:
	var variants = settings.extra_variants(fighter, state)
	var base = variants[0]
	var found = []
	for index in range(1, variants.size()):
		var changes = {}
		for key in variants[index]:
			if to_json(variants[index][key]) != to_json(base.get(key)):
				changes[key] = variants[index][key]
		# Already part of the option being varied.
		var news = false
		for key in changes:
			news = news or to_json(changes[key]) != to_json(flipped.get(key))
		if news:
			var label = label_of(changes, fighter.get_opponent_dir())
			var promise = _promise(fighter, label)
			if promise > HOPELESS or rng.randf() < SECOND_CHANCE:
				found.append({"label": label, "extra": changes, "promise": promise})
	found.sort_custom(self, "_by_promise")
	return found


func learn(fighter, label: String, gain: float) -> void:
	var known = _records_of(fighter)
	if not known.has(label):
		known[label] = [0.0, 0.0]
	known[label][0] += 1.0
	known[label][1] += clamp(gain, -LARGEST_LESSON, LARGEST_LESSON)


# The same thing whichever side the fighter is on: x > 0 is towards the rival.
func label_of(changes: Dictionary, towards: int) -> String:
	var parts = []
	var keys = changes.keys()
	keys.sort()
	for key in keys:
		var value = changes[key]
		if value is Dictionary and value.has("x"):
			value = Vector2(value["x"] * towards, value.get("y", 0))
			value = value.normalized().snapped(Vector2(0.5, 0.5)) if value.length() > 0.01 else Vector2()
			parts.append("%s %s %s" % [key, value.x, value.y])
		else:
			parts.append("%s %s" % [key, str(value)])
	return PoolStringArray(parts).join(", ")


# Things out on the stage that a player would work without a second thought.
# Called for every fighter at every turn of every line played out: no panels.
func instinct(fighter) -> Dictionary:
	var extra = {}
	if fighter.busy_interrupt or fighter.current_state().is_hurt_state:
		return extra
	var rival = fighter.opponent
	var orb = _thing(fighter, "orb_projectile")
	if orb != null and not orb.get("locked"):
		extra["orb_push"] = _compass(_gap(orb, rival), ORB_ARRIVED)
	var strike = _thing(fighter, "orbital_strike_projectile")
	if strike != null:
		extra["loic_dir"] = {"x": _compass(_gap(strike, rival), ORB_ARRIVED)["x"], "y": 0}
	var grenade = _thing(fighter, "grenade_object")
	if grenade != null and not grenade.get("active") and _gap(grenade, rival).length() < NEAR_BOMB:
		extra["nade_activated"] = true
	var bomb = _thing(fighter, "bomb_projectile")
	if bomb != null and fighter.get("bomb_thrown") and _gap(bomb, rival).length() < NEAR_BOMB:
		extra["explode"] = true
	var gas = _thing(fighter, "gas_bomb_projectile")
	if (
		gas != null
		and _gap(gas, rival).length() < NEAR_BOMB
		and gas.current_state().get("bloom_queued") == false
		and gas.current_state().current_tick > 7
	):
		extra["bloom"] = true
	return extra


func _thing(fighter, variable: String):
	var name = fighter.get(variable)
	if name == null:
		return null
	var object = fighter.obj_from_name(name)
	if object == null or not is_instance_valid(object) or object.disabled:
		return null
	return object


func _gap(object, rival) -> Vector2:
	var here = object.get_pos()
	return rival.get_hurtbox_center_float() - Vector2(here.x, here.y)


# The eight-way wheel closest to a direction.
func _compass(way: Vector2, near: float) -> Dictionary:
	if way.length() < near:
		return {"x": 0, "y": 0}
	var turned = Vector2.RIGHT.rotated(round(way.angle() / (TAU / 8.0)) * TAU / 8.0)
	return {"x": int(round(turned.x)), "y": int(round(turned.y))}


func _promise(fighter, label: String) -> float:
	var record = _records_of(fighter).get(label, [0.0, 0.0])
	return (record[1] + HOPE * DOUBT) / (record[0] + DOUBT)


func _records_of(fighter) -> Dictionary:
	if not _records.has(fighter.filename):
		_records[fighter.filename] = {}
	return _records[fighter.filename]


func _by_promise(left: Dictionary, right: Dictionary) -> bool:
	return left["promise"] > right["promise"]
