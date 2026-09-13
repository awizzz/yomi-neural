extends CanvasLayer

var label: Label = null
var last_snapshot := {}
var simulation_capability := {}


func _ready() -> void:
	layer = 100
	label = Label.new()
	label.name = "YomiNeuralDebugLabel"
	label.rect_position = Vector2(14, 14)
	label.rect_min_size = Vector2(360, 120)
	label.text = "YOMI NEURAL\ninitializing"
	add_child(label)


func update_snapshot(snapshot: Dictionary) -> void:
	last_snapshot = snapshot.duplicate(true)
	_render()


func set_simulation_capability(snapshot: Dictionary) -> void:
	simulation_capability = snapshot.duplicate(true)
	_render()


func _render() -> void:
	if label == null:
		return
	var snapshot = last_snapshot
	var lines = ["YOMI NEURAL — LOCAL AI ACTIVE"]
	lines.append("State: %s" % str(snapshot.get("state", "waiting")))
	if snapshot.has("selected"):
		lines.append("Selected: %s" % str(snapshot["selected"]))
	if snapshot.has("reason"):
		lines.append("Gate: %s" % str(snapshot["reason"]))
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
			lines.append("  %s  %.2f" % [item.get("name", "?"), float(item.get("score", 0.0))])
	label.text = PoolStringArray(lines).join("\n")
