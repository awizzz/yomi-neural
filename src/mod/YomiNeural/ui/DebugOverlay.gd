extends CanvasLayer

var label: Label = null
var last_snapshot := {}
var simulation_capability := {}
var overlay_enabled := true


func _ready() -> void:
	layer = 100
	label = Label.new()
	label.name = "YomiNeuralDebugLabel"
	label.rect_position = Vector2(14, 14)
	label.rect_min_size = Vector2(430, 150)
	label.text = "YOMI NEURAL\ninitializing"
	add_child(label)


func set_overlay_enabled(value: bool) -> void:
	overlay_enabled = value
	if label != null:
		label.visible = overlay_enabled


func update_snapshot(snapshot: Dictionary) -> void:
	last_snapshot = snapshot.duplicate(true)
	_render()


func set_simulation_capability(snapshot: Dictionary) -> void:
	simulation_capability = snapshot.duplicate(true)
	_render()


func _render() -> void:
	if label == null:
		return
	label.visible = overlay_enabled
	if not overlay_enabled:
		return
	var snapshot = last_snapshot
	var lines = ["YOMI NEURAL — LOCAL AI"]
	lines.append("State: %s" % str(snapshot.get("state", "waiting")))
	if snapshot.has("difficulty") or snapshot.has("playstyle"):
		lines.append("Profile: %s / %s" % [
			str(snapshot.get("difficulty", "strong")),
			str(snapshot.get("playstyle", "balanced")),
		])
	if snapshot.has("selected"):
		lines.append("Selected: %s [%s]" % [
			str(snapshot["selected"]),
			str(snapshot.get("selected_category", "?")),
		])
	if snapshot.has("reason"):
		lines.append("Gate: %s" % str(snapshot["reason"]))
	var self_position = snapshot.get("self_position", {})
	var opponent_position = snapshot.get("opponent_position", {})
	if self_position is Dictionary and opponent_position is Dictionary and not self_position.empty() and not opponent_position.empty():
		lines.append("Pos: me(%s,%s)  opp(%s,%s)  dist %.1f" % [
			str(self_position.get("x", "?")),
			str(self_position.get("y", "?")),
			str(opponent_position.get("x", "?")),
			str(opponent_position.get("y", "?")),
			float(snapshot.get("distance", -1.0)),
		])
	if not simulation_capability.empty():
		lines.append("Ghost sim: %s — %s" % [
			"ready" if bool(simulation_capability.get("supported", false)) else "blocked",
			str(simulation_capability.get("reason", "unknown")),
		])
	var prediction = snapshot.get("opponent_prediction", {})
	if prediction is Dictionary and not prediction.empty():
		lines.append("Opponent: atk %.0f%% block %.0f%% move %.0f%% grab %.0f%%" % [
			float(prediction.get("attack", 0.0)) * 100.0,
			float(prediction.get("block", 0.0)) * 100.0,
			float(prediction.get("movement", 0.0)) * 100.0,
			float(prediction.get("grab", 0.0)) * 100.0,
		])
	var candidates = snapshot.get("candidates", [])
	if candidates is Array and not candidates.empty():
		lines.append("Candidates:")
		for item in candidates:
			lines.append("  %s [%s] %.2f" % [
				item.get("name", "?"),
				item.get("category", "?"),
				float(item.get("score", 0.0)),
			])
	label.text = PoolStringArray(lines).join("\n")
