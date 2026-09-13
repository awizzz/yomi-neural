extends Reference


func apply(action: Dictionary, fighter, action_buttons = null) -> Dictionary:
	if fighter == null or not is_instance_valid(fighter):
		return {"applied": false, "error": "fighter missing"}
	var action_name = str(action.get("name", ""))
	if action_name == "":
		return {"applied": false, "error": "action name missing"}
	var data = action.get("data")
	var extra = _normalize_extra(action.get("extra", {}))

	# In live YOMI, selecting a move on Fighter is not enough to end the turn.
	# ActionButtons.on_action_submitted() emits turn_ended first, then forwards
	# the selected action to Fighter. The UI layer listens to turn_ended to mark
	# the player ready and advance the match, so use that native path whenever
	# the panel is available.
	if (
		action_buttons != null
		and is_instance_valid(action_buttons)
		and action_buttons.has_method("on_action_submitted")
	):
		# on_action_submitted() itself does not reject inactive panels. Calling
		# it out of turn emits turn_ended and can poison UILayer.turns_taken.
		if action_buttons.get("active") != true:
			return {"applied": false, "error": "action panel inactive"}
		action_buttons.call("on_action_submitted", action_name, data, extra)
		return {
			"applied": true,
			"path": "action_buttons.on_action_submitted",
			"action": action_name,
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
