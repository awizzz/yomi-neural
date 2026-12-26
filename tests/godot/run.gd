extends SceneTree

# Compiles every script of the mod with the game's engine version and checks
# the parts that do not need a match. Started by tools/test_gdscript.py.

const MOD := "res://YomiNeural"

var failures := 0
var current := ""


class FakeNetwork:
	extends Node
	var multiplayer_active = false
	var relay_spectating = false


class FakeLobby:
	extends Node
	var SPECTATING = false


class FakeGame:
	extends Reference
	var singleplayer = true


class FakeFighter:
	extends Reference
	var filename := "res://Fake.tscn"
	var hp := 1000
	var combo_count := 0
	var opponent = null
	var state_name := "Wait"
	func is_grounded() -> bool:
		return true
	func current_state():
		return self


class FakeImage:
	extends Reference
	var disabled := false
	var pos := {"x": 240, "y": -60}
	func get_pos() -> Dictionary:
		return pos


class FakeCowboy:
	extends FakeFighter
	var after_image_object = "image"
	var image = FakeImage.new()
	var busy_interrupt := false
	var air_movements_left := 1
	func obj_from_name(_name):
		return image


class FakeOrb:
	extends FakeImage
	var locked := false


class FakeWizard:
	extends FakeCowboy
	var orb_projectile = "orb"
	var is_hurt_state := false
	func get_opponent_dir() -> int:
		return 1
	func get_hurtbox_center_float() -> Vector2:
		return Vector2(240, 80)


class FakeHit:
	extends Reference
	var knockdown_extends_hitstun := true


class FakeFall:
	extends Reference
	var is_hurt_state := true
	var hitstun := 10
	var current_tick := 4
	var iasa_at := -1
	var anim_length := 30
	var knockdown := true
	var ground_bounced := false
	var hitbox = FakeHit.new()


class FakeFaller:
	extends Reference
	var state_interruptable := false
	var busy_interrupt := true
	var hitlag_ticks := 0
	var blockstun_ticks := 0
	var state = FakeFall.new()
	func current_state():
		return state
	func get_pos() -> Dictionary:
		return {"x": 0, "y": -200}
	func get_vel() -> Dictionary:
		return {"x": "0", "y": "0"}


class FakeScore:
	extends Reference
	var value := 0.0
	func score(_me, _rival, _lasting := false) -> float:
		return value


class FakeSettings:
	extends Reference
	func extra_variants(_fighter, _state = null) -> Array:
		return [
			{"hover": false, "orb_push": {"x": 0, "y": 0}},
			{"hover": true, "orb_push": {"x": 0, "y": 0}},
			{"hover": false, "orb_push": {"x": 1, "y": 0}},
		]


class FakeMatch:
	extends Reference
	var p1_turn := true
	var p2_turn := true
	var current_tick := 30


class FakePanel:
	extends Reference
	var active := false
	func find_for_player(_tree, _player_id: String):
		return self


func _init() -> void:
	for name in [
		"scripts_compile",
		"mixer_balances_rock_paper_scissors",
		"mixer_drops_a_losing_answer",
		"mixer_only_draws_close_calls",
		"mixer_slips_are_believable",
		"combo_book_learns_what_follows_a_hit",
		"combo_book_ignores_a_new_opening",
		"first_contact_meets_the_target",
		"shots_reach_whoever_they_are_pointed_at",
		"the_cowboy_can_strike_from_his_image",
		"a_homing_move_reaches_anyone",
		"idle_turns_only_count_when_free",
		"repeated_moves_are_remembered",
		"the_way_people_fall_is_learnt",
		"cancels_are_expected_from_those_who_cancel",
		"switches_that_pay_are_tried_first",
		"the_orb_is_sent_after_the_rival",
		"a_variant_is_not_trusted_where_it_was_not_tried",
		"what_comes_after_their_turn_is_a_guess",
		"a_far_off_knockout_is_not_banked_on",
		"a_lead_is_played_safe",
		"nobody_acts_before_they_land",
		"the_cowboy_plays_what_he_learned",
		"a_full_gauge_is_cheap_to_spend",
		"profiles_get_stronger",
		"old_configs_move_to_the_search",
		"online_matches_are_refused",
		"a_slow_rival_is_waited_for",
	]:
		current = name
		call("test_" + name)
	print("%d failure(s)" % failures)
	quit(1 if failures > 0 else 0)


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL %s: %s" % [current, message])


