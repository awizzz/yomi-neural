extends Reference

# What each move actually does, measured by playing it once in an empty corner
# of the ghost match: which areas it hits and when, how far it carries, when
# the character is free again. Hitbox properties alone miss all of that for
# moves that travel, chain into other states or throw projectiles.
#
# Boxes are stored relative to where the move started, facing right.

const RECORD_TICKS := 48
const LAUNCH_HEIGHT := -120

var _books := {}


func clear() -> void:
	_books = {}


func book(fighter) -> Dictionary:
	if not _books.has(fighter.filename):
		_books[fighter.filename] = {}
	return _books[fighter.filename]


func entry(fighter, state_name: String) -> Dictionary:
	return book(fighter).get(state_name, {})


func can_hit(info: Dictionary) -> bool:
	return not info.empty() and (not info["boxes"].empty() or info.get("homing", -1) > 0)


# States of this fighter that were never measured.
func pending(fighter) -> Array:
	var known = book(fighter)
	var names = []
	for category in fighter.action_cancels:
		for state in fighter.action_cancels[category]:
			if state.show_in_menu and not known.has(state.state_name) and not state.state_name in names:
				names.append(state.state_name)
	return names


func measure(sim, id: int, state_name: String, settings) -> void:
	sim.rewind()
	var me = sim.fighter(id)
	var rival = sim.fighter(2 if id == 1 else 1)
	var state = me.state_machine.get_state(state_name)
	if state == null:
		return
	var airborne = state.air_type == CharacterState.AirType.Aerial
	sim.mute()
	_stage(me, rival, airborne)
	sim.unmute()
	var start = me.get_pos()
	var facing = me.get_facing_int()
	var info = {
		"name": state_name,
		"boxes": [],
		"startup": -1,
		"damage": 0,
		"throw": false,
		"projectile": false,
		"bounces": false,
		"free_at": RECORD_TICKS,
		"path_x": [0],
		"path_y": [0],
		"reach": 0,
		"aimed": _is_aimed(state),
		"homing": -1,
		"type": state.type,
		"airborne": airborne,
	}
	var rival_hp = int(rival.hp)
	sim.queue_action(id, {
		"name": state_name,
		"data": settings.default_value(me, state),
		"extra": settings.default_extra(me, state),
	})
	sim.queue_action(rival.id, {"name": "Continue", "data": null, "extra": null})
	for tick in range(1, RECORD_TICKS + 1):
		sim.tick_raw()
		_collect(info, tick, me.get_active_hitboxes(), start, facing, false)
		for object in sim.work.active_objects:
			if is_instance_valid(object) and not object.disabled and object.id == id:
				_collect(info, tick, object.get_active_hitboxes(), start, facing, true)
				# Bullets: they go where they are pointed and come back off the floor.
				if object.get("NEW_BULLET"):
					info["bounces"] = true
		var here = me.get_pos()
		info["path_x"].append((here.x - start.x) * facing)
		info["path_y"].append(here.y - start.y)
		# The rival stands half a stage away: only a move that goes and finds
		# them can have connected.
		if info["homing"] < 0 and not info["projectile"] and rival.current_state().is_hurt_state:
			info["homing"] = tick
		if me.state_interruptable and info["free_at"] == RECORD_TICKS:
			info["free_at"] = tick
			if not _has_objects(sim.work, id):
				break
	if info["homing"] > 0:
		info["damage"] = max(info["damage"], rival_hp - int(rival.hp))
	book(me)[state_name] = info


func _stage(me, rival, airborne: bool) -> void:
	for fighter in [me, rival]:
		var lifted = airborne and fighter == me
		fighter.change_state("Fall" if lifted else "Wait")
		fighter.set_pos(-250 if fighter == me else 250, LAUNCH_HEIGHT if lifted else 0)
		fighter.set_vel("0", "0")
		fighter.reset_pushback()
		fighter.hitlag_ticks = 0
		fighter.blockstun_ticks = 0
		fighter.supers_available = fighter.MAX_SUPERS
		fighter.air_movements_left = 5
		fighter.busy_interrupt = false
		fighter.update_grounded()
		fighter.update_data()
	me.set_facing(1, true)
	rival.set_facing(-1, true)
	me.update_data()
	rival.update_data()


func _collect(info: Dictionary, tick: int, hitboxes: Array, start, facing: int, from_projectile: bool) -> void:
	for hitbox in hitboxes:
		if hitbox.hitbox_type == Hitbox.HitboxType.Detect:
			continue
		var area = hitbox.get_aabb()
		if not (area is Dictionary):
			continue
		var left = (area.x1 - start.x) * facing
		var right = (area.x2 - start.x) * facing
		info["boxes"].append([
			tick,
			min(left, right),
			max(left, right),
			area.y1 - start.y,
			area.y2 - start.y,
			hitbox.damage,
			hitbox is ThrowBox,
			hitbox.hits_vs_aerial,
			hitbox.hits_vs_grounded,
			hitbox.hits_otg,
			hitbox.hit_height == Hitbox.HitHeight.Low,
		])
		if info["startup"] < 0:
			info["startup"] = tick
		info["damage"] = max(info["damage"], hitbox.damage)
		info["reach"] = max(info["reach"], max(abs(left), abs(right)))
		if hitbox is ThrowBox:
			info["throw"] = true
		if from_projectile:
			info["projectile"] = true


