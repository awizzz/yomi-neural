extends CanvasLayer

var label: Label = null


func _ready() -> void:
	layer = 100
	label = Label.new()
	label.name = "YomiNeuralDebugLabel"
	label.rect_position = Vector2(14, 14)
	label.rect_min_size = Vector2(360, 120)
	label.text = "YOMI NEURAL\ninitializing"
	add_child(label)


func update_snapshot(snapshot: Dictionary) -> void:
	if label == null:
		return
	var lines = ["YOMI NEURAL — LOCAL AI ACTIVE"]
	lines.append("State: %s" % str(snapshot.get("state", "waiting")))
	if snapshot.has("selected"):
		lines.append("Selected: %s" % str(snapshot["selected"]))
	if snapshot.has("reason"):
		lines.append("Gate: %s" % str(snapshot["reason"]))
	var candidates = snapshot.get("candidates", [])
	if candidates is Array and not candidates.empty():
		lines.append("Candidates:")
		for item in candidates:
			lines.append("  %s  %.2f" % [item.get("name", "?"), float(item.get("score", 0.0))])
	label.text = PoolStringArray(lines).join("\n")
