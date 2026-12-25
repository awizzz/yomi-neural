extends Reference

# Turns a move's own settings panel (direction wheel, slider, switches...) into
# concrete values the AI can try. Every character, modded ones included, builds
# those panels from the same few controls, so nothing here is per character.
#
# The panels are private copies kept in an off-screen viewport: the player's own
# buttons are never touched.

const FULL_CIRCLE := 8
const MAX_COMBINATIONS := 14
# Directions that mean nothing unless the switch they belong to is on.
const BELONGS_TO := {"fly_dir": "fly_enabled", "release_dir": "release", "bounce": "nade_activated"}

var host = null
var _panels := {}
var _extras := {}


func setup(offscreen_parent) -> void:
	host = offscreen_parent


func clear() -> void:
	for panel in _panels.values():
		if panel != null and is_instance_valid(panel):
			panel.queue_free()
	for extra in _extras.values():
		if extra != null and is_instance_valid(extra):
			extra.queue_free()
	_panels = {}
	_extras = {}


# Values to try for one move. Always returns at least one entry. `aims` are the
# directions worth trying on a direction wheel; without them the wheel is
# sampled all around.
func options(fighter, state, aims: Array = []) -> Array:
	var panel = _panel(fighter, state)
	if panel == null:
		return [null]
	_refresh_panel(panel, fighter)
	var controls = []
	for child in panel.get_children():
		if child.has_method("get_data") and child.visible:
			controls.append(child)
	if controls.empty():
		return [_plain(panel.get_data())]

	var per_control = []
	for control in controls:
		per_control.append(_control_values(control, fighter, aims))
	# Full product when small, otherwise vary one control at a time around the
	# first value of the others.
	var total = 1
	for values in per_control:
		total *= max(1, values.size())
	var picks = []
	if total <= MAX_COMBINATIONS:
		picks = _product(per_control)
	else:
		var base = []
		for values in per_control:
			base.append(values[0] if not values.empty() else null)
		picks.append(base)
		for index in range(per_control.size()):
			for value in per_control[index].slice(1, per_control[index].size() - 1) if per_control[index].size() > 1 else []:
				var pick = base.duplicate()
				pick[index] = value
				picks.append(pick)

	var result = []
	var seen = {}
	for pick in picks:
		for index in range(controls.size()):
			_set_control(controls[index], pick[index])
		var data = _plain(panel.get_data())
		var key = to_json(data)
		if not seen.has(key):
			seen[key] = true
			result.append(data)
	return result if not result.empty() else [_plain(panel.get_data())]


# One value, with every direction pointed along `aim`.
func aimed_value(fighter, state, aim: Vector2, facing: int = 0):
	var panel = _panel(fighter, state)
	if panel == null:
		return null
	_refresh_panel(panel, fighter, facing)
	for control in panel.get_children():
		if control.has_method("get_limit_center"):
			_set_control(control, aim)
		elif control.has_method("set_dir_from_data") and not control.get_buttons().empty():
			var wanted = _compass_name(aim)
			var button = control.get_button(wanted)
			if button != null and not button.disabled:
				_set_control(control, wanted)
	return _plain(panel.get_data())


func _compass_name(aim: Vector2) -> String:
	if aim.length() < 0.2:
		return "Neutral"
	var names = ["E", "SE", "S", "SW", "W", "NW", "N", "NE"]
	return names[int(round(aim.angle() / (TAU / 8.0))) & 7]


func default_value(fighter, state):
	var panel = _panel(fighter, state)
	if panel == null:
		return null
	_refresh_panel(panel, fighter)
	return _plain(panel.get_data())


# The character-specific switches ("extra") the game would send with a move.
func default_extra(fighter, state = null) -> Dictionary:
	var extra = _extra_panel(fighter)
	var result = {
		"DI": {"x": 0, "y": 0},
		"reverse": false,
		"feint": false,
		"prediction": -1,
	}
	if extra == null:
		return result
	_refresh_extra(extra, fighter, state)
	var values = extra.get_extra()
	if values is Dictionary:
		for key in values.keys():
			if not result.has(key):
				result[key] = _plain(values[key])
	return result


# default_extra(), then every switch the character can flip now, with every
# direction it can be pointed in.
func extra_variants(fighter, state = null) -> Array:
	var base = default_extra(fighter, state)
	var result = [base]
	var extra = _extra_panel(fighter)
	if extra == null:
		return result
	var seen = {to_json(base): true}
	var controls = _extra_controls(extra)
	_refresh_extra(extra, fighter, state)
	var toggles = [null]
	for control in controls:
		if control is BaseButton and _usable(control):
			toggles.append(control)
	# Wheels that do something on their own need not be tried with every switch.
	var alone = []
	for toggle in toggles:
		_refresh_extra(extra, fighter, state)
		_flip(toggle)
		_note_variant(extra, base, seen, result)
		for control in controls:
			if control is BaseButton or not control.visible or (toggle != null and control in alone):
				continue
			var known = result.size()
			for value in _control_values(control, fighter, []):
				_refresh_extra(extra, fighter, state)
				_flip(toggle)
				_set_control(control, value)
				_note_variant(extra, base, seen, result)
			if toggle == null and result.size() > known:
				alone.append(control)
	return result


# Through `pressed`, so that the panel shows the wheel that goes with it.
func _flip(toggle) -> void:
	if toggle != null:
		toggle.pressed = not toggle.pressed


