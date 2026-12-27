extends Reference

# Picks a move by playing it out.
#
# Both players choose at the same time in YOMI, so no move is simply "best":
# each is worth something different against each answer. The strategist fills a
# table "my option x their answer" by simulation, spending its simulations
# where they matter, then plays whatever holds up best.
#
# decide() is a coroutine: it hands the frame back whenever its time slice is
# used up.

const GhostSimulator = preload("../core/GhostSimulator.gd")
const MoveCatalog = preload("../core/MoveCatalog.gd")
const MoveSettings = preload("../core/MoveSettings.gd")
const MoveAtlas = preload("MoveAtlas.gd")
const Judge = preload("Judge.gd")
const ComboBook = preload("ComboBook.gd")
const ComboFinder = preload("ComboFinder.gd")
const Reflexes = preload("Reflexes.gd")
const OptionBuilder = preload("OptionBuilder.gd")
const Mixer = preload("Mixer.gd")
const Switches = preload("Switches.gd")
const Experience = preload("Experience.gd")

const HORIZON := 60
const COMBO_HORIZON := 130
const MAX_FOLLOW_UPS := 9
const MIN_FINALISTS := 4
const MAX_FINALISTS := 44
const SETTLED_BETWEEN := 12
const COUNTERS_TRIED := 6
const SURPRISE := 25.0
const RANKS_SHARPENED := 10
const LINES_SHARPENED := 6
const REFINE_ROUNDS := 3
# The character's switches (fly, orb, armour...) tried on the front runners, and
# the part of the budget that goes into it.
const SWITCHED_ROWS := 3
const SWITCHES_TRIED := 6
const SWITCH_SHARE := 0.2
const SETTINGS_TRIED := 9
const POLISH_SHARE := 0.15
# Leaders in a row that may turn out to be worse than they looked.
const CONFIRMED := 4
# Measured on 1016 actions from 13 online matches: the share that makes forecasts
# closest to what happened, and the most that such a guess can count for.
const TRUST := 0.2
# What each further turn of an exchange is worth next to the one before. In 15
# online matches a knockout that was there at once always came, 7 in 12 one turn
# later, 4 in 9 two turns later, 4 in 19 after that.
const FAITH := 0.6
const LARGEST_HOPE := 600.0
const MINE := 1
const THEIRS := 2
# Working out a combo: answers to be ready for, lines checked against them.
const COMBO_COLUMNS := 4
const COMBOS_CHECKED := 4
# How far to believe that the rival plays perfectly. People do not: on 479 turns
# of 20 online matches, a move picked at 0.4 brought in 20 hit points against what
# they really did, and 27 at 0.1.
const CAUTION := 0.1
const STALE_COST := 3.0
const RECENT_KEPT := 5
const UNTRIED := -100000.0
const MY_DIRECTIONS := 9
const THEIR_DIRECTIONS := 4

# How often a sensible player goes for each kind of answer, before looking at
# the position, and how many of each are worth preparing for.
const ANSWER_SHARES := {
	"strike": 0.45, "block": 0.18, "move": 0.13, "hold": 0.12, "dodge": 0.12,
	"di": 1.0, "burst": 0.2, "setup": 0.04, "super": 0.04, "whiff": 0.02,
}
const ANSWER_QUOTAS := {
	"strike": 3, "block": 1, "move": 1, "hold": 1, "dodge": 1, "di": 3, "burst": 1,
}

var owner_node = null
var sim = GhostSimulator.new()
var catalog = MoveCatalog.new()
var settings = MoveSettings.new()
var atlas = MoveAtlas.new()
var judge = Judge.new()
var combos = ComboBook.new()
var finder = ComboFinder.new()
var reflexes = Reflexes.new()
var switches = Switches.new()
var builder = OptionBuilder.new()
var mixer = Mixer.new()
var experience = Experience.new()

var simulations_allowed := 90
var frame_msec := 12.0
var max_msec := 4500
# What the game's own clock leaves for this turn.
var clock_msec := 1 << 30
var looseness := 8.0
var mistake_rate := 0.0
var drop_rate := 0.0
var habit_weight := 0.5

var last_report := {}
# Whether the rival was in the middle of a move and could have cancelled it.
var rival_could_cancel := false

var my_id := 1
var their_id := 2
var simulations := 0
var _slice_started := 0
var _started := 0
var _aborted := false

var _rows := []
var _answers := []
var _columns := []
var _table := []
# How the best simulation of a cell went on: my follow-ups, each with the ones
# that were nearly picked instead.
var _lines := {}
var _line := []
# When each side first got to choose while the other could not, in that order:
# [whose turn, what the exchange was worth at that point].
var says := []
# The exchange so far: what it is worth, each turn counting less than the one
# before, the last score, and how many turns it took.
var worth := 0.0
var last_score := 0.0
var depth := 0
# What experience adds to each move this turn.
var lessons := {}
var _sharpened := {}
var _thorough := false
var _plan_ahead := {}
var _known_moves := {}
# Kept from one turn to the next, for each side: the rest of the combo under way
# and the last moves played.
var _plans := {1: [], 2: []}
var _recent := {1: [], 2: []}


