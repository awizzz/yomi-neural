extends Reference

# Puts a number on a simulated position, in hit points, from one side.

# What the first super bar in reserve is worth, then the second, and so on. Nine
# fit and the rest is lost, so a gauge that fills up is there to be spent.
const BARS := [40.0, 30.0, 20.0, 12.0, 7.0, 4.0, 2.0, 1.0, 0.0]
# Reserves that a switch spends: what the full one is worth, and how much of it
# there is. They come back, slowly, so they are not to be burnt for a trifle. Too
# small to be measured in scraps, these are estimates.
const RESERVES := {
	"armor_pips": [25.0, 1.0],
	"juke_pips": [25.0, 6.0],
	"hover_left": [20.0, 1200.0],
	"momentum_stores": [15.0, 1.0],
}
const BURST := 140.0
const FUEL := 20.0
const FEINT := 12.0
const AIR_OPTION := 5.0
# What having something out on the stage is still to bring in, once the exchange
# being played out is over. A simulation stops there, so without this a setup
# looks like a wasted turn. Measured with `tools/arena.py --setups`: 80 scraps
# of 240 ticks with and without each one, then cut by half, because those fighters were clumsy.
const THINGS := {
	"Orb.tscn": 45.0,
	"SparkBomb.tscn": 50.0,
	"orbital_strike.tscn": 50.0,
	"RobotGrenade.tscn": 35.0,
	"AfterImage.tscn": 25.0,
	"1000Cuts.tscn": 20.0,
	"Caltrops.tscn": 20.0,
	"StickyBomb.tscn": 20.0,
}
const TEMPO_PER_TICK := 2.2
const TEMPO_CAP := 18.0
const HURT := 55.0
# How the game pulls down someone who was hit.
const FALL_GRAVITY := 0.25
const FALL_SPEED := 15.0
const LONGEST_FALL := 90
const CORNER := 26.0
const CORNER_RANGE := 260.0
const SADNESS := 0.5
const RANGE := 400.0
# How a lead turns into a win. 210 exchanges from 15 online matches, drawn again
# and again until someone is out, give odds of (mine / theirs) ^ 2.8 with 400 added
# to the health of both. Reserves usually make up 170 of those.
const SWING := 2.8
const CUSHION := 230.0
const LEAST := 40.0
# How often someone does not live through the exchange, by the damage expected.
# From the same matches: an exchange can always turn out far worse than it looks.
const SCARE := 33.0
const DREAD := 0.62

# [weight of damage dealt, weight of damage taken, pull towards the rival]
const PLAYSTYLES := {
	"balanced": [1.0, 1.0, 12.0],
	"aggressive": [1.15, 0.85, 26.0],
	"mobile": [1.0, 1.05, 4.0],
	"defensive": [0.9, 1.2, -8.0],
}

var _style = PLAYSTYLES["balanced"]
var _my_hp := 0
var _their_hp := 0
# Points for a certain win: as many as it takes for a point to be worth about one
# hit point, given where both stand.
var _stake := 1.0


func set_playstyle(name: String) -> void:
	_style = PLAYSTYLES.get(name.strip_edges().to_lower(), PLAYSTYLES["balanced"])


# Damage is counted from here on.
func begin_turn(me, rival) -> void:
	_my_hp = int(me.hp)
	_their_hp = int(rival.hp)
	var mine = max(LEAST, CUSHION + _side(me, rival, float(_my_hp), true))
	var theirs = max(LEAST, CUSHION + _side(rival, me, float(_their_hp), true))
	var odds = _odds(mine, theirs)
	_stake = 2.0 / (SWING * odds * (1.0 - odds) * (1.0 / mine + 1.0 / theirs))


# The chances to win from here, in points. `lasting` leaves out what is over in a
# moment: being hit, being tied up.
func score(me, rival, lasting := false) -> float:
	if me.hp <= 0 or rival.hp <= 0:
		if me.hp <= 0 and rival.hp <= 0:
			return _stake * 0.5
		return 0.0 if me.hp <= 0 else _stake
	var taken = float(_my_hp - me.hp)
	var dealt = float(_their_hp - rival.hp)
	var gap = abs(float(me.get_pos().x - rival.get_pos().x))
	var mine = _side(me, rival, _my_hp - taken * _style[1], lasting)
	mine -= min(gap, RANGE) / RANGE * _style[2]
	var theirs = _side(rival, me, _their_hp - dealt * _style[0], lasting)
	var odds = _odds(max(LEAST, CUSHION + mine), max(LEAST, CUSHION + theirs))
	odds += (1.0 - odds) * _doom(_their_hp, dealt)
	return _stake * odds * (1.0 - _doom(_my_hp, taken))


