extends "common.gd"

# Two AIs, any number of matches, one RESULT line each.

const Players = preload("players.gd")
const TURN_LIMIT := 700


func _ready() -> void:
	read_options()
	yield(get_tree(), "idle_frame")
	get_node("/root/ReplayManager").resimulating = false
	var first = int(options.get("first", "0"))
	for index in range(first, first + int(options.get("matches", "5"))):
		var played = _play(index)
		if played is GDScriptFunctionState:
			yield(played, "completed")
	get_tree().quit()


func _play(index: int):
	var pair = pairing(index)
	# A plays every other match as P2.
	var a = 1 + index % 2
	var b = 3 - a
	var names = {a: pair[0], b: pair[1]}
	var game = start_match(names[1], names[2], 7000 + index)
	var viewport = offscreen()
	var settings = MoveSettings.new()
	settings.setup(viewport)
	var players = {
		a: Players.create(options.get("a", "search:60"), self, settings, 100 + index),
		b: Players.create(options.get("b", "heuristic:no-mercy"), self, settings, 200 + index),
	}
	var thinking = {1: 0, 2: 0}
	var turns = 0
	play_until_turn(game)
	while not game.game_finished and turns < TURN_LIMIT:
		turns += 1
		var gap = distance(game)
		var picks = {}
		var free = {}
		for id in [1, 2]:
			var fighter = game.get_player(id)
			free[id] = not fighter.busy_interrupt and not fighter.current_state().is_hurt_state
			var started = OS.get_ticks_msec()
			picks[id] = players[id].decide(game, id, gap)
			thinking[id] += OS.get_ticks_msec() - started
		if options.has("trace"):
			_print_turn(game, picks)
		for id in [1, 2]:
			submit(game, id, picks[id])
			players[id].saw(picks[3 - id], gap, free[3 - id])
		play_until_turn(game)
		yield(get_tree(), "idle_frame")
	print("RESULT ", to_json({
		"match": index,
		"a": pair[0],
		"b": pair[1],
		"a_hp": game.get_player(a).hp,
		"b_hp": game.get_player(b).hp,
		"turns": turns,
		"ticks": game.current_tick,
		"a_msec_per_turn": thinking[a] / max(1, turns),
		"b_msec_per_turn": thinking[b] / max(1, turns),
	}))
	for id in [1, 2]:
		players[id].release()
	settings.clear()
	viewport.queue_free()
	game.queue_free()
	yield(get_tree(), "idle_frame")


func _print_turn(game, picks: Dictionary) -> void:
	var line = "tick %d  gap %d" % [game.current_tick, distance(game)]
	for id in [1, 2]:
		var fighter = game.get_player(id)
		line += "  |  P%d %d hp  %s%s -> %s %s" % [
			id,
			fighter.hp,
			fighter.current_state().state_name,
			" (busy)" if fighter.busy_interrupt else "",
			picks[id]["name"],
			to_json(picks[id]["data"]) if picks[id]["data"] != null else "",
		]
	print(line)