func setup(next_owner) -> void:
	owner_node = next_owner
	sim.setup(next_owner)
	switches.setup(settings)
	reflexes.setup(catalog, settings, atlas, judge, combos, switches)
	builder.setup(catalog, settings, atlas, reflexes, switches)
	mixer.rng.randomize()


func configure(profile: Dictionary, ai_config: Dictionary = {}) -> void:
	simulations_allowed = int(profile.get("simulations", simulations_allowed))
	max_msec = int(profile.get("max_think_msec", max_msec))
	looseness = float(profile.get("looseness", looseness))
	mistake_rate = float(profile.get("mistake_rate", mistake_rate))
	drop_rate = float(profile.get("drop_rate", drop_rate))
	habit_weight = float(profile.get("habit_weight", habit_weight))
	judge.set_playstyle(str(ai_config.get("playstyle", "balanced")))


func release() -> void:
	settings.clear()
	sim.release()
	_plans = {1: [], 2: []}
	_recent = {1: [], 2: []}


# Returns {"name", "data", "extra", ...}, or an empty dictionary when the turn
# went away in the meantime or the match cannot be simulated (see last_report).
# `habits` and `known_moves` come from the OpponentModel.
func decide(source_game, player_id: int, habits: Dictionary = {}, known_moves: Dictionary = {}):
	my_id = player_id
	their_id = 2 if player_id == 1 else 1
	simulations = 0
	_known_moves = known_moves
	_aborted = false
	_slice_started = OS.get_ticks_usec()
	last_report = {}
	if not sim.begin_turn(source_game):
		last_report = {"error": sim.last_error}
		return {}
	settings.setup(sim.viewport)

	# Only on the first turns of a match, and not counted as thinking time.
	for id in [1, 2]:
		for name in atlas.pending(sim.base.get_player(id)):
			atlas.measure(sim, id, name, settings)
			if is_slice_over():
				yield(owner_node.get_tree(), "idle_frame")
				if not resume():
					return {}
	_started = OS.get_ticks_msec()

	var me = sim.base.get_player(my_id)
	var rival = sim.base.get_player(their_id)
	judge.begin_turn(me, rival)
	lessons = experience.lessons(me, rival)
	var usual_di = known_moves.get("di", [])
	reflexes.rival_id = their_id
	reflexes.rival_di = usual_di[0] if not usual_di.empty() else []
	var my_strikes = builder.strikes(me, rival)
	var their_strikes = builder.strikes(rival, me)
	_rows = builder.options(
		me, rival, my_strikes, their_strikes, _scaled(0.2, 12, 44), MY_DIRECTIONS
	)
	_answers = builder.options(
		rival, me, their_strikes, my_strikes, _scaled(0.17, 10, 34), THEIR_DIRECTIONS, usual_di
	)
	rival_could_cancel = _rival_is_mid_move() and _answers.size() > 1
	_columns = []
	_table = []
	_lines = {}
	_sharpened = {}
	_plan_ahead = {}
	_thorough = false
	for _row in _rows:
		_table.append({})
	_recall_plan(me, rival)
	if _rows.size() > 1:
		var search = _search(me, rival, habits)
		if search is GDScriptFunctionState:
			yield(search, "completed")
		if _aborted:
			return {}
	var choice = _settle()
	sim.end_turn()
	return choice


func _scaled(share: float, low: int, high: int) -> int:
	return int(clamp(simulations_allowed * share, low, high))


# How many answers of a kind to prepare for. A big budget covers twice as many.
func _quota(kind: String) -> int:
	var breadth = clamp(simulations_allowed / 120.0, 1.0, 2.0)
	return int(ceil(float(ANSWER_QUOTAS.get(kind, 0)) * breadth))


func resume() -> bool:
	if not sim.turn_is_current():
		_aborted = true
		return false
	_slice_started = OS.get_ticks_usec()
	return true


func is_out_of_budget() -> bool:
	return simulations >= simulations_allowed or OS.get_ticks_msec() - _started >= min(max_msec, clock_msec)


func is_slice_over() -> bool:
	return OS.get_ticks_usec() - _slice_started >= frame_msec * 1000.0


# --------------------------------------------------------------- searching ---

func _search(me, rival, habits: Dictionary):
	_weigh_answers(habits)
	if rival.busy_interrupt and not me.busy_interrupt:
		return _work_out_combo(me)
	return _compare_answers(me, rival)


