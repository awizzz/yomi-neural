extends Reference


func build(game, active_fighter) -> Dictionary:
	if (
		game == null
		or active_fighter == null
		or not is_instance_valid(game)
		or not is_instance_valid(active_fighter)
	):
		return {}
	var opponent = game.p2 if int(_read(active_fighter, "id", 1)) == 1 else game.p1
	if opponent == null or not is_instance_valid(opponent):
		return {}
	return {
		"tick": int(_read(game, "current_tick", 0)),
		"frame": _current_state_tick(active_fighter),
		"self": _fighter(active_fighter),
		"opponent": _fighter(opponent),
		"world": {
			"stage_width": int(_read(game, "stage_width", 0)),
			"ceiling_height": int(_read(game, "ceiling_height", 0)),
			"projectiles": _objects(game),
		},
	}


func _fighter(fighter) -> Dictionary:
	if fighter == null or not is_instance_valid(fighter):
		return {}
	var pos = fighter.get_pos() if fighter.has_method("get_pos") else Vector2.ZERO
	var vel = fighter.get_vel() if fighter.has_method("get_vel") else Vector2.ZERO
	var max_hp = int(_read(fighter, "MAX_HEALTH", max(1, int(_read(fighter, "hp", 1)))))
	return {
		"id": "p1" if int(_read(fighter, "id", 1)) == 1 else "p2",
		"hp": int(_read(fighter, "hp", 0)),
		"max_hp": max_hp,
		"position": {"x": int(pos.x), "y": int(pos.y)},
		"velocity": {"x": int(vel.x), "y": int(vel.y)},
		"meter": _meter(fighter),
		"burst": int(_read(fighter, "bursts_available", 0)),
		"grounded": int(pos.y) <= 0,
		"current_state": _state_name(fighter),
		"combo_count": int(_read(fighter, "combo_count", 0)),
		"blockstun": int(_read(fighter, "blockstun_ticks", 0)),
		"hitlag": int(_read(fighter, "hitlag_ticks", 0)),
		"facing": _facing(fighter),
	}


func _meter(fighter) -> int:
	if fighter == null or not is_instance_valid(fighter):
		return 0
	var bars = int(_read(fighter, "supers_available", 0))
	var max_bar = int(_read(fighter, "MAX_SUPER_METER", 1))
	var partial = int(_read(fighter, "super_meter", 0))
	return bars * max_bar + partial


func _facing(fighter) -> String:
	if fighter != null and is_instance_valid(fighter) and fighter.has_method("get_facing_int"):
		return "right" if int(fighter.get_facing_int()) == 1 else "left"
	return "unknown"


func _state_name(fighter) -> String:
	if fighter == null or not is_instance_valid(fighter) or not fighter.has_method("current_state"):
		return ""
	var state = fighter.current_state()
	return str(_read(state, "state_name", ""))


func _current_state_tick(fighter) -> int:
	if fighter == null or not is_instance_valid(fighter) or not fighter.has_method("current_state"):
		return 0
	return int(_read(fighter.current_state(), "current_tick", 0))


func _objects(game) -> Array:
	var result = []
	if game == null or not is_instance_valid(game):
		return result
	var objects = _read(game, "objects", [])
	if not (objects is Array):
		return result
	for obj in objects:
		if obj == null or not is_instance_valid(obj):
			continue
		var pos = obj.get_pos() if obj.has_method("get_pos") else Vector2.ZERO
		result.append({
			"type": str(obj.name),
			"position": {"x": int(pos.x), "y": int(pos.y)},
		})
	return result


func _read(target, property_name: String, fallback):
	if target == null or typeof(target) != TYPE_OBJECT or not is_instance_valid(target):
		return fallback
	for info in target.get_property_list():
		if str(info.get("name", "")) == property_name:
			return target.get(property_name)
	return fallback
