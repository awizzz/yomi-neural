extends Reference

# Plays candidate actions inside hidden copies of the current match.
#
# Three ghost matches are kept for the whole fight:
#   base - the position at the start of the turn. Nothing the players do while
#          the AI is thinking can leak into it, their hidden picks included.
#   work - where candidates are played, then rewound to `base`.
#   kept - a position worth coming back to, in the middle of a combo.
#
# Rewinding uses the game's own copy_to(), but only walks the states in which the
# two ghosts can differ. A full copy covers 100+ states per character and is
# about ten times slower.

const GAME_SCENE_PATH := "res://Game.tscn"
const KEPT_HISTORY := 6
const PRIMITIVES := [TYPE_NIL, TYPE_BOOL, TYPE_INT, TYPE_REAL, TYPE_STRING]
const GHOST_OWNED := ["is_ghost", "initialized", "_init_hook_fired", "id", "dummy"]
const VECTORS := [TYPE_VECTOR2, TYPE_COLOR]
const REBUILT := ["data", "obj_data", "spawn_data"]
const StatesView = preload("StatesView.gd")

var owner_node = null
var viewport = null
var base = null
var work = null
var kept = null
var last_error := ""

var _source = null
var _source_id := 0
var _source_tick := -1
var _history_size := {1: 0, 2: 0}
var _undeclared := {1: [], 2: []}
# The same, by script, for projectiles and for the moves being played.
var _forgotten := {}
# What the game copies of each script, see _declare().
var _declared := {}
var _views := {1: StatesView.new(), 2: StatesView.new()}
var _work_is_stale := true
var _kept_is_stale := true
# Names of the states in which each ghost may differ from `base`.
var _changed_in_work := {1: {}, 2: {}}
var _changed_in_kept := {1: {}, 2: {}}
var _p1_turn := false
var _p2_turn := false
var _replay_manager = null
var _muted := 0
var _was_resimulating := false

var stats := {
	"full_copies": 0,
	"full_copy_usec": 0,
	"copies": 0,
	"copy_usec": 0,
	"ticks": 0,
	"tick_usec": 0,
}


func setup(next_owner) -> void:
	owner_node = next_owner
	_replay_manager = owner_node.get_node_or_null("/root/ReplayManager")


func release() -> void:
	for ghost in [base, work, kept]:
		if ghost != null and is_instance_valid(ghost):
			ghost.free()
	base = null
	work = null
	kept = null
	_source = null
	_source_id = 0
	if viewport != null and is_instance_valid(viewport):
		viewport.queue_free()
	viewport = null


# Freezes the live position. Returns false when it cannot be copied.
func begin_turn(source_game) -> bool:
	last_error = ""
	if source_game == null or not is_instance_valid(source_game):
		last_error = "no live match"
		return false
	if not bool(source_game.game_started):
		last_error = "match not started"
		return false
	_source = source_game
	if not _ensure_ghosts():
		return false
	_source_tick = int(_source.current_tick)
	mute()
	_copy_all(_source, base)
	unmute()
	_work_is_stale = true
	_kept_is_stale = true
	return true


# While muted, the ghosts neither spawn particles nor play sounds. This is the
# switch the game uses for its own silent replays, so it must never stay on
# across a frame.
func mute() -> void:
	_muted += 1
	if _muted == 1 and _replay_manager != null:
		_was_resimulating = bool(_replay_manager.resimulating)
		_replay_manager.resimulating = true


func unmute() -> void:
	_muted -= 1
	if _muted == 0 and _replay_manager != null:
		_replay_manager.resimulating = _was_resimulating


# False once the live match moved on, ended or was rewound under us.
func turn_is_current() -> bool:
	return (
		_source != null
		and is_instance_valid(_source)
		and base != null
		and is_instance_valid(base)
		and int(_source.current_tick) == _source_tick
	)


# Projectiles keep running their own _process(), so none are left behind
# between turns.
func end_turn() -> void:
	for ghost in [base, work, kept]:
		if ghost == null or not is_instance_valid(ghost):
			continue
		for object in ghost.objects_node.get_children():
			object.free()
		ghost.objects = []
		ghost.active_objects = []
	_work_is_stale = true
	_kept_is_stale = true