# The rival can only take it: what counts is how far the combo goes.
func _work_out_combo(me):
	_columns = range(_answers.size())
	_columns.sort_custom(self, "_by_weight")
	_columns = _columns.slice(0, min(COMBO_COLUMNS, _columns.size()) - 1)
	# The combo is planned against someone who takes it, even when a burst is the
	# single most likely answer. That one is for the check that follows.
	for column in _columns:
		if _answers[column]["kind"] != "burst":
			_columns.erase(column)
			_columns.push_front(column)
			break
	var total = 0.0
	for column in _columns:
		total += _answers[column]["weight"]
	for column in _columns:
		_answers[column]["weight"] /= total
	# Some of the budget is set aside to check the best lines afterwards.
	var others = _columns.size() - 1
	var checked = int(clamp(simulations_allowed * 0.2 / max(1, others), 2, COMBOS_CHECKED))
	var polish = int(simulations_allowed * POLISH_SHARE)
	var reserve = checked * others + polish
	simulations_allowed -= reserve
	var step = finder.search(self, _rows, _answers[_columns[0]])
	if step is GDScriptFunctionState:
		yield(step, "completed")
	simulations_allowed += reserve
	if _aborted:
		return
	for row in finder.lines:
		_table[row][_columns[0]] = finder.lines[row]["score"]
	var finalists = _leaders(checked)
	for row in finalists:
		for column in _columns.slice(1, others) if others > 0 else []:
			_table[row][column] = _simulate(_rows[row], _answers[column])
			if is_slice_over():
				yield(owner_node.get_tree(), "idle_frame")
				if not resume():
					return
	# What was not checked is out of the running.
	for row in range(_rows.size()):
		if not row in finalists:
			_table[row] = {}
		elif finder.lines.has(row):
			_plan_ahead[row] = finder.lines[row]["moves"]
	step = _polish_combo(me, simulations + polish)
	if step is GDScriptFunctionState:
		yield(step, "completed")


func _compare_answers(me, rival):
	# What does each option achieve against the answer to expect first?
	var expected = 0
	for answer in range(_answers.size()):
		if _answers[answer]["weight"] > _answers[expected]["weight"]:
			expected = answer
	_columns = [expected]
	var reference = _passive(_rows)
	var step = null
	if not me.busy_interrupt:
		var jobs = []
		for row in range(_rows.size()):
			jobs.append([row, expected])
		step = _run(jobs)
		if step is GDScriptFunctionState:
			yield(step, "completed")
		if _aborted:
			return
		reference = _leaders(1)[0]

	# And what can they do about the best of them?
	if _answers.size() > 1:
		var jobs = []
		for answer in range(_answers.size()):
			jobs.append([reference, answer])
		step = _run(jobs)
		if step is GDScriptFunctionState:
			yield(step, "completed")
		if _aborted:
			return
		_choose_columns(reference)

	step = _try_switches(me)
	if step is GDScriptFunctionState:
		yield(step, "completed")
	if _aborted:
		return
	step = _compare_finalists(0.65)
	if step is GDScriptFunctionState:
		yield(step, "completed")
	if _aborted:
		return
	step = _refine(me, rival)
	if step is GDScriptFunctionState:
		yield(step, "completed")


func _passive(options: Array) -> int:
	for index in range(options.size()):
		if options[index]["kind"] in ["hold", "di"]:
			return index
	return 0


func _run(jobs: Array):
	for job in jobs:
		if is_out_of_budget():
			return
		if _table[job[0]].has(job[1]):
			continue
		_table[job[0]][job[1]] = _simulate(
			_rows[job[0]], _answers[job[1]], _rows[job[0]].get("line", [])
		)
		_lines[Vector2(job[0], job[1])] = _line
		if is_slice_over():
			yield(owner_node.get_tree(), "idle_frame")
			if not resume():
				return


# How likely each answer is before trying anything: the usual share of its
# kind, corrected by what this opponent tends to do.
func _weigh_answers(habits: Dictionary) -> void:
	var seen = {}
	for answer in _answers:
		var kind = answer["kind"]
		seen[kind] = int(seen.get(kind, 0)) + 1
		var weight = float(ANSWER_SHARES.get(kind, 0.02))
		weight = weight * answer["chance"] if answer.has("chance") else weight / seen[kind]
		if not habits.empty():
			weight *= lerp(1.0, _habit(answer, habits) * 7.0, habit_weight)
		answer["weight"] = weight


