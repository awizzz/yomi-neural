extends CanvasLayer

const GAME_THEME := "res://theme.tres"

const STATE_TEXT := {
	"waiting_for_game_hook": "Ready, start a match",
	"configured": "Paused",
	"armed": "On",
	"attached": "On",
	"paused": "Paused, F8 for the panel",
	"thinking": "Thinking",
	"waiting_for_rival": "Waiting for the other player's game",
	"locked_in": "Locked in, your turn",
	"decision_applied": "Move chosen",
	"blocked": "Off (F8 to override)",
}
const ROUTINE_REASONS := [
	"native GameHooks registered", "match ended", "match left", "offline/local",
	"native game_started hook", "waiting for Start AI", "your turn",
	"configure YOMI Neural, then press Start AI",
]

var label: Label = null
var last_snapshot := {}
var overlay_enabled := true


func _ready() -> void:
	layer = 100
	label = Label.new()
	label.name = "YomiNeuralDebugLabel"
	if ResourceLoader.exists(GAME_THEME):
		label.theme = load(GAME_THEME)
	# Under the health bars and the fighter's own gauges.
	label.rect_position = Vector2(6, 100)
	label.text = "YOMI NEURAL"
	add_child(label)


func set_overlay_enabled(value: bool) -> void:
	overlay_enabled = value
	if label != null:
		label.visible = overlay_enabled


func update_snapshot(snapshot: Dictionary) -> void:
	last_snapshot = snapshot.duplicate(true)
	_render()


func _render() -> void:
	if label == null:
		return
	label.visible = overlay_enabled
	if not overlay_enabled:
		return
	var snapshot = last_snapshot
	var lines = ["YOMI NEURAL"]
	var state = str(snapshot.get("state", "waiting"))
	lines.append(STATE_TEXT.get(state, state))
	if snapshot.has("difficulty") or snapshot.has("playstyle"):
		lines.append("%s, %s" % [
			str(snapshot.get("difficulty", "strong")),
			str(snapshot.get("playstyle", "balanced")),
		])
	if snapshot.has("selected"):
		lines.append("Selected: %s [%s]" % [
			str(snapshot["selected"]),
			str(snapshot.get("selected_category", "?")),
		])
	if snapshot.has("reason") and not (str(snapshot["reason"]) in ROUTINE_REASONS):
		lines.append(str(snapshot["reason"]))
	if int(snapshot.get("simulations", 0)) > 0:
		lines.append("Played out %d lines in %.1f s" % [
			int(snapshot["simulations"]),
			float(snapshot.get("thinking_msec", 0)) / 1000.0,
		])
	var prediction = snapshot.get("opponent_prediction", {})
	if prediction is Dictionary and not prediction.empty():
		lines.append("Expects: hit %.0f%% block %.0f%% move %.0f%% grab %.0f%%" % [
			float(prediction.get("attack", 0.0)) * 100.0,
			float(prediction.get("block", 0.0)) * 100.0,
			float(prediction.get("movement", 0.0)) * 100.0,
			float(prediction.get("grab", 0.0)) * 100.0,
		])
	var candidates = snapshot.get("candidates", [])
	if candidates is Array and not candidates.empty():
		lines.append("Candidates:")
		for item in candidates:
			var worth = "%.2f" % float(item.get("score", 0.0))
			if item.has("odds"):
				worth = "%.0f%% to win" % (float(item["odds"]) * 100.0)
			lines.append("  %s [%s] %s" % [
				item.get("name", "?"), item.get("category", "?"), worth
			])
	label.text = PoolStringArray(lines).join("\n")
