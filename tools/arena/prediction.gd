extends "common.gd"

# Plays random moves with random settings, predicts every exchange in the ghost
# match first, then compares with what the real one did. Also checks that a
# position set aside halfway comes back exactly as it was.

const DIRTY_RUNS := 3

var rng := RandomNumberGenerator.new()


func _ready() -> void:
	read_options()
	yield(get_tree(), "idle_frame")
	rng.seed = 7
	var first = int(options.get("first", "0"))
	var turns = 0
	var wrong = 0
	var lost = 0
	for index in range(first, first + int(options.get("matches", "5"))):
		var pair = pairing(index + CHARACTERS.size())
		var game = start_match(pair[0], pair[1], 1000 + index)
		var ghosts = GhostSimulator.new()
		ghosts.setup(self)
		var viewport = offscreen()
		var settings = MoveSettings.new()
		settings.setup(viewport)
		play_until_turn(game)
		for _turn in range(int(options.get("turns", "40"))):
			if game.game_finished:
				break
			if not ghosts.begin_turn(game):
				print("ERROR ", ghosts.last_error)
				break
			# Other lines first: rewinding has to leave no trace of them.
			for _run in range(DIRTY_RUNS):
				_predict(ghosts, _random_picks(game, settings))
			if not _comes_back(ghosts, settings, _random_picks(game, settings)):
				lost += 1
				print("DIFFERENT after coming back, tick ", game.current_tick)
			var picks = _random_picks(game, settings)
			var expected = _predict(ghosts, picks)
			for id in [1, 2]:
				submit(game, id, picks[id])
			play_until_turn(game)
			turns += 1
			if to_json(expected) != to_json(_describe(game)):
				wrong += 1
				print("DIFFERENT %s %s / %s %s" % [pair[0], picks[1]["name"], pair[1], picks[2]["name"]])
			yield(get_tree(), "idle_frame")
		settings.clear()
		ghosts.release()
		viewport.queue_free()
		game.queue_free()
		yield(get_tree(), "idle_frame")
	print("PREDICTION ", to_json({"turns": turns, "wrong": wrong, "not_brought_back": lost}))
	get_tree().quit()


# Plays `opening`, sets the position aside, wanders off, comes back, then goes
# on. Going on without the detour has to end up in the same place.
func _comes_back(ghosts, settings, opening: Dictionary) -> bool:
	_predict(ghosts, opening)
	if ghosts.work.game_finished or not ghosts.turn_is_open():
		return true
	ghosts.keep()
	var next = _random_picks(ghosts.work, settings)
	var detour = _random_picks(ghosts.work, settings)
	_go_on(ghosts, next)
	var direct = _describe(ghosts.work)
	for _run in range(2):
		ghosts.return_to_kept()
		_go_on(ghosts, detour)
	ghosts.return_to_kept()
	_go_on(ghosts, next)
	return to_json(direct) == to_json(_describe(ghosts.work))


func _go_on(ghosts, picks: Dictionary) -> void:
	for id in [1, 2]:
		ghosts.queue_action(id, picks[id])
	ghosts.advance(400)


func _predict(ghosts, picks: Dictionary) -> Array:
	ghosts.rewind()
	for id in [1, 2]:
		ghosts.queue_action(id, picks[id])
	ghosts.advance(400)
	return _describe(ghosts.work)


func _random_picks(game, settings) -> Dictionary:
	return {1: _random_pick(game.p1, settings), 2: _random_pick(game.p2, settings)}


func _random_pick(fighter, settings) -> Dictionary:
	var legal = catalog.legal_states(fighter)
	var state = null
	var data = null
	if not legal.empty() and rng.randf() < 0.8:
		state = legal[rng.randi() % legal.size()]
		var values = settings.options(fighter, state)
		data = values[rng.randi() % values.size()]
	var extra = settings.default_extra(fighter, state)
	extra["DI"] = {"x": rng.randi_range(-100, 100), "y": rng.randi_range(-100, 100)}
	extra["feint"] = state != null and rng.randf() < 0.3 and state.can_feint()
	return {"name": "Continue" if state == null else state.state_name, "data": data, "extra": extra}


func _describe(game) -> Array:
	var facts = [game.current_tick]
	for fighter in [game.p1, game.p2]:
		var spot = fighter.get_pos()
		var state = fighter.current_state()
		facts.append([
			fighter.hp, spot.x, spot.y, state.state_name, state.current_tick, fighter.super_meter,
			fighter.supers_available, fighter.combo_count, fighter.feints, fighter.busy_interrupt,
		])
	return facts