# Keeps the answers worth preparing for: per kind, the ones that hurt the
# `reference` row most. A player who sees a strong answer goes for it more often.
func _choose_columns(reference: int) -> void:
	if _rival_is_mid_move():
		_expect_them_to_finish()
		return
	var cells = _table[reference]
	# Whatever turns out to connect counts as an attack, even if it did not look
	# like one from here.
	var harmless = cells.get(_passive(_answers), -INF)
	for answer in range(_answers.size()):
		if not ANSWER_QUOTAS.has(_answers[answer]["kind"]) and cells.get(answer, INF) < harmless - SURPRISE:
			_answers[answer]["kind"] = "strike"
	var ranked = []
	for answer in range(_answers.size()):
		ranked.append([-cells.get(answer, 0.0), answer])
	ranked.sort_custom(self, "_by_first")
	var shares = {}
	for answer in _answers:
		shares[answer["kind"]] = max(shares.get(answer["kind"], 0.0), answer["weight"])
	# The answer every option has already met stays, whatever it does here.
	var taken = {_answers[_columns[0]]["kind"]: 1}
	for answer in _favourites():
		if not answer in _columns:
			var kind = _answers[answer]["kind"]
			taken[kind] = int(taken.get(kind, 0)) + 1
			_columns.append(answer)
	for item in ranked:
		var kind = _answers[item[1]]["kind"]
		if not item[1] in _columns and int(taken.get(kind, 0)) < _quota(kind):
			taken[kind] = int(taken.get(kind, 0)) + 1
			_columns.append(item[1])
	var total = 0.0
	for column in _columns:
		var answer = _answers[column]
		var pull = exp(max(-3.0, (-cells.get(column, 0.0) - ranked[0][0]) / 70.0))
		answer["weight"] = (0.35 + 0.65 * pull) * shares[answer["kind"]] / taken[answer["kind"]]
		total += answer["weight"]
	for column in _columns:
		_answers[column]["weight"] /= total
	_lean_on_memory()
	_columns.sort_custom(self, "_by_weight")


func _rival_is_mid_move() -> bool:
	var rival = sim.base.get_player(their_id)
	return rival.busy_interrupt and not rival.current_state().is_hurt_state


# In the middle of a move the only choice left is to cancel it, which people
# seldom do whatever it would win them.
func _expect_them_to_finish() -> void:
	var held = _passive(_answers)
	var share = float(_known_moves.get("cancel", 0.125))
	_columns = range(_answers.size())
	for answer in _columns:
		_answers[answer]["weight"] = (
			1.0 if _answers.size() == 1
			else 1.0 - share if answer == held
			else share / (_answers.size() - 1)
		)
	_columns.sort_custom(self, "_by_weight")


# What this opponent keeps doing is worth preparing for, even when it looks
# harmless from here.
func _favourites() -> Array:
	var result = []
	for name in _known_moves.get("favourites", []):
		for answer in range(_answers.size()):
			if _answers[answer]["name"] == name:
				result.append(answer)
				break
	return result


# Shifts the weights towards what they did so far in this kind of situation.
func _lean_on_memory() -> void:
	var trust = float(_known_moves.get("trust", 0.0))
	var shares = _known_moves.get("shares", {})
	var twins = {}
	for column in _columns:
		var name = _answers[column]["name"]
		twins[name] = int(twins.get(name, 0)) + 1
	var covered = 0.0
	for name in twins:
		covered += float(shares.get(name, 0.0))
	for column in _columns:
		var name = _answers[column]["name"]
		var seen = float(shares.get(name, 0.0)) / twins[name]
		var weight = _answers[column]["weight"]
		_answers[column]["weight"] = lerp(weight, seen + (1.0 - covered) * weight, trust)


func _by_weight(left: int, right: int) -> bool:
	return _answers[left]["weight"] > _answers[right]["weight"]


func _habit(answer: Dictionary, habits: Dictionary) -> float:
	var name = answer["name"].to_lower()
	var bucket = "attack"
	if "jump" in name:
		bucket = "jump"
	elif "grab" in name or "throw" in name:
		bucket = "grab"
	elif answer["kind"] == "block":
		bucket = "block"
	elif answer["kind"] == "burst":
		bucket = "burst"
	elif answer["kind"] in ["move", "dodge"]:
		bucket = "movement"
	elif answer["kind"] in ["hold", "di"]:
		bucket = "other"
	return float(habits.get(bucket, 1.0 / 7.0))


# Plays the promising rows against every chosen answer, dropping the weakest
# as the picture gets clearer.
func _compare_finalists(share: float):
	var left = simulations_allowed - simulations
	var size = int(clamp(1.7 * left * share / _columns.size(), MIN_FINALISTS, MAX_FINALISTS))
	var contenders = _shortlist(size)
	for index in range(_columns.size()):
		var jobs = []
		for row in contenders:
			jobs.append([row, _columns[index]])
		var step = _run(jobs)
		if step is GDScriptFunctionState:
			yield(step, "completed")
		if _aborted:
			return
		var keep = int(max(MIN_FINALISTS, ceil(contenders.size() * 0.8)))
		contenders = _best_of(contenders, keep)