func _note_variant(extra, base: Dictionary, seen: Dictionary, result: Array) -> void:
	var variant = base.duplicate(true)
	var read = extra.get_extra()
	for key in read.keys():
		if not (key in ["DI", "reverse", "feint", "prediction"]):
			variant[key] = _plain(read[key])
	for key in BELONGS_TO:
		if variant.has(key) and not variant.get(BELONGS_TO[key], false):
			variant[key] = base[key]
	var key_text = to_json(variant)
	if not seen.has(key_text):
		seen[key_text] = true
		result.append(variant)


func _extra_controls(extra) -> Array:
	var found = []
	var pending = extra.get_children()
	while not pending.empty():
		var node = pending.pop_front()
		if node is BaseButton and node.toggle_mode:
			found.append(node)
		elif node.has_method("get_data") and not (node is BaseButton):
			found.append(node)
			continue
		pending += node.get_children()
	return found


func _usable(control) -> bool:
	if not control.is_visible_in_tree():
		return false
	return not (control is BaseButton and control.disabled)


func _refresh_extra(extra, fighter, state) -> void:
	extra.fighter = fighter
	extra.show_options()
	extra.reset()
	extra.selected_move_will_restart = true
	extra.update_selected_move(state)


func _extra_panel(fighter):
	var key = "%s:%d" % [fighter.filename, fighter.id]
	if _extras.has(key) and is_instance_valid(_extras[key]):
		return _extras[key]
	if fighter.player_extra_params_scene == null:
		return null
	var extra = fighter.player_extra_params_scene.instance()
	extra.set_fighter(fighter)
	host.add_child(extra)
	_quiet(extra)
	_extras[key] = extra
	return extra


func _panel(fighter, state):
	if state == null or state.data_ui_scene == null:
		return null
	var key = "%s:%d:%s" % [fighter.filename, fighter.id, state.state_name]
	if _panels.has(key) and is_instance_valid(_panels[key]):
		return _panels[key]
	var panel = state.data_ui_scene.instance()
	panel.fighter = fighter
	panel.state = state
	host.add_child(panel)
	_quiet(panel)
	_panels[key] = panel
	return panel


func _refresh_panel(panel, fighter, facing: int = 0) -> void:
	panel.fighter = fighter
	panel.set_facing(facing if facing != 0 else fighter.get_facing_int())
	panel.fighter_update()


# Off-screen copies must not react to the mouse or steal hotkeys.
func _quiet(node) -> void:
	node.set_process(false)
	node.set_process_input(false)
	node.set_physics_process(false)
	for child in node.get_children():
		_quiet(child)


func _control_values(control, fighter, aims: Array) -> Array:
	if control.has_method("get_limit_center"):
		return _wheel_values(control, aims)
	if control.has_method("set_dir_from_data"):
		return _eight_way_values(control)
	if control.has_method("set_height"):
		return [true, false]
	if control.has_node("HSlider"):
		var slider = control.get_node("HSlider")
		return _spread(slider.min_value, slider.max_value, slider.value, 5)
	if control.has_node("Direction") and control.get_node("Direction") is Range:
		var range_control = control.get_node("Direction")
		return _spread(range_control.min_value, range_control.max_value, range_control.value, 3)
	if control is OptionButton:
		var indexes = []
		for index in range(control.get_item_count()):
			if not control.is_item_disabled(index):
				indexes.append(index)
		return indexes
	if control is BaseButton:
		return [control.pressed, not control.pressed]
	return [null]


# Direction wheels: the default, the aimed directions, then the compass.
func _wheel_values(control, aims: Array) -> Array:
	var wanted = [control.get_default_value()]
	if not aims.empty():
		wanted = aims.duplicate()
	else:
		for step in range(FULL_CIRCLE):
			wanted.append(Vector2.RIGHT.rotated(TAU * step / FULL_CIRCLE))
		if not control.always_max and control.min_length < 0.5:
			wanted.append(Vector2.ZERO)
	var values = []
	var seen = {}
	for vector in wanted:
		_set_control(control, vector)
		var key = to_json(control.get_data())
		if not seen.has(key):
			seen[key] = true
			values.append(vector)
	return values


func _eight_way_values(control) -> Array:
	var values = []
	if control.pressed_button != null:
		values.append(control.pressed_button.name)
	for button in control.get_buttons():
		if not button.disabled and not (button.name in values):
			values.append(button.name)
	return values


func _spread(low: float, high: float, current: float, count: int) -> Array:
	var values = [current]
	for step in range(count):
		var value = round(lerp(low, high, float(step) / float(max(1, count - 1))))
		if not value in values:
			values.append(value)
	return values


func _set_control(control, value) -> void:
	if value == null:
		return
	if control.has_method("get_limit_center"):
		control.update_value(value * control.panel_radius, false)
	elif control.has_method("set_dir_from_data"):
		var button = control.get_button(value)
		if button != null and not button.disabled:
			if control.pressed_button != null:
				control.pressed_button.set_pressed_no_signal(false)
			control._on_button_pressed_no_signal(button)
	elif control.has_method("set_height"):
		control.high.set_pressed_no_signal(value)
		control.low.set_pressed_no_signal(not value)
	elif control.has_node("HSlider"):
		control.get_node("HSlider").value = value
	elif control.has_node("Direction") and control.get_node("Direction") is Range:
		control.get_node("Direction").value = value
	elif control is OptionButton:
		control.select(value)
	elif control is BaseButton:
		control.set_pressed_no_signal(value)


func _product(lists: Array) -> Array:
	var rows = [[]]
	for values in lists:
		var next = []
		for row in rows:
			if values.empty():
				next.append(row + [null])
			for value in values:
				next.append(row + [value])
		rows = next
	return rows


func _plain(value):
	if value is Dictionary or value is Array:
		return value.duplicate(true)
	return value
