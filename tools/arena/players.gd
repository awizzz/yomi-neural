extends Reference

# Everyone who can enter the arena. A player answers decide() with an action
# and is told what the rival did through saw().

const Strategist = preload("res://YomiNeural/brain/Strategist.gd")
const OpponentModel = preload("res://YomiNeural/ai/OpponentModel.gd")
const DifficultyProfiles = preload("res://YomiNeural/ai/DifficultyProfiles.gd")


static func create(spec: String, arena, settings, player_seed: int):
	var kind = spec.split(":")[0]
	var detail = spec.split(":")[1] if ":" in spec else ""
	var player = null
	match kind:
		"search", "level":
			player = SearchPlayer.new()
		"heuristic", "random":
			player = PolicyPlayer.new()
		"habit":
			player = HabitPlayer.new()
	if player != null:
		player.setup(kind, detail, arena, settings, player_seed)
	return player


# The mod's engine. `search:60` plays out 60 lines a turn, `level:monster` uses
# a difficulty of the setup panel. There is no time limit here.
class SearchPlayer:
	extends Reference
	var strategist = Strategist.new()
	var model = OpponentModel.new()
	var where := ""
	var chose := false
	var hurt_towards := 0

	func setup(kind: String, detail: String, arena, _settings, player_seed: int) -> void:
		strategist.setup(arena)
		if kind == "level":
			strategist.configure(DifficultyProfiles.new().resolve(detail))
		else:
			strategist.simulations_allowed = int(detail)
		strategist.max_msec = 1 << 30
		strategist.frame_msec = 1 << 30
		strategist.mixer.rng.seed = player_seed

	func decide(game, id: int, distance: float) -> Dictionary:
		var me = game.get_player(id)
		where = model.situation(me.opponent, me)
		chose = not me.opponent.busy_interrupt
		var hurt = me.opponent.current_state().is_hurt_state
		hurt_towards = me.opponent.get_opponent_dir() if hurt else 0
		return strategist.decide(game, id, model.probabilities(distance), model.recall(where))

	func saw(action: Dictionary, distance: float, was_free: bool) -> void:
		model.observe(action["name"], "idle" if was_free else "", distance)
		if chose:
			model.remember(action["name"], where)
		if strategist.rival_could_cancel:
			model.remember_cancel(action["name"] != "Continue")
		if hurt_towards != 0:
			model.remember_di(action["extra"]["DI"]["x"] * hurt_towards, action["extra"]["DI"]["y"])

	func release() -> void:
		strategist.release()


# The simple policies, fed with stand-ins for the action buttons they read.
class PolicyPlayer:
	extends Reference
	var policy = null
	var enumerator = load("res://YomiNeural/core/ActionEnumerator.gd").new()
	var extractor = load("res://YomiNeural/core/StateExtractor.gd").new()
	var model = OpponentModel.new()
	var catalog = null
	var settings = null

	func setup(kind: String, detail: String, arena, next_settings, player_seed: int) -> void:
		catalog = arena.catalog
		settings = next_settings
		var file = "RandomPolicy" if kind == "random" else "HeuristicPolicy"
		policy = load("res://YomiNeural/ai/%s.gd" % file).new()
		policy.configure({"difficulty": detail, "seed": player_seed})

	func decide(game, id: int, distance: float) -> Dictionary:
		var fighter = game.get_player(id)
		var panel = StandInPanel.new()
		panel.add("Continue", null, null)
		for state in catalog.legal_states(fighter):
			var data = settings.default_value(fighter, state) if state.data_ui_scene else null
			panel.add(state.state_name, state, data)
		var picked = policy.choose(
			extractor.build(game, fighter),
			enumerator.enumerate(panel, fighter),
			model.probabilities(distance)
		)
		panel.free()
		var state = fighter.state_machine.get_state(picked["name"])
		var extra = settings.default_extra(fighter, state)
		extra["feint"] = state != null and fighter.feints > 0 and state.can_feint()
		return {"name": picked["name"], "data": picked["data"], "extra": extra}

	func saw(action: Dictionary, distance: float, _was_free: bool) -> void:
		model.observe(action["name"], "", distance)

	func release() -> void:
		pass


class StandInPanel:
	extends Node
	var buttons := []

	func add(action_name: String, state, data) -> void:
		var button = StandInButton.new()
		button.action_name = action_name
		button.state = state
		if data != null:
			button.data_node = StandInData.new()
			button.data_node.value = data
			button.add_child(button.data_node)
		buttons.append(button)
		add_child(button)


class StandInButton:
	extends Node
	var action_name := ""
	var visible := true
	var disabled := false
	var state = null
	var data_node = null


class StandInData:
	extends Node
	var value = null

	func get_data():
		return value


# Someone who only knows one trick. An AI that loses to one of these has a hole.
class HabitPlayer:
	extends Reference
	var habit := ""
	var catalog = null
	var settings = null

	func setup(_kind: String, detail: String, arena, next_settings, _seed: int) -> void:
		habit = detail
		catalog = arena.catalog
		settings = next_settings

	func decide(game, id: int, _distance: float) -> Dictionary:
		var me = game.get_player(id)
		var rival = me.opponent
		var forward = me.get_opponent_dir()
		var gap = abs(me.get_pos().x - rival.get_pos().x)
		var at_rival = (rival.get_hurtbox_center_float() - me.get_hurtbox_center_float()).normalized()
		var wanted = []
		var aim = at_rival
		if me.current_state().is_hurt_state:
			wanted = ["Burst"] if me.hp < 900 else []
		elif habit == "grab":
			wanted = ["Grab", "AirGrab", "Fall"] if gap < 60 else ["DashForward", "AirDash", "Fall"]
			aim = at_rival if gap < 60 else Vector2(forward, 0)
		elif habit == "block":
			wanted = ["ParryHigh", "ParryAfterWhiff", "Wait", "Fall"]
			if gap < 45 and rival.busy_interrupt:
				wanted = ["Grab"] + wanted
		elif habit == "zone":
			wanted = [
				"Fireball", "AirFireball", "MagicMissile", "Shoot2", "Brandish", "GunThrow",
				"Grenade", "Missile", "GasBomb", "Spike", "OrbDart", "Wait", "Fall",
			]
			if gap < 170:
				wanted = ["DashBackward", "Jump", "AirDash", "ParryHigh"]
				aim = Vector2(-forward, -1).normalized()
		return _first_legal(me, wanted, aim)

	func _first_legal(me, names: Array, aim: Vector2) -> Dictionary:
		var legal = {}
		for state in catalog.legal_states(me):
			legal[state.state_name] = state
		var state = null
		for name in names:
			if legal.has(name):
				state = legal[name]
				break
		var extra = settings.default_extra(me, state)
		extra["DI"] = {"x": -100 * me.get_opponent_dir(), "y": 0}
		extra["feint"] = state != null and me.feints > 0 and state.can_feint()
		if state == null:
			return {"name": "Continue", "data": null, "extra": extra}
		return {
			"name": state.state_name,
			"data": settings.aimed_value(me, state, aim),
			"extra": extra,
		}

	func saw(_action: Dictionary, _distance: float, _was_free: bool) -> void:
		pass

	func release() -> void:
		pass
