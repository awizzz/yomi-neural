extends Reference

# Works out how to go on against someone who cannot act: plays the next hit,
# keeps the positions that promise the most, plays the next hit from each of
# those, and so on. Remembers the best line for every opening move.

const DEPTH := 12
const NEXT_HITS := 9
const LONGEST_MOVE := 90

# Opening move -> the best line found: {"score", "moves"}.
var lines := {}
# How many positions are taken further at every step.
var width := 3


# A coroutine, like everything that plays lines out. `openers` are the options
# to start with, `answer` is what the rival does meanwhile.
func search(brain, openers: Array, answer: Dictionary):
	lines = {}
	var front = []
	for index in range(openers.size()):
		if brain.is_out_of_budget():
			break
		brain.sim.rewind()
		var start = {"opener": index, "moves": []}
		var node = _play(brain, start, openers[index], answer)
		if not node["next"].empty():
			front.append(node)
		# A line worked out last turn picks up where it was left.
		for move in openers[index].get("line", []):
			if node["next"].empty() or brain.is_out_of_budget():
				break
			_replay(brain, node, answer)
			if not brain.is_legal(brain.sim.fighter(brain.my_id), move):
				break
			node = _play(brain, node, move)
			if not node["next"].empty():
				front.append(node)
		if brain.is_slice_over():
			yield(brain.owner_node.get_tree(), "idle_frame")
			if not brain.resume():
				return
	for _depth in range(DEPTH):
		front.sort_custom(self, "_by_rank")
		var found = []
		for node in front.slice(0, min(width, front.size()) - 1) if not front.empty() else []:
			_replay(brain, node, answer)
			brain.sim.keep()
			for move in node["next"]:
				if brain.is_out_of_budget():
					return
				brain.sim.return_to_kept()
				var child = _play(brain, node, move)
				if not child["next"].empty():
					found.append(child)
				if brain.is_slice_over():
					yield(brain.owner_node.get_tree(), "idle_frame")
					if not brain.resume():
						return
		# What did not make the cut gets another chance next to deeper lines.
		front = found + front.slice(width, front.size() - 1) if front.size() > width else found


# Plays one more move from the position in `work`, up to the next choice.
func _play(brain, parent: Dictionary, move: Dictionary, answer = null) -> Dictionary:
	brain.simulations += 1
	var me = brain.sim.fighter(brain.my_id)
	var rival = brain.sim.fighter(brain.their_id)
	var node = {
		"opener": parent["opener"],
		"moves": parent["moves"] + [move],
		"next": [],
		"rank": -INF,
	}
	var trail = []
	brain.combos.note(trail, me, move)
	_advance(brain, me, rival, move, answer)
	var score = -INF
	if brain.sim.turn_is_open() and rival.busy_interrupt and not me.busy_interrupt:
		node["next"] = brain.reflexes.next_hits(me, NEXT_HITS)
		score = brain.judge.score(me, rival)
	# Instinct plays the rest: a first idea of how far this can go. Unless it is
	# better to stop here.
	var moves = node["moves"]
	var rest = brain.let_it_settle(me, rival, trail)
	brain.combos.learn(me, trail)
	var finished = brain.judge.score(me, rival)
	if finished >= score:
		score = finished
		for step in rest:
			moves = moves + [step["move"]]
	if not node["next"].empty():
		node["rank"] = score
	if not lines.has(node["opener"]) or score > lines[node["opener"]]["score"]:
		lines[node["opener"]] = {"score": score, "moves": moves}
	return node


func _replay(brain, node: Dictionary, answer: Dictionary) -> void:
	brain.sim.rewind()
	var me = brain.sim.fighter(brain.my_id)
	var rival = brain.sim.fighter(brain.their_id)
	for index in range(node["moves"].size()):
		_advance(brain, me, rival, node["moves"][index], answer if index == 0 else null)


func _advance(brain, me, rival, move: Dictionary, answer) -> void:
	brain.sim.queue_action(brain.my_id, move)
	brain.sim.queue_action(brain.their_id, answer if answer != null else brain.reflexes.respond(rival))
	var played = brain.sim.advance(LONGEST_MOVE)
	# The rival may get a turn while I am still in the middle of my move.
	while (
		played < LONGEST_MOVE
		and me.busy_interrupt
		and brain.sim.turn_is_open()
		and not brain.sim.work.game_finished
	):
		brain.sim.queue_action(brain.my_id, brain.reflexes.hold(me))
		brain.sim.queue_action(brain.their_id, brain.reflexes.respond(rival))
		played += brain.sim.advance(LONGEST_MOVE - played)


func _by_rank(left: Dictionary, right: Dictionary) -> bool:
	return left["rank"] > right["rank"]
