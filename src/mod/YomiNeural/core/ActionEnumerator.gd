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
		var action = {
			"name": str(_read(button, "action_name", "")),
			"label": _label(button, state),
			"category": _category(button, state),
			"startup": _int_or_null(state, ["startup", "startup_frames", "iasa"]),
			"active": _int_or_null(state, ["active", "active_frames"]),
			"recovery": _int_or_null(state, ["recovery", "recovery_frames"]),
			"damage": _int_or_null(state, ["damage", "base_damage"]),
			"range": _float_or_null(state, ["range", "attack_range"]),
			"meter_cost": int(_first_property(state, ["meter_cost", "super_cost"], 0)),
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
	var explicit = _first_property(state, ["category", "action_type", "type"], "")
	if str(explicit) != "":
		return str(explicit).to_lower()
	var name = str(_read(button, "action_name", "")).to_lower()
	if "block" in name or "parry" in name:
		return "defense"
	if "grab" in name or "throw" in name:
		return "grab"
	if "dash" in name or "walk" in name or "jump" in name:
		return "movement"
	if name in ["wait", "hold"]:
		return "wait"
	return "attack"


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
