extends Reference


func apply(action: Dictionary, fighter) -> Dictionary:
	if fighter == null or not is_instance_valid(fighter):
		return {"applied": false, "error": "fighter missing"}
	var action_name = str(action.get("name", ""))
	if action_name == "":
		return {"applied": false, "error": "action name missing"}
	var data = action.get("data")
	var extra = _normalize_extra(action.get("extra", {}))

	if fighter.has_method("on_action_selected"):
		fighter.call("on_action_selected", action_name, data, extra)
		return {"applied": true, "path": "on_action_selected", "action": action_name}
	if fighter.has_signal("action_selected"):
		fighter.emit_signal("action_selected", action_name, data, extra)
		return {"applied": true, "path": "action_selected signal", "action": action_name}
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
