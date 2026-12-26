extends "res://yomi_neural_arena/common.gd"

# How do the moves of one character really turn out? Two AIs play on from random
# situations, one of them now and then trying something else than its favourite.
# Prints one DECISION line per choice: what was expected of it and what both had
# gained or lost a little later, in hit points.

const Strategist = preload("res://YomiNeural/brain/Strategist.gd")
const LENGTH := 240
const LATER := 120
const TURN_LIMIT := 200
const EXPLORED := 0.15
const PICKED_FROM := 16

var rng = RandomNumberGenerator.new()


func _ready() -> void:
	read_options()
	yield(get_tree(), "idle_frame")
	var first = int(options.get("first", "0"))
	for trial in range(first, first + int(options.get("trials", "80"))):
		_scrap(options["character"], trial)
		yield(get_tree(), "idle_frame")
	get_tree().quit()


func _scrap(character: String, trial: int) -> void:
	rng.seed = trial
	var rival = CHARACTERS[rng.randi() % CHARACTERS.size()]
	if rng.randf() < 0.4:
		rival = character
	var names = [character, rival] if trial % 2 == 0 else [rival, character]
	var game = start_match(names[0], names[1], trial)
	play_until_turn(game)
	_shuffle(game)
	var brains = {1: _brain(trial), 2: _brain(-trial - 1)}
	var decisions = []
	var history = []
	while (
		game.current_tick < LENGTH + LATER
		and history.size() < TURN_LIMIT
		and not game.game_finished
	):
		history.append([game.current_tick, _worth(game.p1), _worth(game.p2)])
		var picks = {}
		for id in [1, 2]:
			picks[id] = brains[id].decide(game, id)
			var me = game.get_player(id)
			if names[id - 1] != character or me.busy_interrupt or game.current_tick >= LENGTH:
				continue
			if me.current_state().is_hurt_state:
				continue
			if rng.randf() < EXPLORED:
				picks[id] = _another(brains[id], picks[id])
			decisions.append({
				"tick": game.current_tick,
				"id": id,
				"name": picks[id]["name"],
				"rival": names[2 - id],
				"helpless": me.opponent.busy_interrupt,
				"expected": (
					picks[id]["score"]
					- brains[id].lessons.get(picks[id]["name"], 0.0)
					- brains[id].judge.score(me, me.opponent)
				),
			})
		for id in [1, 2]:
			submit(game, id, picks[id])
		play_until_turn(game)
	history.append([game.current_tick, _worth(game.p1), _worth(game.p2)])
	for decision in decisions:
		_report(decision, history)
	for id in brains:
		brains[id].release()
	game.queue_free()


func _brain(brain_seed: int):
	var brain = Strategist.new()
	brain.setup(self)
	brain.simulations_allowed = int(options.get("lines", "60"))
	brain.max_msec = 1 << 30
	brain.frame_msec = 1 << 30
	brain.mixer.rng.seed = brain_seed
	return brain


func _shuffle(game) -> void:
	var mark = rng.randi_range(-700, 700)
	var gap = rng.randi_range(40, 330)
	for fighter in [game.p1, game.p2]:
		fighter.set_pos(int(clamp(mark + (gap if fighter == game.p2 else 0), -1080, 1080)), 0)
		fighter.supers_available = rng.randi_range(0, 6)
		fighter.super_meter = 0
		fighter.bursts_available = rng.randi_range(0, 1)
		fighter.feints = rng.randi_range(0, 2)
		if fighter.get("bullets_left") != null:
			fighter.bullets_left = rng.randi_range(0, 6)


# One of the other options the search took a good look at.
func _another(brain, pick: Dictionary) -> Dictionary:
	var rows = brain._leaders(PICKED_FROM)
	var weights = []
	for column in brain._columns:
		weights.append(brain._answers[column]["weight"])
	var known = []
	for item in brain._rank(rows, brain._complete_grid(rows), weights):
		if item[0] > brain.UNTRIED / 2.0:
			known.append(item)
	if known.empty():
		return pick
	var drawn = known[rng.randi() % known.size()]
	var option = brain._rows[drawn[1]].duplicate()
	option["score"] = drawn[0]
	return option


func _worth(fighter) -> float:
	var judge = Strategist.Judge.new()
	var bars = fighter.supers_available + float(fighter.super_meter) / fighter.MAX_SUPER_METER
	return (
		float(fighter.hp)
		+ judge.reserve(bars)
		+ min(1, fighter.bursts_available) * judge.BURST
		+ fighter.feints * judge.FEINT
		+ judge.things(fighter)
	)


func _report(decision: Dictionary, history: Array) -> void:
	var id = decision["id"]
	var before = null
	var after = history[-1]
	for moment in history:
		if moment[0] == decision["tick"]:
			before = moment
		elif before != null and moment[0] >= decision["tick"] + LATER:
			after = moment
			break
	decision["got"] = (after[id] - before[id]) - (after[3 - id] - before[3 - id])
	print("DECISION ", to_json(decision))
