extends Reference

# What each hit tends to lead to, learned from every line the AI plays out. It
# lets the reflexes pick the jab that starts a combo over the heavy hit that
# ends one, for any character, without being told anything about them.

const LEARN_BETTER := 0.4
const LEARN_WORSE := 0.08
const LAST_STAGE := 2

var _pages := {}


# Extra damage to expect once `state_name` has connected.
func promise(fighter, state_name: String) -> float:
	if not _pages.has(fighter.filename):
		return 0.0
	return _pages[fighter.filename].get(_key(fighter, state_name), 0.0)


# Remembers a decision made during a simulation, to be judged by learn().
func note(trail: Array, fighter, action: Dictionary) -> void:
	if action["name"] != "Continue":
		trail.append([
			_key(fighter, action["name"]), int(fighter.opponent.hp), int(fighter.combo_count)
		])


func learn(fighter, trail: Array) -> void:
	if not _pages.has(fighter.filename):
		_pages[fighter.filename] = {}
	var page = _pages[fighter.filename]
	var worth = 0
	var rival_hp = int(fighter.opponent.hp)
	for index in range(trail.size() - 1, -1, -1):
		var step = trail[index]
		var damage = step[1] - rival_hp
		rival_hp = step[1]
		if damage > 0:
			var known = page.get(step[0], 0.0)
			page[step[0]] = known + (worth - known) * (LEARN_BETTER if worth > known else LEARN_WORSE)
		# A move picked outside a combo starts a new story for the ones before it.
		worth = worth + damage if step[2] > 0 else 0


func _key(fighter, state_name: String) -> String:
	var stage = min(LAST_STAGE, int(fighter.combo_count) / 2)
	return "%s %d %s" % [state_name, stage, "ground" if fighter.is_grounded() else "air"]