# Brings `work` back to the start of the turn.
func rewind() -> void:
	mute()
	if _work_is_stale:
		_copy_all(base, work)
		_work_is_stale = false
	else:
		_note_changes()
		_copy_changed(base, work, [_changed_in_work])
	unmute()
	_changed_in_work = {1: {}, 2: {}}
	_p1_turn = bool(base.p1_turn)
	_p2_turn = bool(base.p2_turn)


# Sets the position in `work` aside...
func keep() -> void:
	mute()
	_note_changes()
	_declare(work)
	if _kept_is_stale:
		_copy_all(work, kept)
		_kept_is_stale = false
	else:
		_copy_changed(work, kept, [_changed_in_work, _changed_in_kept])
	unmute()
	_changed_in_kept = _changed_in_work.duplicate(true)


# ... and brings it back, as many times as needed.
func return_to_kept() -> void:
	mute()
	_note_changes()
	_copy_changed(kept, work, [_changed_in_work, _changed_in_kept])
	unmute()
	_changed_in_work = _changed_in_kept.duplicate(true)
	_p1_turn = true
	_p2_turn = true


func fighter(id: int):
	return work.get_player(id)


func queue_action(id: int, action: Dictionary) -> void:
	var picked = work.get_player(id)
	picked.queued_action = action.get("name", "Continue")
	picked.queued_data = _copy(action.get("data"))
	picked.queued_extra = _copy(action.get("extra"))
	picked.state_interruptable = false
	picked.state_hit_cancellable = false


# Plays until a player has to choose again. Returns the number of ticks played.
func advance(max_ticks: int) -> int:
	var started = OS.get_ticks_usec()
	mute()
	_p1_turn = false
	_p2_turn = false
	var played = 0
	while played < max_ticks:
		work.tick()
		played += 1
		if work.should_game_end():
			work.game_finished = true
			break
		if work.p1.state_interruptable or work.p2.state_interruptable:
			_open_turn()
			break
	unmute()
	stats["ticks"] += played
	stats["tick_usec"] += OS.get_ticks_usec() - started
	return played


# One tick without opening turns, for measurements.
func tick_raw() -> void:
	mute()
	work.tick()
	unmute()


func turn_is_open() -> bool:
	return bool(work.p1.state_interruptable) and bool(work.p2.state_interruptable)


func _ensure_ghosts() -> bool:
	var source_id = int(_source.get_instance_id())
	if (
		_source_id == source_id
		and base != null
		and is_instance_valid(base)
		and work != null
		and is_instance_valid(work)
		and kept != null
		and is_instance_valid(kept)
	):
		return true
	var next_source = _source
	release()
	_source = next_source
	# Ghosts bring their own Camera2D. An off-screen viewport keeps it, and
	# everything they draw, away from the live picture.
	viewport = Viewport.new()
	viewport.name = "YomiNeuralGhosts"
	viewport.size = Vector2(16, 16)
	viewport.render_target_update_mode = Viewport.UPDATE_DISABLED
	viewport.gui_disable_input = true
	viewport.audio_listener_enable_2d = false
	owner_node.add_child(viewport)
	base = _spawn_ghost()
	work = _spawn_ghost()
	kept = _spawn_ghost()
	if base == null or work == null or kept == null:
		release()
		last_error = "ghost match could not start"
		return false
	for id in [1, 2]:
		_undeclared[id] = _undeclared_variables(base.get_player(id))
	_source_id = source_id
	return true


func _spawn_ghost():
	var ghost = load(GAME_SCENE_PATH).instance()
	ghost.is_ghost = true
	ghost.ghost_hidden = true
	viewport.add_child(ghost)
	var settings = _source.match_data.duplicate()
	# Styles only add aura particles to tick.
	settings.erase("selected_styles")
	if ghost.start_game(true, settings) is bool or ghost.p1 == null or ghost.p2 == null:
		ghost.free()
		return null
	ghost.hide()
	ghost.prediction_enabled = true
	ghost.set_process(false)
	ghost.set_physics_process(false)
	for spawned in [ghost.p1, ghost.p2]:
		spawned.set_process(false)
		spawned.set_physics_process(false)
	return ghost


