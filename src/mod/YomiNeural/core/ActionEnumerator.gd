extends Reference


func find_for_player(tree: SceneTree, player_id: String):
	if tree == null:
		return null
	var root = tree.get_root()
	if root == null or not is_instance_valid(root):
		return null
	var node_name = "P1ActionButtons" if player_id == "p1" else "P2ActionButtons"
	return root.find_node(node_name, true, false)


func enumerate(action_buttons, fighter) -> Array:
	var result = []
	if action_buttons == null or not is_instance_valid(action_buttons):
		return result
	var buttons = _read(action_buttons, "buttons", [])
	if not (buttons is Array):
		return result
	for button in buttons:
		if button == null or not is_instance_valid(button):
			continue
		if _read(button, "visible", true) == false or _read(button, "disabled", false) == true:
			continue
		var state = _read(button, "state", null)
		var hitbox_stats = _hitbox_stats(state)
		var action = {
			"name": str(_read(button, "action_name", "")),
			"label": _label(button, state),
			"category": _category(button, state),
			"startup": hitbox_stats.get("startup"),
			"active": hitbox_stats.get("active"),
			"recovery": _recovery(state, hitbox_stats.get("startup")),
			"damage": hitbox_stats.get("damage"),
			"range": hitbox_stats.get("range"),
			"meter_cost": int(_first_property(state, ["super_level_", "super_level", "meter_cost", "super_cost"], 0)),
			"button": button,
			"data": _default_data(button),
			"extra": _default_extra(fighter),
		}
		if action["name"] != "":
			result.append(action)
	return result


func _label(button, state) -> String:
	var title = _read(state, "title", null)
	if title != null and str(title) != "":
		return str(title)
	return str(_read(button, "action_name", ""))


func _category(button, state) -> String:
	var name = str(_read(button, "action_name", "")).to_lower()
	if "parry" in name or "block" in name or name == "defensiveburst":
		return "defense"
	if "grab" in name or "throw" in name:
		return "grab"
	if (
		"dash" in name
		or "teleport" in name
		or "roll" in name
		or "walk" in name
		or "jump" in name
		or name in ["fall", "wait", "continue"]
	):
		return "movement"
	if state != null and typeof(state) == TYPE_OBJECT and is_instance_valid(state):
		if state.has_method("get_ui_category"):
			var ui_category = str(state.call("get_ui_category")).to_lower()
			if ui_category in ["movement", "attack", "special", "super", "defense"]:
				return ui_category
		var type_value = _read(state, "type", null)
		if type_value != null:
			var mapping = {
				0: "movement",
				1: "attack",
				2: "special",
				3: "super",
				4: "defense",
			}
			if mapping.has(int(type_value)):
				return mapping[int(type_value)]
	return "attack"


func _hitbox_stats(state) -> Dictionary:
	if state == null or typeof(state) != TYPE_OBJECT or not is_instance_valid(state):
		return {"startup": null, "active": null, "damage": null, "range": null}
	var nodes = _read(state, "all_hitbox_nodes", [])
	if not (nodes is Array) or nodes.empty():
		return {"startup": null, "active": null, "damage": 0, "range": 0.0}
	var startup = null
	var active = 0
	var damage = 0
	var reach = 0.0
	for hitbox in nodes:
		if hitbox == null or typeof(hitbox) != TYPE_OBJECT or not is_instance_valid(hitbox):
			continue
		var start_tick = int(_read(hitbox, "start_tick", _read(state, "earliest_hitbox", 0)))
		startup = start_tick if startup == null else min(int(startup), start_tick)
		active = max(active, int(_read(hitbox, "active_ticks", 0)))
		damage = max(damage, int(_read(hitbox, "damage", 0)))
		var x = abs(float(_read(hitbox, "x", 0)))
		var width = abs(float(_read(hitbox, "width", 0)))
		reach = max(reach, x + width)
	return {
		"startup": startup,
		"active": active,
		"damage": damage,
		"range": reach,
	}


func _recovery(state, startup):
	if state == null or typeof(state) != TYPE_OBJECT or not is_instance_valid(state):
		return null
	var anim_length = int(_read(state, "anim_length", 0))
	var iasa = int(_read(state, "iasa_at", -1))
	var usable_until = iasa if iasa >= 0 else anim_length
	if startup == null:
		return max(0, usable_until)
	return max(0, usable_until - int(startup))


func _default_data(button):
	var data_node = _read(button, "data_node", null)
	if data_node != null and is_instance_valid(data_node) and data_node.has_method("get_data"):
		return data_node.get_data()
	return null


func _default_extra(fighter) -> Dictionary:
	var extra = {
		"DI": {"x": "0", "y": "0"},
		"feint": false,
		"reverse": false,
		"prediction": -1,
	}
	if fighter != null and is_instance_valid(fighter) and fighter.has_method("get_extra"):
		var native = fighter.get_extra()
		if native is Dictionary:
			for key in native.keys():
				extra[key] = native[key]
	return extra


func _int_or_null(target, names: Array):
	var value = _first_property(target, names, null)
	return null if value == null else int(value)


func _float_or_null(target, names: Array):
	var value = _first_property(target, names, null)
	return null if value == null else float(value)


func _first_property(target, names: Array, fallback):
	for name in names:
		var value = _read(target, str(name), null)
		if value != null:
			return value
	return fallback


func _read(target, property_name: String, fallback):
	if target == null or typeof(target) != TYPE_OBJECT or not is_instance_valid(target):
		return fallback
	for info in target.get_property_list():
		if str(info.get("name", "")) == property_name:
			return target.get(property_name)
	return fallback