func make(path: String):
	return load(MOD + "/" + path).new()


func scripts_in(folder: String) -> Array:
	var found = []
	var directory = Directory.new()
	directory.open(folder)
	directory.list_dir_begin(true)
	var name = directory.get_next()
	while name != "":
		if directory.current_is_dir():
			found += scripts_in(folder + "/" + name)
		elif name.ends_with(".gd"):
			found.append(folder + "/" + name)
		name = directory.get_next()
	return found


func test_scripts_compile() -> void:
	var paths = scripts_in(MOD)
	check(paths.size() > 10, "found only %d scripts" % paths.size())
	for path in paths:
		var script = load(path)
		check(script != null and script.can_instance(), path + " does not compile")


func test_mixer_balances_rock_paper_scissors() -> void:
	var shares = make("brain/Mixer.gd").adapted_answers([[0, -1, 1], [1, 0, -1], [-1, 1, 0]])
	for share in shares:
		check(abs(share - 1.0 / 3.0) < 0.08, "expected a third, got %s" % share)


func test_mixer_drops_a_losing_answer() -> void:
	# The second answer is better for the rival whatever we do.
	var shares = make("brain/Mixer.gd").adapted_answers([[50, -50], [40, -60]])
	check(shares[1] > 0.9, "expected the good answer, got %s" % [shares])


func test_mixer_only_draws_close_calls() -> void:
	var mixer = make("brain/Mixer.gd")
	var values = [100.0, 96.0]
	for _index in range(40):
		values.append(80.0)
	var seen = {}
	for _index in range(300):
		seen[mixer.draw(values, 8.0)] = true
	check(seen.has(0) and seen.has(1), "close calls should both be drawn")
	check(seen.size() == 2, "poor options were drawn: %s" % [seen.keys()])


func test_mixer_slips_are_believable() -> void:
	var mixer = make("brain/Mixer.gd")
	for _index in range(200):
		var slip = mixer.slip([100.0, 90.0, 70.0, -40.0])
		check(slip in [1, 2], "expected a near miss, got option %d" % slip)
	check(mixer.slip([100.0]) == 0, "nothing else to pick")
	check(mixer.slip([100.0, -100.0]) == 0, "throwing the match is not a slip")


func test_combo_book_learns_what_follows_a_hit() -> void:
	var book = make("brain/ComboBook.gd")
	var me = FakeFighter.new()
	me.opponent = FakeFighter.new()
	for _index in range(12):
		var trail = []
		me.combo_count = 0
		me.opponent.hp = 1000
		book.note(trail, me, {"name": "Jab"})
		me.combo_count = 1
		me.opponent.hp = 960
		book.note(trail, me, {"name": "Launcher"})
		me.opponent.hp = 830
		book.learn(me, trail)
	me.combo_count = 0
	check(book.promise(me, "Jab") > 110.0, "the jab leads to 130 more")
	check(book.promise(me, "Launcher") == 0.0, "nothing follows the launcher")


func test_combo_book_ignores_a_new_opening() -> void:
	var book = make("brain/ComboBook.gd")
	var me = FakeFighter.new()
	me.opponent = FakeFighter.new()
	var trail = []
	book.note(trail, me, {"name": "Jab"})
	me.opponent.hp = 960
	book.note(trail, me, {"name": "Launcher"})
	me.opponent.hp = 830
	book.learn(me, trail)
	check(book.promise(me, "Jab") == 0.0, "the combo had dropped in between")


func test_first_contact_meets_the_target() -> void:
	var atlas = make("brain/MoveAtlas.gd")
	# tick, left, right, top, bottom, damage, throw, hits air, hits ground, otg, low
	var move = {"boxes": [
		[6, 10, 40, -30, -5, 80, false, false, true, false, false],
		[9, 10, 90, -30, -5, 80, false, false, true, false, false],
	]}
	var target = {
		"x": 35.0, "y": -18.0, "floor": -18.0, "vx": 0.0, "vy": 0.0, "gravity": 0.5,
		"half_width": 12.0, "half_height": 18.0, "airborne": false, "otg": false, "hitlag": 0,
	}
	check(atlas.first_contact(move, target)[0] == 6, "close target is hit at once")
	target["x"] = 80.0
	check(atlas.first_contact(move, target)[0] == 9, "far target is hit by the second box")
	target["x"] = 200.0
	check(atlas.first_contact(move, target).empty(), "out of reach")
	target["x"] = 35.0
	target["airborne"] = true
	check(atlas.first_contact(move, target).empty(), "the move does not hit airborne targets")


