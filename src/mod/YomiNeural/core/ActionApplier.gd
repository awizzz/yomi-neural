extends Reference


func apply(action: Dictionary, fighter, action_buttons = null):
	if fighter == null or not is_instance_valid(fighter):
		return {"applied": false, "error": "fighter missing"}
	var action_name = str(action.get("name", ""))
	if action_name == "":
		return {"applied": false, "error": "action name missing"}
	var data = action.get("data")
	var extra = _normalize_extra(action.get("extra", {}))

	# Live YOMI does more than emit action_selected. A real click first selects
	# the native button, then _on_submit_pressed() waits two idle frames, waits
	# for can_lock_in, reads move-specific data and finally submits the action.
	# Await that exact coroutine so data-heavy moves and AI-vs-AI use the same
	# lock-in lifecycle as a human player.
	if action_buttons != null and is_instance_valid(action_buttons):
		if action_buttons.get("active") != true:
			return {"applied": false, "error": "action panel inactive"}
		var button = action.get("button")
		if button == null or not is_instance_valid(button):
			return {"applied": false, "error": "native action button missing"}
		if not action_buttons.has_method("on_action_selected"):
			return {"applied": false, "error": "native selection hook unavailable"}
		if not action_buttons.has_method("_on_submit_pressed"):
			return {"applied": false, "error": "native lock-in hook unavailable"}

		action_buttons.call("on_action_selected", action_name, button)
		var submission = action_buttons.call("_on_submit_pressed")
		if submission is GDScriptFunctionState:
			yield(submission, "completed")

		# Capture the state immediately after YOMI's own lock-in coroutine
		# completes. This is intentionally diagnostic as well as defensive.
		var queued_action = fighter.get("queued_action")
		var state_interruptable = fighter.get("state_interruptable")
		var panel_active = action_buttons.get("active")
		var locked_in = action_buttons.get("locked_in")
		return {
			"applied": true,
			"path": "action_buttons.native_lock_in",
			"action": action_name,
			"commit_state": {
				"queued_action": queued_action,
				"state_interruptable": state_interruptable,
				"panel_active": panel_active,
				"locked_in": locked_in,
			},
		}

	# Fallback for non-UI/headless contexts. This queues the Fighter action but
	# does not provide YOMI's UI turn-ended signal, so live matches should never
	# prefer this path when ActionButtons exists.
	if fighter.has_method("on_action_selected"):
		fighter.call("on_action_selected", action_name, data, extra)
		return {"applied": true, "path": "fighter.on_action_selected_fallback", "action": action_name}
	if fighter.has_signal("action_selected"):
		fighter.emit_signal("action_selected", action_name, data, extra)
		return {"applied": true, "path": "action_selected signal fallback", "action": action_name}
	return {"applied": false, "error": "native action hook unavailable"}


func _normalize_extra(extra) -> Dictionary:
	var result = extra.duplicate(true) if extra is Dictionary else {}
	var di = result.get("DI", result.get("di", {"x": 0, "y": 0}))
	if di is Dictionary:
		result["DI"] = {"x": str(int(di.get("x", 0))), "y": str(int(di.get("y", 0)))}
	if result.has("di"):
		result.erase("di")
	result["feint"] = bool(result.get("feint", false))
	result["reverse"] = bool(result.get("reverse", false))
	var prediction = result.get("prediction", -1)
	result["prediction"] = -1 if prediction == null or prediction is Dictionary else int(prediction)
	return result