# The best attackers, plus the guards: those only look good against an attack,
# so the first pass says nothing about them.
func _shortlist(size: int) -> Array:
	var result = []
	var guards = []
	for row in range(_rows.size()):
		if _rows[row]["kind"] in ["block", "dodge", "di", "burst", "hold"]:
			guards.append(row)
	for row in guards:
		if result.size() < size * 0.5 or _rows[row]["kind"] == "di":
			result.append(row)
	for row in _leaders(_rows.size()):
		if result.size() >= size:
			break
		if not row in result:
			result.append(row)
	return result


func _refine(me, rival):
	var steps = ["_sharpen_lines", "_try_variants", "_confirm"]
	if not rival.busy_interrupt:
		steps.push_front("_look_for_counters")
	# The favourite can change along the way, so it may be worth another round.
	for _round in range(REFINE_ROUNDS):
		for name in steps:
			var step = call(name, me)
			if step is GDScriptFunctionState:
				yield(step, "completed")
			if _aborted or is_out_of_budget():
				return
	# Time left: fewer guesses in the table, and follow-ups for every answer.
	_thorough = true
	steps.push_front("_fill_in")
	var before = -1
	while simulations > before:
		before = simulations
		for name in steps:
			var step = call(name, me)
			if step is GDScriptFunctionState:
				yield(step, "completed")
			if _aborted or is_out_of_budget():
				return


# Plays out what was only assumed about the options still in the running.
func _fill_in(_me):
	var jobs = []
	for row in _leaders(SETTLED_BETWEEN):
		for column in _columns:
			if not _table[row].has(column):
				jobs.append([row, column])
	return _run(jobs)


# Nothing is played on the strength of two answers: whatever leads meets the
# others as well, and so does whatever takes its place.
func _confirm(_me):
	for _round in range(CONFIRMED):
		var favourite = _leaders(1)[0]
		var jobs = []
		for column in _columns:
			if not _table[favourite].has(column):
				jobs.append([favourite, column])
		if jobs.empty():
			return
		var step = _run(jobs)
		if step is GDScriptFunctionState:
			yield(step, "completed")
		if _aborted or is_out_of_budget():
			return


# Shows the favourite to the answers that were left out. One that hurts it more
# than anything known so far becomes a column of its own.
func _look_for_counters(_me):
	if _answers.size() <= _columns.size():
		return
	var favourite = _leaders(1)[0]
	var worst = INF
	for column in _columns:
		worst = min(worst, _table[favourite].get(column, INF))
	var jobs = []
	for answer in range(_answers.size()):
		if (
			jobs.size() < COUNTERS_TRIED
			and not answer in _columns
			and not _table[favourite].has(answer)
			and _answers[answer]["kind"] != "di"
		):
			jobs.append([favourite, answer])
	var step = _run(jobs)
	if step is GDScriptFunctionState:
		yield(step, "completed")
	if _aborted:
		return
	var counter = -1
	for job in jobs:
		var value = _table[favourite].get(job[1], INF)
		if value < worst - 5.0:
			worst = value
			counter = job[1]
	if counter < 0:
		return
	_answers[counter]["weight"] = 0.1
	_columns.append(counter)
	jobs = []
	for row in _leaders(MIN_FINALISTS):
		jobs.append([row, counter])
	step = _run(jobs)
	if step is GDScriptFunctionState:
		yield(step, "completed")


# The reflexes finish an exchange by instinct. The ones that matter most get
# their follow-ups compared one by one.
func _sharpen_lines(_me):
	var tests = _columns.slice(0, 1) if _columns.size() > 1 and not _thorough else _columns
	var done = 0
	for rank in range(min(RANKS_SHARPENED, _rows.size())):
		for column in tests:
			# Asked again every time: a better line changes the order.
			var cell = Vector2(_leaders(rank + 1)[rank], column)
			if _sharpened.has(cell) or _lines.get(cell, []).empty():
				continue
			if done >= LINES_SHARPENED or is_out_of_budget():
				return
			done += 1
			_sharpened[cell] = true
			var step = _sharpen(int(cell.x), column)
			if step is GDScriptFunctionState:
				yield(step, "completed")
			if _aborted:
				return


func _sharpen(row: int, column: int):
	var cell = Vector2(row, column)
	var best = _lines.get(cell, [])
	var depth = 0
	while depth < best.size():
		var so_far = _moves(best.slice(0, depth - 1)) if depth > 0 else []
		for other in best[depth]["others"]:
			if is_out_of_budget():
				return
			var value = _simulate(_rows[row], _answers[column], so_far + [other])
			if value > _table[row][column] + 1.0:
				_table[row][column] = value
				_lines[cell] = _line
				best = _line
			if is_slice_over():
				yield(owner_node.get_tree(), "idle_frame")
				if not resume():
					return
		depth += 1