func test_a_homing_move_reaches_anyone() -> void:
	var atlas = make("brain/MoveAtlas.gd")
	var teleport = {"boxes": [[20, 480, 528, -40, 0, 30]], "damage": 204, "throw": false, "homing": 20}
	check(atlas.first_contact(teleport, {"x": 120.0})[0] == 20, "it hits wherever the rival is")
	check(atlas.first_contact(teleport, {"x": 120.0}, 15)[0] == 5, "already 15 ticks into the move")
	check(atlas.first_contact(teleport, {"x": 120.0}, 25).empty(), "it has already struck")


func test_idle_turns_only_count_when_free() -> void:
	var model = make("ai/OpponentModel.gd")
	for _index in range(6):
		model.observe("Continue", "", 100.0)
	check(abs(model.probabilities()["other"] - 1.0 / 7.0) < 0.001, "busy turns say nothing")
	for _index in range(6):
		model.observe("Continue", "idle", 100.0)
	check(model.probabilities()["other"] > 0.4, "a passive player should be noticed")


func test_repeated_moves_are_remembered() -> void:
	var model = make("ai/OpponentModel.gd")
	check(model.recall("mid ground even")["favourites"].empty(), "nobody is known at first")
	for _index in range(10):
		model.remember("Sweep", "mid ground even")
		model.remember("Fireball", "far ground even")
	model.remember("Taunt", "far ground even")
	var here = model.recall("mid ground even")
	check(here["favourites"] == ["Fireball", "Sweep"] or here["favourites"] == ["Sweep", "Fireball"], "both habits")
	check(to_json(here["shares"]) == to_json({"Sweep": 1.0}), "only what happened in this situation")
	check(abs(here["trust"] - 0.25) < 0.001, "ten turns are worth a quarter")
	check(model.recall("close air even")["trust"] == 0.0, "a new situation says nothing")


func test_the_way_people_fall_is_learnt() -> void:
	var model = make("ai/OpponentModel.gd")
	var first = model.expected_di()
	check(first[0][0] == 0 and first[0][1] == 0, "most people leave the wheel alone")
	for _index in range(4):
		model.remember_di(-8, 97)
	var then = model.recall("mid ground even")["di"]
	check(then[0][0] == 0 and then[0][1] == 100, "close to a known direction counts as that one")
	model.remember_di(80, 60)
	check(model.directions.size() == first.size() + 1, "a new direction is added")
	var total = 0.0
	for known in model.expected_di():
		total += known[2]
	check(abs(total - 1.0) < 0.001, "chances add up")
	check(to_json(make("ai/OpponentModel.gd").expected_di()) == to_json(first), "a new opponent starts afresh")


func test_cancels_are_expected_from_those_who_cancel() -> void:
	var model = make("ai/OpponentModel.gd")
	check(model.recall("")["cancel"] == 0.125, "most people finish their moves")
	for _index in range(8):
		model.remember_cancel(true)
	check(model.recall("")["cancel"] > 0.5, "until they show otherwise")
	check(make("ai/OpponentModel.gd").recall("")["cancel"] == 0.125, "a new opponent starts afresh")


func test_a_full_gauge_is_cheap_to_spend() -> void:
	var judge = make("brain/Judge.gd")
	check(judge.reserve(0.0) == 0.0, "nothing in reserve")
	check(judge.reserve(0.5) == 20.0, "part of a bar counts")
	check(judge.reserve(9.0) - judge.reserve(8.0) < 1.0, "the ninth bar is worth nothing more")
	check(judge.reserve(1.0) - judge.reserve(0.0) > 30.0, "the first one is")
	check(judge.reserve(12.0) == judge.reserve(9.0), "no more than nine fit")


