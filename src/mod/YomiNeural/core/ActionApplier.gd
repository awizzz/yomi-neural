extends Reference


func apply(action: Dictionary, fighter, action_buttons = null) -> Dictionary:
	if fighter == null or not is_instance_valid(fighter):
		return {"applied": false, "error": "fighter missing"}
	var action_name = str(action.get("name", ""))
	if action_name == "":
		return {"applied": false, "error": "action name missing"}
	var data = action.get("data")
	var extra = _normalize_extra(action.get("extra", {}))

	# Live YOMI expects a move to be selected through ActionButtons before it is
	# submitted. on_action_selected() initializes current_button/current_action,
	# FighterExtra state and move-specific ActionUIData. Skipping that step can
	# leave data-heavy moves in an invalid lock-in state even though
	# on_action_submitted() itself was called successfully.
	if action_buttons != null and is_instance_valid(action_buttons):
		if action_buttons.get("active") != true:
			return {"applied": false, "error": "action panel inactive"}
		var button = action.get("button")
		if button == null or not is_instance_valid(button):
			return {"applied": false, "error": "native action button missing"}
		if not action_buttons.has_method("on_action_selected"):
			return {"applied": false, "error": "native selection hook unavailable"}
		if not action_buttons.has_method("on_action_submitted"):
			return {"applied": false, "error": "native submit hook unavailable"}

		# Mirror clicking the move button first.
		action_buttons.call("on_action_selected", action_name, button)

		# Read data only after selection. Character-specific data nodes and
		# FighterExtra may update during on_action_selected().
		var current_button = action_buttons.get("current_button")
		if current_button != null and is_instance_valid(current_button) and current_button.has_method("get_data"):
			data = current_button.call("get_data")
		elif button.has_method("get_data"):
			data = button.call("get_data")
		if action_buttons.has_method("get_extra"):
			var native_extra = action_buttons.call("get_extra")
			if native_extra is Dictionary:
				extra = _normalize_extra(native_extra)

		action_buttons.call("on_action_submitted", action_name, data, extra)
		# _on_submit_pressed() normally sets this immediately after submission.
		# We submit synchronously so AI-vs-AI can serialize players explicitly.
		action_buttons.set("locked_in", true)
		return {
			"applied": true,
			"path": "action_buttons.select_then_submit",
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