# How the option about to be played was meant to go on.
func _next_moves(row: int) -> Array:
	var plan = _plan_ahead.get(row, [])
	if not plan.empty():
		return plan.slice(1, plan.size() - 1) if plan.size() > 1 else []
	for column in _columns:
		var line = _lines.get(Vector2(row, column), [])
		if not line.empty():
			return _moves(line)
	return []


func _moves(line: Array) -> Array:
	var moves = []
	for step in line:
		moves.append(step["move"])
	return moves


# Moves are listed with the switches as they stand. Some only become good with
# one flipped, so the front runners get theirs tried before the field is cut.
func _try_switches(me):
	if me.busy_interrupt:
		return
	var until = simulations + int(simulations_allowed * SWITCH_SHARE)
	for row in _leaders(SWITCHED_ROWS):
		var step = _vary(me, row, builder.switched(me, _rows[row], SWITCHES_TRIED), until)
		if step is GDScriptFunctionState:
			yield(step, "completed")
		if _aborted or is_out_of_budget():
			return


# The option about to win, with every setting and switch it could have had.
func _try_variants(me):
	var favourite = _leaders(1)[0]
	if _rows[favourite].has("varied") or me.busy_interrupt:
		return
	_rows[favourite]["varied"] = true
	var options = builder.retuned(me, _rows[favourite], SETTINGS_TRIED)
	options += builder.switched(me, _rows[favourite], SWITCHES_TRIED)
	return _vary(me, favourite, options, simulations_allowed)


# Plays variants of a row against the likeliest answers and keeps the good ones.
func _vary(me, row: int, options: Array, until: int):
	var tests = _columns.slice(0, 1) if _columns.size() > 1 else _columns
	if options.empty():
		return
	var jobs = []
	for column in tests:
		jobs.append([row, column])
	var step = _run(jobs)
	if step is GDScriptFunctionState:
		yield(step, "completed")
	if _aborted:
		return
	var weight = 0.0
	for column in tests:
		if not _table[row].has(column):
			return
		weight += _answers[column]["weight"]
	for variant in options:
		if is_out_of_budget() or simulations >= until:
			return
		var cells = {}
		var gain = 0.0
		for column in tests:
			cells[column] = _simulate(
				variant, _answers[column], _moves(_lines.get(Vector2(row, column), []))
			)
			_lines[Vector2(_rows.size(), column)] = _line
			gain += (cells[column] - _table[row][column]) * _answers[column]["weight"] / max(0.01, weight)
			if is_slice_over():
				yield(owner_node.get_tree(), "idle_frame")
				if not resume():
					return
		if variant.has("label"):
			switches.learn(me, variant["label"], gain)
		if gain > 1.0:
			variant["parent"] = row
			_rows.append(variant)
			_table.append(cells)


# In a combo there is one answer to beat, and the rest of the line to keep.
func _polish_combo(me, until: int):
	var column = _columns[0]
	var row = _leaders(1)[0]
	if not _plan_ahead.has(row) or not _table[row].has(column):
		return
	var rest = _plan_ahead[row].slice(1, _plan_ahead[row].size() - 1) if _plan_ahead[row].size() > 1 else []
	var options = builder.switched(me, _rows[row], SWITCHES_TRIED)
	options += builder.retuned(me, _rows[row], SETTINGS_TRIED)
	for variant in options:
		if is_out_of_budget() or simulations >= until:
			return
		var value = _simulate(variant, _answers[column], rest)
		var line = _moves(_line)
		if variant.has("label"):
			switches.learn(me, variant["label"], value - _table[row][column])
		if value > _table[row][column] + 1.0:
			var cells = {column: value}
			for other in _columns.slice(1, _columns.size() - 1) if _columns.size() > 1 else []:
				cells[other] = _simulate(variant, _answers[other])
			_plan_ahead[_rows.size()] = [variant] + line
			_rows.append(variant)
			_table.append(cells)
		if is_slice_over():
			yield(owner_node.get_tree(), "idle_frame")
			if not resume():
				return


# Rows by what they are worth so far, best first.
func _leaders(count: int) -> Array:
	return _best_of(range(_rows.size()), count)


func _best_of(rows: Array, count: int) -> Array:
	var weights = []
	for column in _columns:
		weights.append(_answers[column]["weight"])
	var ranked = _rank(rows, _complete_grid(rows), weights)
	var result = []
	for item in ranked.slice(0, min(count, ranked.size()) - 1):
		result.append(item[1])
	return result