func test_profiles_get_stronger() -> void:
	var profiles = make("ai/DifficultyProfiles.gd")
	var last = profiles.resolve("human-ish")
	for name in ["strong", "monster", "no-mercy"]:
		var next = profiles.resolve(name)
		check(next["simulations"] > last["simulations"], name + " should look further")
		check(next["mistake_rate"] < last["mistake_rate"], name + " should slip less")
		check(next["looseness"] < last["looseness"], name + " should give away less")
		last = next


func test_old_configs_move_to_the_search() -> void:
	var mod = load(MOD + "/ModMain.gd")
	var node = mod.new(self)
	var upgraded = node._upgrade_config({"ai": {"policy": "heuristic", "difficulty": "monster"}})
	check(upgraded["ai"]["policy"] == "search", "the old policy should be replaced")
	check(upgraded["ai"]["difficulty"] == "monster", "the rest is kept")
	var chosen = {"schema": 2, "ai": {"policy": "heuristic"}}
	check(node._upgrade_config(chosen)["ai"]["policy"] == "heuristic", "a later choice is kept")
	node.free()


# Stands in for the mod loader above.
func installScriptExtension(_path) -> void:
	pass


func test_online_matches_are_refused() -> void:
	var gate = make("core/SafetyGate.gd")
	var game = FakeGame.new()
	check(not gate.evaluate(self, game)["allowed"], "unreadable network state counts as online")

	var network = FakeNetwork.new()
	network.name = "Network"
	root.add_child(network)
	var lobby = FakeLobby.new()
	lobby.name = "SteamLobby"
	root.add_child(lobby)
	check(gate.evaluate(self, game)["allowed"], "local play is allowed")

	network.multiplayer_active = true
	check(not gate.evaluate(self, game)["allowed"], "a Steam match has no peer but must stop the AI")
	network.multiplayer_active = false
	game.singleplayer = false
	check(not gate.evaluate(self, game)["allowed"], "the match itself says it is not local")
	game.singleplayer = null
	check(not gate.evaluate(self, game)["allowed"], "a match that says nothing is not local")
	game.singleplayer = true
	lobby.SPECTATING = true
	check(not gate.evaluate(self, game)["allowed"], "spectating")
	lobby.SPECTATING = false
	network.relay_spectating = true
	check(not gate.evaluate(self, game)["allowed"], "spectating through the relay")
	network.relay_spectating = false

	var peer = NetworkedMultiplayerENet.new()
	check(peer.create_server(29471, 1) == OK, "test server")
	network_peer = peer
	check(not gate.evaluate(self, game)["allowed"], "a network peer must stop the AI")
	network_peer = null
	peer.close_connection()
	check(gate.evaluate(self, game)["allowed"], "back to local play")
	check(not gate.evaluate(self, null)["allowed"], "no match, no control")
	check(not gate.evaluate(null, game)["allowed"], "no scene tree, no control")
	network.free()
	lobby.free()


func test_a_slow_rival_is_waited_for() -> void:
	var controller = make("controllers/AiController.gd")
	root.add_child(controller)
	var panel = FakePanel.new()
	controller.action_enumerator = panel
	controller.game = FakeMatch.new()
	controller.ai_enabled = true
	var opened = []
	var waiting = controller._wait_for_open_turn()
	waiting.connect("completed", self, "_note", [opened])
	for _frame in range(3000):
		emit_signal("idle_frame")
	check(opened.empty(), "still waiting while the panel is shut")
	panel.active = true
	emit_signal("idle_frame")
	check(opened == [true], "plays as soon as it opens")

	controller._decided_tick["p1"] = 30
	check(controller._wait_for_open_turn() == false, "nothing left to do this turn")
	controller._decided_tick["p1"] = -1
	panel.active = false
	opened.clear()
	waiting = controller._wait_for_open_turn()
	waiting.connect("completed", self, "_note", [opened])
	controller.ai_enabled = false
	emit_signal("idle_frame")
	check(opened == [false], "pausing ends the wait")
	controller.free()


func _note(value, list: Array) -> void:
	list.append(value)