# Fighter variables that are missing from state_variables. copy_to() skips them,
# so without this they would leak from one simulation into the next.
func _undeclared_variables(owner_fighter) -> Array:
	var names = []
	for property in owner_fighter.get_script().get_script_property_list():
		var name = str(property.name)
		if name in owner_fighter.state_variables or name in GHOST_OWNED or name.begins_with("_c_"):
			continue
		if typeof(owner_fighter.get(name)) in PRIMITIVES:
			names.append(name)
	return names


func _copy_all(from, to) -> void:
	var started = OS.get_ticks_usec()
	for id in [1, 2]:
		_prepare_machine(from.get_player(id).state_machine, to.get_player(id).state_machine)
	from.copy_to(to)
	_settle(from, to)
	stats["full_copies"] += 1
	stats["full_copy_usec"] += OS.get_ticks_usec() - started


# The game lists what is to be copied of a projectile when it is thrown, but not
# for one thrown inside a ghost: a bullet that had bounced got its damage back.
func _declare(ghost) -> void:
	for object in ghost.objects:
		if not is_instance_valid(object) or object.disabled:
			continue
		for state in object.state_machine.states_map.values():
			if state.property_list.empty():
				state.property_list = _declared_variables(state)
				for hitbox in state.all_hitbox_nodes:
					hitbox.property_list = _declared_variables(hitbox)


func _declared_variables(node) -> PoolStringArray:
	var script = node.get_script()
	if not _declared.has(script):
		var names = PoolStringArray()
		for property in script.get_script_property_list():
			var value = node.get(property.name)
			if value != null and (typeof(value) in PRIMITIVES or typeof(value) in VECTORS):
				names.append(property.name)
		_declared[script] = names
	return _declared[script]


func _copy_changed(from, to, changes: Array) -> void:
	var started = OS.get_ticks_usec()
	var maps = {}
	for id in [1, 2]:
		var source = from.get_player(id).state_machine
		var machine = to.get_player(id).state_machine
		var names = {source.state.name: true, machine.state.name: true}
		for changed in changes:
			for name in changed[id]:
				names[name] = true
		maps[id] = machine.states_map
		_views[id].setup(machine.states_map, names.keys())
		machine.states_map = _views[id]
		_prepare_machine(source, machine)
	from.copy_to(to)
	for id in [1, 2]:
		to.get_player(id).state_machine.states_map = maps[id]
	_settle(from, to)
	stats["copies"] += 1
	stats["copy_usec"] += OS.get_ticks_usec() - started


# Adds the states `work` went through since the last copy to _changed_in_work.
func _note_changes() -> void:
	for id in [1, 2]:
		var machine = work.get_player(id).state_machine
		var changed = _changed_in_work[id]
		changed[base.get_player(id).state_machine.state.name] = true
		changed[machine.state.name] = true
		var history = machine.states_stack
		var first = _history_size[id] if history.size() < machine.STACK_SIZE else 0
		for index in range(max(0, first - 1), history.size()):
			changed[history[index].name] = true


func _prepare_machine(from, to) -> void:
	# Some states look at the one before them while being entered.
	var history = from.states_stack
	to.states_stack = []
	if history.size() > 1:
		to.states_stack.append(to.states_map[history[history.size() - 2].name])
	to.queued_states = []
	to.queued_data = []


