extends Reference

# Puts a number on a simulated position, in hit points, from one side.

# What the first super bar in reserve is worth, then the second, and so on. Nine
# fit and the rest is lost, so a gauge that fills up is there to be spent.
const BARS := [40.0, 30.0, 20.0, 12.0, 7.0, 4.0, 2.0, 1.0, 0.0]
const BURST := 110.0
const FEINT := 12.0
const AIR_OPTION := 5.0
# Having somewhere else to strike from. In the match this comes from, 14 images
# brought in 9 hits and 398 hit points.
const IMAGE := 25.0
const TEMPO_PER_TICK := 2.2
const TEMPO_CAP := 18.0
const HURT := 55.0
const CORNER := 26.0
const CORNER_RANGE := 260.0
const SADNESS := 0.5
const KNOCKOUT := 5000.0
const RANGE := 400.0
# A simulation finishes combos by instinct. Real ones go further: over five
# recorded matches players took half as much again out of the AI as it had
# expected, and the AI a little more than it had planned.
const TAKEN_BEYOND := 0.45
const DEALT_BEYOND := 0.15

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


func set_playstyle(name: String) -> void:
	_style = PLAYSTYLES.get(name.strip_edges().to_lower(), PLAYSTYLES["balanced"])


# Damage is counted from here on.
func begin_turn(me, rival) -> void:
	_my_hp = int(me.hp)
	_their_hp = int(rival.hp)


func score(me, rival) -> float:
	if me.hp <= 0 or rival.hp <= 0:
		if me.hp <= 0 and rival.hp <= 0:
			return 0.0
		return -KNOCKOUT + rival_damage(rival) if me.hp <= 0 else KNOCKOUT + float(me.hp)
	var gap = abs(float(me.get_pos().x - rival.get_pos().x))
	return (
		_side(me, rival, _style[1])
		- _side(rival, me, _style[0])
		- min(gap, RANGE) / RANGE * _style[2]
		- max(0, _my_hp - me.hp) * TAKEN_BEYOND
		+ max(0, _their_hp - rival.hp) * DEALT_BEYOND
	)


func rival_damage(rival) -> float:
	return float(rival.MAX_HEALTH - rival.hp)


# Everything that is good for `fighter`, whoever that is.
func _side(fighter, other, hp_weight: float) -> float:
	var total = float(fighter.hp) * hp_weight
	total += reserve(fighter.supers_available + float(fighter.super_meter) / fighter.MAX_SUPER_METER)
	total += min(1, fighter.bursts_available) * BURST
	total += float(fighter.feints) * FEINT
	if fighter.get("after_image_object") != null:
		total += IMAGE
	total += float(fighter.air_movements_left) * AIR_OPTION
	total -= float(max(0, fighter.penalty)) * SADNESS

	var state = fighter.current_state()
	if state.is_hurt_state:
		total -= HURT
	total -= min(TEMPO_CAP, float(ticks_until_free(fighter))) * TEMPO_PER_TICK

	var here = fighter.get_pos()
	var wall_behind = float(fighter.stage_width) - abs(float(here.x))
	var is_cornered = (here.x >= 0) == (here.x > other.get_pos().x)
	if is_cornered and wall_behind < CORNER_RANGE:
		total -= CORNER * (1.0 - wall_behind / CORNER_RANGE)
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


func ticks_until_free(fighter) -> int:
	if fighter.state_interruptable and not fighter.busy_interrupt:
		return 0
	var state = fighter.current_state()
	var left = 0
	var hitstun = state.get("hitstun")
	if hitstun != null:
		left = int(hitstun) - int(state.current_tick) + 1
	elif state.iasa_at >= 0:
		left = int(state.iasa_at) - int(state.current_tick)
	else:
		left = int(state.anim_length) - int(state.current_tick)
	return int(max(0, left)) + int(fighter.hitlag_ticks) + int(fighter.blockstun_ticks)