func test_shots_reach_whoever_they_are_pointed_at() -> void:
	var atlas = make("brain/MoveAtlas.gd")
	# tick, left, right, top, bottom, damage, throw, vs airborne, vs grounded, otg, low
	var shot = {"bounces": true, "boxes": [
		[4, 20, 40, -35, -25, 120, false, true, true, false, false],
		[6, 100, 130, -35, -25, 120, false, true, true, false, false],
	]}
	var above = {
		"x": 60.0, "y": -120.0, "floor": 0.0, "vx": 0.0, "vy": 0.0, "gravity": 0.0,
		"half_width": 10.0, "half_height": 15.0, "airborne": true, "otg": false, "hitlag": 0,
	}
	check(atlas.first_contact(shot, above)[0] == 6, "a gun can be aimed upwards")
	shot["bounces"] = false
	check(atlas.first_contact(shot, above).empty(), "other moves only go where they go")


func test_the_cowboy_can_strike_from_his_image() -> void:
	var catalog = make("core/MoveCatalog.gd")
	var cowboy = FakeCowboy.new()
	cowboy.opponent = FakeFighter.new()
	check(catalog.spots(FakeFighter.new()).size() == 1, "nobody else has an image")
	var image = catalog.image_of(cowboy)
	check(image["pos"].x == 240 and image["airborne"], "he can act from where it stands")
	check(image["extra"]["shift"], "going there takes a switch")
	cowboy.opponent.combo_count = 2
	check(catalog.image_of(cowboy).empty(), "not while being hit")
	cowboy.opponent.combo_count = 0
	cowboy.image.disabled = true
	check(catalog.image_of(cowboy).empty(), "not once it is gone")


func test_switches_that_pay_are_tried_first() -> void:
	var switches = make("brain/Switches.gd")
	switches.setup(FakeSettings.new())
	var wizard = FakeWizard.new()
	check(switches.choices(wizard, null).size() == 2, "both switches are on offer")
	switches.learn(wizard, "hover True", -20.0)
	switches.learn(wizard, "orb_push 1 0", 60.0)
	check(switches.choices(wizard, null)[0]["label"] == "orb_push 1 0", "the one that paid comes first")
	check(switches.choices(wizard, null, {"hover": true}).size() == 1, "what is already on is not offered")
	for _index in range(20):
		switches.learn(wizard, "hover True", -100.0)
	var offers = 0
	for _index in range(100):
		offers += switches.choices(wizard, null).size() - 1
	check(offers < 30, "what never pays is hardly tried any more")
	var right = switches.label_of({"juke_dir": {"x": 1, "y": 0}}, 1)
	check(right == switches.label_of({"juke_dir": {"x": -1, "y": 0}}, -1), "towards the rival is the same on both sides")


func test_a_variant_is_not_trusted_where_it_was_not_tried() -> void:
	var brain = make("brain/Strategist.gd")
	brain._columns = [0, 1, 2]
	brain._rows = [{"name": "Safe"}, {"name": "Risky"}, {"name": "Risky", "parent": 1}]
	brain._table = [{0: 20.0, 1: 20.0, 2: 20.0}, {0: 30.0, 1: 30.0, 2: -200.0}, {0: 45.0, 1: 45.0}]
	var grid = brain._complete_grid([0, 1, 2])
	check(grid[2] == [45.0, 45.0, -200.0], "a variant keeps the weak spot of its move")
	brain._table[2][2] = 10.0
	check(brain._complete_grid([2])[0][2] == 10.0, "until it is seen to cover it")
	brain.release()


func test_what_comes_after_their_turn_is_a_guess() -> void:
	var brain = make("brain/Strategist.gd")
	var judge = FakeScore.new()
	brain.judge = judge
	var me = FakeFaller.new()
	var rival = FakeFaller.new()
	me.state.is_hurt_state = false
	judge.value = 100.0
	check(brain.verdict(me, rival) == 100.0, "a sure hit counts in full")
	# I am in the middle of a slow move, they are free to answer it.
	rival.busy_interrupt = false
	judge.value = 10.0
	brain.note_turn(me, rival)
	judge.value = 110.0
	check(abs(brain.verdict(me, rival) - 22.0) < 0.01, "a gain after their turn is mostly hope")
	judge.value = 5000.0
	check(brain.verdict(me, rival) < 200.0, "even a knockout")
	judge.value = -90.0
	check(abs(brain.verdict(me, rival) + 50.0) < 0.01, "what it costs me is no hope")
	# Then I get a turn while they are tied up, things look great, and it fails.
	rival.busy_interrupt = true
	me.busy_interrupt = false
	judge.value = 400.0
	brain.note_turn(me, rival)
	judge.value = 0.0
	check(brain.verdict(me, rival) < 80.0, "a hope built on a hope is still a hope")
	brain.release()