# copy_to() re-enters the current state, which charges its entry costs a second
# time (meter, air options, penalty), and it does not own everything a finished
# simulation leaves behind. Both are put right here.
func _settle(from, to) -> void:
	to.game_finished = false
	to.forfeit = false
	to.forfeit_player = null
	to.super_freeze_ticks = 0
	to.super_active = false
	to.p1_super = false
	to.p2_super = false
	to.parry_freeze = false
	to.hit_freeze = false
	to.p1_turn = from.p1_turn
	to.p2_turn = from.p2_turn
	for id in [1, 2]:
		var original = from.get_player(id)
		var copy = to.get_player(id)
		original._copy_state_variables_to(copy)
		for name in _undeclared[id]:
			var value = original.get(name)
			if typeof(value) in PRIMITIVES:
				copy.set(name, value)
		copy.is_ghost = true
		copy.dummy = false
		copy.queued_action = null
		copy.queued_data = null
		copy.queued_extra = null
		# The Cowboy adds a move to this list every time he is copied.
		if copy.HOLD_RESTARTS.size() > original.HOLD_RESTARTS.size():
			copy.HOLD_RESTARTS = original.HOLD_RESTARTS.duplicate()
		var machine = copy.state_machine
		_settle_state(original.current_state(), machine)
		_copy_forgotten(original.current_state(), machine.state)
		var size = machine.states_stack.size()
		if size > KEPT_HISTORY:
			machine.states_stack = machine.states_stack.slice(size - KEPT_HISTORY, size - 1)
		if to == work:
			_history_size[id] = machine.states_stack.size()
	for original in from.objects:
		if is_instance_valid(original) and not original.disabled:
			var copy = to.objs_map.get(original.obj_name)
			if copy != null:
				_settle_object(original, copy, to)


# A copy enters the move all over again. When the opponent has changed sides since,
# an air dash forward turns into one backwards on the way in.
func _settle_state(played, machine) -> void:
	if machine.state.name == played.name:
		return
	machine.state.active = false
	machine.state = machine.states_map[played.name]
	machine.state.active = true
	machine.state.data = _copy(played.data)
	machine.states_stack[machine.states_stack.size() - 1] = machine.state


# The game looks up whose projectile it is before the copy knows, so every one of
# them ends up belonging to player 1. Its damage depends on the owner's combo.
func _settle_object(original, copy, to) -> void:
	copy.fighter_owner = to.get_player(original.id)
	copy.disabled = false
	_copy_forgotten(original, copy)
	var state = original.current_state()
	var twin = copy.current_state()
	_copy_forgotten(state, twin)
	twin.queued_state = state.queued_state


# The game copies what had a simple value when the match was loaded. What a move
# or a projectile works out later on is lost: the way a missile faces, where a
# spell will land...
func _copy_forgotten(original, copy) -> void:
	var script = original.get_script()
	if script != copy.get_script():
		return
	if not _forgotten.has(script):
		_forgotten[script] = _forgotten_variables(original)
	for name in _forgotten[script]:
		var value = original.get(name)
		if typeof(value) in PRIMITIVES:
			copy.set(name, value)
		elif value is Dictionary and _is_plain(value):
			copy.set(name, value.duplicate())


func _forgotten_variables(original) -> Array:
	var names = []
	var known = original.get("state_variables")
	if known == null:
		known = Array(original.property_list)
	for property in original.get_script().get_script_property_list():
		var name = str(property.name)
		if name in known or name in GHOST_OWNED or name.begins_with("_c_") or name in REBUILT:
			continue
		if typeof(original.get(name)) in PRIMITIVES or original.get(name) is Dictionary:
			names.append(name)
	return names


func _is_plain(value: Dictionary) -> bool:
	for key in value:
		if not typeof(key) in PRIMITIVES or not typeof(value[key]) in PRIMITIVES:
			return false
	return true


# Same bookkeeping as Game.process_tick() when a turn opens: the other player
# also gets to act, with fewer options when caught in the middle of a move.
func _open_turn() -> void:
	for _pass in range(2):
		if work.p1.state_interruptable and not _p1_turn:
			_offer_turn(work.p2)
			_p1_turn = true
		elif work.p2.state_interruptable and not _p2_turn:
			_offer_turn(work.p1)
			_p2_turn = true


func _offer_turn(other) -> void:
	var state = other.current_state()
	other.busy_interrupt = (
		not other.state_interruptable
		and not (
			state.interruptible_on_opponent_turn
			or other.feinting
			or work.negative_on_hit(other)
		)
	)
	if not other.busy_interrupt:
		state.on_interrupt()
	other.state_interruptable = true


func _copy(value):
	if value is Dictionary or value is Array:
		return value.duplicate(true)
	return value