# [value, row] pairs, best first. Experience corrects what the simulations tend
# to get wrong. The prior only breaks ties between options that lead to the same
# place.
func _rank(rows: Array, grid: Array, weights: Array) -> Array:
	var ranked = []
	for index in range(rows.size()):
		var value = _rows[rows[index]]["prior"] * 0.02 - _staleness(_rows[rows[index]])
		value += lessons.get(_rows[rows[index]]["name"], 0.0)
		for column in range(weights.size()):
			value += grid[index][column] * weights[column]
		ranked.append([value, rows[index]])
	ranked.sort_custom(self, "_by_first")
	return ranked


func _by_first(left: Array, right: Array) -> bool:
	if left[0] != right[0]:
		return left[0] > right[0]
	return left[1] < right[1]


# Coming back to the same move over and over is how one gets read.
func _staleness(option: Dictionary) -> float:
	if option["name"] == "Continue":
		return 0.0
	return _recent[my_id].count(option["name"]) * STALE_COST


# What a row does against an answer. The same move with other settings is taken
# to do no better than the original where it was not tried: picked for doing well
# against two answers, it would otherwise look good against all of them.
func _known(row: int, column: int):
	while not _table[row].has(column):
		if not _rows[row].has("parent"):
			return null
		row = _rows[row]["parent"]
	return _table[row][column]


# The table with every cell filled. A pair that was never played is assumed to
# go the way that answer usually goes, shifted by how good the row looks.
func _complete_grid(rows: Array) -> Array:
	var usual = []
	for column in _columns:
		var known = []
		for cells in _table:
			if cells.has(column):
				known.append(cells[column])
		known.sort()
		# The median: a single knockout must not make everything look like one.
		usual.append(known[(known.size() - 1) / 2] if not known.empty() else 0.0)
	var grid = []
	for row in rows:
		var cells = {}
		for column in _columns:
			var value = _known(row, column)
			if value != null:
				cells[column] = value
		var lead = 0.0
		var known = 0
		for index in range(_columns.size()):
			if cells.has(_columns[index]):
				lead += cells[_columns[index]] - usual[index]
				known += 1
		lead = lead / known if known > 0 else UNTRIED
		var line = []
		for index in range(_columns.size()):
			line.append(cells.get(_columns[index], usual[index] + lead))
		grid.append(line)
	return grid


# -------------------------------------------------------------- simulating ---

# Plays one pair of actions and lets the reflexes finish the exchange. `script`
# replaces my first follow-ups. Leaves what I ended up doing in _line.
func _simulate(mine: Dictionary, theirs: Dictionary, script: Array = []) -> float:
	simulations += 1
	start_line()
	sim.rewind()
	var me = sim.fighter(my_id)
	var rival = sim.fighter(their_id)
	var my_trail = []
	var their_trail = []
	combos.note(my_trail, me, mine)
	combos.note(their_trail, rival, theirs)
	sim.queue_action(my_id, mine)
	sim.queue_action(their_id, theirs)
	# Someone who goes another way keeps going that way.
	var usual = reflexes.rival_di
	if theirs.has("wheel"):
		reflexes.rival_di = theirs["wheel"]
	_line = let_it_settle(me, rival, my_trail, their_trail, script)
	reflexes.rival_di = usual
	combos.learn(me, my_trail)
	combos.learn(rival, their_trail)
	return verdict(me, rival)


func start_line() -> void:
	says = []
	worth = 0.0
	last_score = 0.0
	depth = 0


# A turn has come: takes stock. From the moment one side can act while the other
# is tied up in a move, or being hit, what instinct plays out is a guess: they see
# it coming and pick something better. Keeps how things stood then.
func note_turn(me, rival) -> void:
	var score = judge.score(me, rival)
	worth = _worth_with(score)
	last_score = score
	depth += 1
	if me.busy_interrupt == rival.busy_interrupt:
		return
	var whose = MINE if rival.busy_interrupt else THEIRS
	for say in says:
		if say[0] == whose:
			return
	var stuck = rival if whose == MINE else me
	if stuck.current_state().is_hurt_state:
		score = judge.score(me, rival, true)
	says.append([whose, worth + (score - last_score) * pow(FAITH, depth - 1)])


func _worth_with(score: float) -> float:
	return score if depth == 0 else worth + (score - last_score) * pow(FAITH, depth)


# What a simulation is worth. Whatever I gain after they had their say, or lose
# after I had mine, hardly ever happens in real matches. The first to choose casts
# doubt on everything that follows, the other one's say included.
func verdict(me, rival) -> float:
	var value = _worth_with(judge.score(me, rival))
	for index in range(says.size() - 1, -1, -1):
		var change = value - says[index][1]
		if says[index][0] == THEIRS and change > 0.0:
			value = says[index][1] + TRUST * min(change, LARGEST_HOPE)
		elif says[index][0] == MINE and change < 0.0:
			value = says[index][1] + TRUST * change
	return value