func test_a_far_off_knockout_is_not_banked_on() -> void:
	var brain = make("brain/Strategist.gd")
	var judge = FakeScore.new()
	brain.judge = judge
	var me = FakeFaller.new()
	var rival = FakeFaller.new()
	me.busy_interrupt = false
	rival.busy_interrupt = false
	var got = []
	for turns in [0, 1, 3]:
		brain.start_line()
		judge.value = 100.0
		for _turn in range(turns):
			brain.note_turn(me, rival)
		judge.value = 1100.0
		got.append(brain.verdict(me, rival))
	check(got[0] == 1100.0, "a knockout with the first hit is a sure thing")
	check(got[1] > got[2] and got[2] > 100.0, "each turn it takes makes it less likely")
	check(got[2] < 400.0, "three turns away it is hardly worth a burst")
	brain.release()


func test_a_lead_is_played_safe() -> void:
	var judge = make("brain/Judge.gd")
	var even = judge._odds(1900.0, 1900.0)
	check(abs(even - 0.5) < 0.001, "nobody is ahead")
	var ahead = judge._odds(758.0, 554.0)
	check(ahead > 0.65 and ahead < 0.76, "358 against 154 wins about seven times in ten")
	check(ahead > 2.0 * (1.0 - ahead), "so there is more to lose than to gain")
	check(judge._doom(358, 200.0) > 4.0 * judge._doom(358, 0.0), "a big hit can end it")
	check(judge._doom(1500, 300.0) < 0.05, "not at full health though")


func test_nobody_acts_before_they_land() -> void:
	var judge = make("brain/Judge.gd")
	var rival = FakeFaller.new()
	check(judge.ticks_until_free(rival) > 30, "someone knocked off their feet stays helpless in the air")
	rival.state.knockdown = false
	check(judge.ticks_until_free(rival) == 7, "otherwise hitstun decides")


func test_the_cowboy_plays_what_he_learned() -> void:
	var experience = make("brain/Experience.gd")
	var cowboy = FakeCowboy.new()
	cowboy.filename = "res://characters/swordandgun/SwordGuy.tscn"
	var twin = FakeCowboy.new()
	twin.filename = cowboy.filename
	var stranger = FakeCowboy.new()
	check(experience.lessons(stranger, cowboy).empty(), "nothing is known about a stranger")
	var known = experience.lessons(cowboy, twin)
	check(known["ImpaleTeleport"] < 0.0, "impaling a rival who is free disappoints")
	var elsewhere = experience.lessons(cowboy, stranger)
	check(elsewhere["ImpaleTeleport"] > known["ImpaleTeleport"], "lessons weigh less elsewhere")
	twin.busy_interrupt = true
	check(experience.lessons(cowboy, twin)["VSlash"] > 0.0, "a combo has lessons of its own")

	var brain = make("brain/Strategist.gd")
	brain._rows = [
		{"name": "ImpaleTeleport", "prior": 0.0, "kind": "strike"},
		{"name": "DashForward", "prior": 0.0, "kind": "move"},
	]
	check(brain._rank([0, 1], [[30.0], [10.0]], [1.0])[0][1] == 0, "the simulations decide")
	brain.lessons = known
	check(brain._rank([0, 1], [[30.0], [10.0]], [1.0])[0][1] == 1, "unless experience says otherwise")
	brain.release()


func test_the_orb_is_sent_after_the_rival() -> void:
	var switches = make("brain/Switches.gd")
	var wizard = FakeWizard.new()
	wizard.image = FakeOrb.new()
	wizard.opponent = FakeWizard.new()
	var push = switches.instinct(wizard)["orb_push"]
	check(push["x"] == 0 and push["y"] == 1, "straight down to them")
	wizard.busy_interrupt = true
	check(switches.instinct(wizard).empty(), "nobody works the orb in the middle of a move")
