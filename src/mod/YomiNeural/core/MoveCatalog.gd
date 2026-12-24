extends Reference

# Lists what a fighter may do right now, read from the fighter itself instead of
# the action buttons, so it also works inside simulated positions. The rules
# follow ActionButtons.update_buttons().

const CONTINUE := "Continue"


# Every state the fighter could pick, without "Continue".
# `spot` is where the fighter acts from: nothing for where they stand, or what
# image_of() returned.
func legal_states(fighter, spot: Dictionary = {}) -> Array:
	var result = []
	if fighter == null or not is_instance_valid(fighter):
		return result
	var machine = fighter.state_machine
	var current = machine.state
	if current == null:
		return result
	var busy = bool(fighter.busy_interrupt)
	var turbo = bool(fighter.turbo_mode)
	var hit_cancel = bool(fighter.state_hit_cancellable)
	var interruptable = bool(fighter.state_interruptable)
	var seen = {}

	if bool(fighter.extremely_turbo_mode) and not busy:
		for category in fighter.action_cancels:
			for option in fighter.action_cancels[category]:
				if option.show_in_menu and not seen.has(option.state_name):
					seen[option.state_name] = true
					result.append(option)
		return result

	var exceptions = current.hit_cancel_exceptions if hit_cancel else current.interrupt_exceptions
	for category in _cancel_categories(fighter, current, busy, turbo, hit_cancel):
		if not spot.empty():
			category = (
				category.replace("Grounded", "Aerial") if spot["airborne"]
				else category.replace("Aerial", "Grounded")
			)
		if not fighter.action_cancels.has(category):
			continue
		for option in fighter.action_cancels[category]:
			var name = option.state_name
			if seen.has(name) or not option.show_in_menu:
				continue
			if name == current.state_name and not turbo:
				if hit_cancel and not current.self_hit_cancellable:
					continue
				if not hit_cancel and not current.self_interruptable:
					continue
			if (hit_cancel or interruptable) and name in exceptions:
				continue
			if _shares(exceptions, option.interrupt_from):
				continue
			if hit_cancel and interruptable and _shares(current.interrupt_exceptions, option.interrupt_from):
				continue
			if not option.allowed_in_stance():
				continue
			var flying = not spot.empty() and spot["airborne"]
			var landed = not spot.empty() and not spot["airborne"]
			if not option.is_usable_with_grounded_check(flying, landed):
				continue
			if not spot.empty() and option.type == CharacterState.ActionType.Defense:
				continue
			seen[name] = true
			result.append(option)
	return result


# The Cowboy can leave an image of himself behind, then go back to it and attack
# from there in the same turn. Returns that second spot with the switches that
# take him there, or nothing.
func image_of(fighter) -> Dictionary:
	var name = fighter.get("after_image_object")
	if name == null or fighter.busy_interrupt or fighter.opponent.combo_count > 0:
		return {}
	var image = fighter.obj_from_name(name)
	if image == null or not is_instance_valid(image) or image.disabled:
		return {}
	if fighter.current_state().get("disable_aerial_movement"):
		return {}
	if not fighter.is_grounded() and fighter.air_movements_left <= 0:
		return {}
	var pos = image.get_pos()
	var airborne = pos.y < 0
	return {
		"pos": pos,
		"airborne": airborne,
		"extra": {"shift": true, "input_aerial": airborne, "input_grounded": not airborne},
	}


# Where this fighter can act from this turn.
func spots(fighter) -> Array:
	var image = image_of(fighter)
	return [{}] if image.empty() else [{}, image]


func _cancel_categories(fighter, current, busy: bool, turbo: bool, hit_cancel: bool) -> Array:
	if busy:
		return current.busy_interrupt_into
	var categories = (current.hit_cancel_into if hit_cancel else current.interrupt_into).duplicate()
	var opponent_state = fighter.opponent.current_state()
	if turbo and opponent_state.state_name != "Grabbed":
		categories.append("Grounded" if fighter.is_grounded() else "Aerial")
	if (
		fighter.feinting
		and fighter.should_free_cancel_allow_grounded_and_aerial_states()
		and opponent_state.busy_interrupt_type != CharacterState.BusyInterrupt.Hurt
	):
		categories.append("Grounded")
		categories.append("Aerial")
	return categories


func _shares(left: Array, right: Array) -> bool:
	if left.empty():
		return false
	for item in left:
		if item in right:
			return true
	return false
