extends Node

# Runs matches with the game's own engine, without its menus. Started by
# tools/arena.py inside a private copy of the game.

const GhostSimulator = preload("res://YomiNeural/core/GhostSimulator.gd")
const MoveCatalog = preload("res://YomiNeural/core/MoveCatalog.gd")
const MoveSettings = preload("res://YomiNeural/core/MoveSettings.gd")

const CHARACTERS := ["Cowboy", "Ninja", "Wizard", "Robot", "Mutant"]

var catalog = MoveCatalog.new()
var options := {}


func read_options() -> void:
	for argument in OS.get_cmdline_args():
		if argument.begins_with("--") and "=" in argument:
			var pair = argument.substr(2, argument.length()).split("=", true, 1)
			options[pair[0]] = pair[1]


# Every pair of characters in turn: mirrors first, then one apart, and so on.
func pairing(index: int) -> Array:
	var count = CHARACTERS.size()
	return [CHARACTERS[index % count], CHARACTERS[(index / count + index) % count]]


func start_match(p1: String, p2: String, match_seed: int):
	var game = load("res://Game.tscn").instance()
	add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game.start_game(true, {
		"singleplayer": true,
		"selected_characters": {1: {"name": p1}, 2: {"name": p2}},
		"selected_styles": {1: null, 2: null},
		"stage_width": 1100,
		"p2_dummy": false,
		"di_enabled": true,
		"turbo_mode": false,
		"infinite_resources": false,
		"one_hit_ko": false,
		"game_length": 5000,
		"turn_time": 30,
		"burst_enabled": true,
		"frame_by_frame": false,
		"always_perfect_parry": false,
		"char_distance": 200,
		"char_height": 0,
		"clashing_enabled": true,
		"asymmetrical_clashing": false,
		"global_gravity_modifier": "1.0",
		"has_ceiling": true,
		"ceiling_height": 400,
		"prediction_enabled": true,
		"gravity_enabled": true,
		"seed": match_seed,
	})
	return game


func play_until_turn(game) -> void:
	game.p1_turn = false
	game.p2_turn = false
	var ticks = 0
	while ticks < 400 and not game.game_finished and not game.is_waiting_on_player():
		game.tick()
		ticks += 1
	if game.game_finished or not game.is_waiting_on_player():
		return
	# What Game.process_tick() does when a turn opens.
	for _pass in range(2):
		if game.p1.state_interruptable and not game.p1_turn:
			_offer_turn(game, game.p2)
			game.p1_turn = true
		elif game.p2.state_interruptable and not game.p2_turn:
			_offer_turn(game, game.p1)
			game.p2_turn = true


func _offer_turn(game, fighter) -> void:
	var state = fighter.current_state()
	fighter.busy_interrupt = not fighter.state_interruptable and not (
		state.interruptible_on_opponent_turn or fighter.feinting or game.negative_on_hit(fighter)
	)
	if not fighter.busy_interrupt:
		state.on_interrupt()
	fighter.state_interruptable = true


func submit(game, id: int, action: Dictionary) -> void:
	game.get_player(id).on_action_selected(action["name"], action["data"], action["extra"])


func distance(game) -> float:
	var a = game.p1.get_pos()
	var b = game.p2.get_pos()
	return Vector2(a.x, a.y).distance_to(Vector2(b.x, b.y))


func offscreen() -> Viewport:
	var viewport = Viewport.new()
	viewport.render_target_update_mode = Viewport.UPDATE_DISABLED
	add_child(viewport)
	return viewport