# Lets both sides react until nothing is left hanging. Returns what I did while
# the rival could not act, each time with what I nearly did instead.
func let_it_settle(me, rival, my_trail := [], their_trail := [], script := []) -> Array:
	var line = []
	var played = 0
	var follow_ups = 0
	var horizon = HORIZON
	while played < horizon:
		if sim.turn_is_open():
			if me.combo_count > 0 or rival.combo_count > 0:
				horizon = COMBO_HORIZON
			follow_ups += 1
			if follow_ups > MAX_FOLLOW_UPS or _is_settled(me, rival):
				break
			note_turn(me, rival)
			var my_next = reflexes.respond(me)
			if not me.busy_interrupt and rival.busy_interrupt:
				if line.size() < script.size() and is_legal(me, script[line.size()]):
					my_next = script[line.size()]
				line.append({"move": my_next, "others": reflexes.other_strikes})
			var their_next = reflexes.respond(rival)
			combos.note(my_trail, me, my_next)
			combos.note(their_trail, rival, their_next)
			sim.queue_action(my_id, my_next)
			sim.queue_action(their_id, their_next)
		played += sim.advance(horizon - played)
		if sim.work.game_finished or not sim.turn_is_open():
			break
	return line


func is_legal(fighter, action: Dictionary) -> bool:
	if action["name"] == "Continue":
		return true
	var spot = {}
	if is_from_image(action):
		spot = catalog.image_of(fighter)
		if spot.empty():
			return false
	for state in catalog.legal_states(fighter, spot):
		if state.state_name == action["name"]:
			return true
	return false


func is_from_image(action: Dictionary) -> bool:
	return action.get("extra") is Dictionary and bool(action["extra"].get("shift", false))


# A combo worked out last turn is worth finishing: its next hit goes on the
# list with the rest of the line attached.
func _recall_plan(me, rival) -> void:
	var plan = _plans[my_id]
	_plans[my_id] = []
	if plan.empty() or not rival.busy_interrupt or me.busy_interrupt or not is_legal(me, plan[0]):
		return
	var next = plan[0]
	var line = plan.slice(1, plan.size() - 1) if plan.size() > 1 else []
	for row in _rows:
		if (
			row["name"] == next["name"]
			and to_json(row["data"]) == to_json(next["data"])
			and is_from_image(row) == is_from_image(next)
		):
			row["line"] = line
			return
	var state = me.state_machine.get_state(next["name"]) if next["name"] != "Continue" else null
	var recalled = builder.option(me, state, next["data"], 40.0, "strike")
	recalled["line"] = line
	if is_from_image(next):
		for key in catalog.image_of(me)["extra"]:
			recalled["extra"][key] = next["extra"][key]
	_rows.append(recalled)
	_table.append({})


func _is_settled(me, rival) -> bool:
	if me.busy_interrupt or rival.busy_interrupt:
		return false
	return reflexes.incoming(me).empty() and reflexes.incoming(rival).empty()


# ---------------------------------------------------------------- choosing ---

func _settle() -> Dictionary:
	var finalists = []
	for row in _leaders(SETTLED_BETWEEN):
		if finalists.empty() or not _table[row].empty():
			finalists.append(row)
	var grid = _complete_grid(finalists)
	var weights = []
	for column in _columns:
		weights.append(_answers[column]["weight"])
	if _columns.size() > 1 and finalists.size() > 1:
		# Partly what they tend to do, partly what they should do against us.
		var adapted = mixer.adapted_answers(grid)
		for index in range(weights.size()):
			weights[index] = lerp(weights[index], adapted[index], CAUTION)
	var scored = _rank(finalists, grid, weights)

	var values = []
	for item in scored:
		values.append(item[0])
	var drawn = mixer.slip(values) if mixer.rng.randf() < mistake_rate else mixer.draw(values, looseness)
	var picked = scored[drawn][1]
	# People fumble combos too: any move will do.
	if not _plan_ahead.empty() and mixer.rng.randf() < drop_rate:
		picked = mixer.rng.randi() % _rows.size()
	var option = _rows[picked]

	var candidates = []
	for item in scored.slice(0, min(7, scored.size()) - 1):
		candidates.append({
			"name": _rows[item[1]]["name"],
			"category": _rows[item[1]]["kind"],
			"score": item[0],
			"odds": judge.odds(item[0]),
		})
	if option["name"] != "Continue":
		var recent = _recent[my_id]
		recent.push_front(option["name"])
		recent.resize(int(min(recent.size(), RECENT_KEPT)))
	_plans[my_id] = _next_moves(picked)
	var spent = OS.get_ticks_msec() - _started
	last_report = {"simulations": simulations, "msec": spent}
	return {
		"name": option["name"],
		"data": option["data"],
		"extra": option["extra"],
		"category": option["kind"],
		"score": scored[drawn][0],
		"candidates": candidates,
		"simulations": simulations,
		"msec": spent,
	}
