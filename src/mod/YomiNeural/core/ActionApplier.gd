extends Reference

# Locks a decision in through ActionButtons.on_action_submitted(), the function
# the game itself calls with an explicit action, settings and extras. The
# buttons are never pressed, so the prediction ghost does not give the AI away.


func apply(action: Dictionary, fighter, panel) -> Dictionary:
	if fighter == null or not is_instance_valid(fighter):
		return {"applied": false, "error": "fighter missing"}
	var action_name = str(action.get("name", ""))
	if action_name == "":
		return {"applied": false, "error": "action name missing"}
	if panel == null or not is_instance_valid(panel):
		return {"applied": false, "error": "action panel missing"}
	if not panel.has_method("on_action_submitted"):
		return {"applied": false, "error": "native submit hook unavailable"}
	if panel.get("active") != true:
		return {"applied": false, "error": "action panel inactive"}

	panel.on_action_submitted(action_name, action.get("data"), _complete_extra(action.get("extra")))
	panel.set("locked_in", true)
	if panel.get("active") == true:
		return {"applied": false, "error": "the panel refused the action"}
	return {
		"applied": true,
		"path": "action_buttons.on_action_submitted",
		"action": action_name,
	}


func _complete_extra(extra) -> Dictionary:
	var result = extra.duplicate(true) if extra is Dictionary else {}
	var di = result.get("DI", {})
	if not (di is Dictionary):
		di = {}
	result["DI"] = {"x": int(di.get("x", 0)), "y": int(di.get("y", 0))}
	result["feint"] = bool(result.get("feint", false))
	result["reverse"] = bool(result.get("reverse", false))
	var prediction = result.get("prediction", -1)
	result["prediction"] = int(prediction) if prediction is int or prediction is float else -1
	return result