# The chances to win, from 0 to 1, that so many points stand for.
func odds(points: float) -> float:
	return clamp(points / _stake, 0.0, 1.0)


func _odds(mine: float, theirs: float) -> float:
	return 1.0 / (1.0 + pow(theirs / mine, SWING))


func _doom(hp: int, damage: float) -> float:
	var ratio = hp / (SCARE + DREAD * max(0.0, damage))
	return 1.0 / (1.0 + ratio * ratio)


# Everything that is good for `fighter`, whoever that is.
func _side(fighter, other, hp: float, lasting: bool) -> float:
	var total = hp
	total += reserve(fighter.supers_available + float(fighter.super_meter) / fighter.MAX_SUPER_METER)
	total += min(1, fighter.bursts_available) * BURST
	total += float(fighter.feints) * FEINT
	total += things(fighter)
	total += float(fighter.air_movements_left) * AIR_OPTION
	total -= float(max(0, fighter.penalty)) * SADNESS

	if not lasting:
		if fighter.current_state().is_hurt_state:
			total -= HURT
		total -= min(TEMPO_CAP, float(ticks_until_free(fighter))) * TEMPO_PER_TICK

	var here = fighter.get_pos()
	var wall_behind = float(fighter.stage_width) - abs(float(here.x))
	var is_cornered = (here.x >= 0) == (here.x > other.get_pos().x)
	if is_cornered and wall_behind < CORNER_RANGE:
		total -= CORNER * (1.0 - wall_behind / CORNER_RANGE)
	return total


func things(fighter) -> float:
	var total = 0.0
	for name in RESERVES:
		var left = fighter.get(name)
		if left != null:
			total += RESERVES[name][0] * clamp(float(left) / RESERVES[name][1], 0.0, 1.0)
	var fuel = fighter.get("air_option_bar_max")
	if fuel != null and fuel > 0:
		total += FUEL * clamp(float(fighter.air_option_bar) / fuel, 0.0, 1.0)
	for object in fighter.objs_map.values():
		if object != null and is_instance_valid(object) and object.id == fighter.id and not object.disabled:
			total += THINGS.get(object.filename.get_file(), 0.0)
	return total


# Worth of a number of super bars, part of one included.
func reserve(bars: float) -> float:
	var total = 0.0
	for index in range(BARS.size()):
		total += BARS[index] * clamp(bars - index, 0.0, 1.0)
	return total


# What giving up `level` bars costs this fighter right now.
func price(fighter, level: int) -> float:
	var bars = float(fighter.supers_available)
	return reserve(bars) - reserve(max(0.0, bars - level))


# Someone knocked off their feet cannot do a thing before they hit the ground,
# however long that takes.
func _falls_helpless(state) -> bool:
	if not state.get("knockdown") or state.get("ground_bounced") or state.get("hitbox") == null:
		return false
	return bool(state.hitbox.get("knockdown_extends_hitstun"))


func ticks_until_landing(fighter) -> int:
	var height = -float(fighter.get_pos().y)
	var speed = float(fighter.get_vel().y)
	var ticks = 0
	while height > 0.0 and ticks < LONGEST_FALL:
		speed = min(speed + FALL_GRAVITY, FALL_SPEED)
		height -= speed
		ticks += 1
	return ticks


func ticks_until_free(fighter) -> int:
	if fighter.state_interruptable and not fighter.busy_interrupt:
		return 0
	var state = fighter.current_state()
	var left = 0
	var hitstun = state.get("hitstun")
	if hitstun != null:
		left = int(hitstun) - int(state.current_tick) + 1
		if _falls_helpless(state):
			left = max(left, ticks_until_landing(fighter))
	elif state.iasa_at >= 0:
		left = int(state.iasa_at) - int(state.current_tick)
	else:
		left = int(state.anim_length) - int(state.current_tick)
	return int(max(0, left)) + int(fighter.hitlag_ticks) + int(fighter.blockstun_ticks)
