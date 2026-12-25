extends "res://yomi_neural_arena/common.gd"

# What is a setup worth? Plays the same scrap with and without it: the setup is
# given for free, both fighters go back to their marks, and rough but sensible
# choices play the rest. Prints one SETUP line each, in hit points, the bars
# still in hand at the end included: some setups eat them.

const Strategist = preload("res://YomiNeural/brain/Strategist.gd")
const TURN_LIMIT := 60
# How much a promising option is preferred. Low is stubborn, high is random.
const SPREAD := 14.0

var brain = Strategist.new()
var rng = RandomNumberGenerator.new()


func _ready() -> void:
	read_options()
	yield(get_tree(), "idle_frame")
	brain.setup(self)
	for setup in options["setups"].split(","):
		var parts = setup.split(":")
		var gains = []
		for trial in range(int(options.get("trials", "80"))):
			var with_it = _scrap(parts[0], parts[1], trial, true)
			yield(get_tree(), "idle_frame")
			var without = _scrap(parts[0], parts[1], trial, false)
			yield(get_tree(), "idle_frame")
			gains.append(with_it - without)
		var mean = 0.0
		for gain in gains:
			mean += gain / gains.size()
		var spread = 0.0
		for gain in gains:
			spread += (gain - mean) * (gain - mean) / max(1, gains.size() - 1)
		print("SETUP %s worth %.0f, give or take %.0f" % [setup, mean, sqrt(spread / gains.size())])
	get_tree().quit()


# Hit points dealt minus hit points taken.
func _scrap(character: String, setup: String, trial: int, with_it: bool) -> float:
	var game = start_match(character, CHARACTERS[trial % CHARACTERS.size()], 100 + trial)
	play_until_turn(game)
	_get_ready(game)
	rng.seed = trial
	var gap = rng.randi_range(110, 380)
	var mark = rng.randi_range(-300, 100)
	if with_it:
		_play_alone(game, setup)
	for fighter in [game.p1, game.p2]:
		fighter.hp = fighter.MAX_HEALTH
		fighter.supers_available = int(options.get("bars", "3"))
		fighter.super_meter = 0
		fighter.set_pos(mark if fighter == game.p1 else mark + gap, 0)
		fighter.set_vel("0", "0")
		fighter.update_data()
	var started = game.current_tick
	var turns = 0
	while (
		game.current_tick - started < int(options.get("ticks", "240"))
		and turns < TURN_LIMIT
		and not game.game_finished
	):
		turns += 1
		var picks = [_choose(game.p1), _choose(game.p2)]
		submit(game, 1, picks[0])
		submit(game, 2, picks[1])
		play_until_turn(game)
	var result = float(game.p1.hp - game.p2.hp) + _bars(game.p1) - _bars(game.p2)
	game.queue_free()
	return result


func _bars(fighter) -> float:
	return brain.judge.reserve(
		fighter.supers_available + float(fighter.super_meter) / fighter.MAX_SUPER_METER
	)


func _get_ready(game) -> void:
	brain.sim.begin_turn(game)
	brain.settings.setup(brain.sim.viewport)
	for id in [1, 2]:
		for name in brain.atlas.pending(brain.sim.base.get_player(id)):
			brain.atlas.measure(brain.sim, id, name, brain.settings)
	brain.sim.end_turn()


func _play_alone(game, setup: String) -> void:
	var fighter = game.p1
	fighter.supers_available = fighter.MAX_SUPERS
	var state = fighter.state_machine.get_state(setup)
	submit(game, 1, {
		"name": setup,
		"data": brain.settings.aimed_value(fighter, state, Vector2(1, -0.4).normalized()),
		"extra": brain.reflexes.plain_extra(fighter),
	})
	submit(game, 2, brain.reflexes.hold(game.p2))
	play_until_turn(game)
	for _wait in range(12):
		if not fighter.busy_interrupt:
			return
		submit(game, 1, brain.reflexes.hold(fighter))
		submit(game, 2, brain.reflexes.hold(game.p2))
		play_until_turn(game)


func _choose(fighter) -> Dictionary:
	var rival = fighter.opponent
	if (
		fighter.busy_interrupt
		or rival.busy_interrupt
		or fighter.current_state().is_hurt_state
		or not brain.reflexes.incoming(fighter).empty()
	):
		return brain.reflexes.respond(fighter)
	var listed = brain.builder.options(fighter, rival, brain.builder.strikes(fighter, rival), [], 14, 4)
	var total = 0.0
	for option in listed:
		total += exp(option["prior"] / SPREAD)
	var drawn = rng.randf() * total
	for option in listed:
		drawn -= exp(option["prior"] / SPREAD)
		if drawn <= 0.0:
			return option
	return listed[0]