func _is_aimed(state) -> bool:
	if state.data_ui_scene == null:
		return false
	var scene_state = state.data_ui_scene.get_state()
	for index in range(scene_state.get_node_count()):
		var instance = scene_state.get_node_instance(index)
		if instance == null:
			continue
		var file = instance.resource_path.get_file()
		if file in ["XYPlot.tscn", "8Way.tscn"]:
			return true
	return false


func _has_objects(game, id: int) -> bool:
	for object in game.active_objects:
		if is_instance_valid(object) and not object.disabled and object.id == id:
			return true
	return false


# First moment the move would touch a target, as [ticks from now, damage, is a
# throw, is low], or an empty array. `from_tick` is how far into the move the
# attacker already is. `target` comes from describe_target().
func first_contact(info: Dictionary, target: Dictionary, from_tick: int = 0) -> Array:
	var homing = info.get("homing", -1)
	if homing > 0:
		if homing <= from_tick:
			return []
		return [homing - from_tick, info["damage"], info["throw"], false]
	if info.get("bounces", false):
		target = _down_the_barrel(info, target)
	var shift_x = 0
	var shift_y = 0
	if from_tick > 0 and info.has("path_x"):
		var index = min(from_tick, info["path_x"].size() - 1)
		shift_x = info["path_x"][index]
		shift_y = info["path_y"][index]
	for box in info.get("boxes", []):
		var wait = box[0] - from_tick
		if wait <= 0:
			continue
		if not box[7 if target.airborne else 8]:
			continue
		if target.otg and not box[9]:
			continue
		var there = target_after(target, wait)
		var x = there.x + shift_x
		var y = there.y + shift_y
		if (
			box[1] <= x + target.half_width
			and box[2] >= x - target.half_width
			and box[3] <= y + target.half_height
			and box[4] >= y - target.half_height
		):
			return [wait, box[5], box[6], box[10]]
	return []


# A shot was measured straight ahead but can be fired at any angle: what counts
# is how far away the target is.
func _down_the_barrel(info: Dictionary, target: Dictionary) -> Dictionary:
	if info["boxes"].empty():
		return target
	var muzzle = (info["boxes"][0][3] + info["boxes"][0][4]) / 2.0
	var ahead = target.duplicate()
	ahead["x"] = Vector2(target["x"], target["y"] - muzzle).length()
	ahead["y"] = muzzle
	ahead["floor"] = muzzle
	ahead["vy"] = 0.0
	ahead["gravity"] = 0.0
	return ahead


# Where the target will be, if nothing else happens to it.
func target_after(target: Dictionary, ticks: int) -> Vector2:
	var elapsed = max(0, ticks - target.hitlag)
	var y = target.y
	if target.airborne:
		y = min(target.floor, y + target.vy * elapsed + 0.5 * target.gravity * elapsed * elapsed)
	return Vector2(target.x + target.vx * elapsed, y)


# Same shape as a measured entry, from the hitboxes of a state alone. Covers
# follow-up states that never appear in the move list.
func rough_entry(state) -> Dictionary:
	var info = {"name": state.state_name, "boxes": [], "damage": 0, "throw": false, "projectile": false}
	for hitbox in state.all_hitbox_nodes:
		if hitbox.hitbox_type == Hitbox.HitboxType.Detect:
			continue
		var last = hitbox.start_tick + (12 if hitbox.looping or hitbox.always_on else hitbox.active_ticks)
		for tick in range(hitbox.start_tick, last):
			info["boxes"].append([
				tick + 1,
				hitbox.x - hitbox.width,
				hitbox.x + hitbox.width,
				hitbox.y - hitbox.height,
				hitbox.y + hitbox.height,
				hitbox.damage,
				hitbox is ThrowBox,
				hitbox.hits_vs_aerial,
				hitbox.hits_vs_grounded,
				hitbox.hits_otg,
				hitbox.hit_height == Hitbox.HitHeight.Low,
			])
		info["damage"] = max(info["damage"], hitbox.damage)
	return info


func current_entry(fighter) -> Dictionary:
	var state = fighter.current_state()
	var known = book(fighter)
	if not known.has(state.state_name):
		known[state.state_name] = rough_entry(state)
	return known[state.state_name]


# The rival as an attacker sees it: relative position with the attacker facing
# right. Pass the real facing for a move that is already under way, and `spot`
# when they attack from somewhere else than where they stand.
func describe_target(attacker, rival, facing: int = 0, spot: Dictionary = {}) -> Dictionary:
	var mine = spot["pos"] if not spot.empty() else attacker.get_pos()
	var theirs = rival.get_pos()
	if facing == 0:
		facing = 1 if theirs.x >= mine.x else -1
	var speed = rival.get_vel()
	var box = rival.hurtbox
	var airborne = not rival.is_grounded()
	return {
		"x": float((theirs.x - mine.x + box.x_facing()) * facing),
		"y": float(theirs.y - mine.y + box.y),
		"floor": float(-mine.y + box.y),
		"vx": float(speed.x) * facing * (0.9 if airborne else 0.55),
		"vy": float(speed.y),
		"gravity": 0.25 if rival.current_state().is_hurt_state else 0.5,
		"half_width": float(box.width),
		"half_height": float(box.height),
		"airborne": airborne,
		"otg": rival.is_otg(),
		"hitlag": int(rival.hitlag_ticks),
	}
