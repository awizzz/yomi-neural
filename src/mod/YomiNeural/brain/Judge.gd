extends Reference

# Puts a number on a simulated position, in hit points, from one side.

const METER_POINT := 0.32
const BURST := 110.0
const FEINT := 12.0
const AIR_OPTION := 5.0
const TEMPO_PER_TICK := 2.2
const TEMPO_CAP := 18.0
const HURT := 55.0
const CORNER := 26.0
const CORNER_RANGE := 260.0
const SADNESS := 0.5
const KNOCKOUT := 5000.0
const RANGE := 400.0

# [weight of damage dealt, weight of damage taken, pull towards the rival]
const PLAYSTYLES := {
	"balanced": [1.0, 1.0, 12.0],
	"aggressive": [1.15, 0.85, 26.0],
	"mobile": [1.0, 1.05, 4.0],
	"defensive": [0.9, 1.2, -8.0],
}

var _style = PLAYSTYLES["balanced"]


func set_playstyle(name: String) -> void:
	_style = PLAYSTYLES.get(name.strip_edges().to_lower(), PLAYSTYLES["balanced"])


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
	)


func rival_damage(rival) -> float:
	return float(rival.MAX_HEALTH - rival.hp)


# Everything that is good for `fighter`, whoever that is.
func _side(fighter, other, hp_weight: float) -> float:
	var total = float(fighter.hp) * hp_weight
	total += float(fighter.super_meter + fighter.supers_available * fighter.MAX_SUPER_METER) * METER_POINT
	total += min(1, fighter.bursts_available) * BURST
	total += float(fighter.feints) * FEINT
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
