extends CanvasLayer

signal start_requested(settings)
signal pause_requested()
signal override_requested()

const GAME_THEME := "res://theme.tres"
const PANEL_WIDTH := 230.0

var panel = null
var difficulty_option = null
var playstyle_option = null
var player_option = null
var overlay_check = null
var status_label = null
var start_button = null
var current_config := {}
# Set during online matches: no panel, no keys.
var locked := false


func _ready() -> void:
	layer = 220
	_build_ui()
	_fit_to_viewport()
	if not get_viewport().is_connected("size_changed", self, "_fit_to_viewport"):
		get_viewport().connect("size_changed", self, "_fit_to_viewport")
	hide_panel()
	set_process_input(true)


func show_for_match(config: Dictionary) -> void:
	current_config = config.duplicate(true)
	var ai = current_config.get("ai", {})
	_select_text(difficulty_option, str(ai.get("difficulty", "strong")))
	_select_text(playstyle_option, str(ai.get("playstyle", "balanced")))
	_select_player(str(ai.get("controlled_player", "p1")))
	overlay_check.pressed = bool(current_config.get("debug", {}).get("overlay", true))
	status_label.text = "F8 pauses the AI and reopens this"
	panel.show()
	_fit_to_viewport()


func hide_panel() -> void:
	if panel != null:
		panel.hide()


func is_open() -> bool:
	return panel != null and panel.visible


func set_status(text: String) -> void:
	if status_label != null:
		status_label.text = text


func _input(event) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if event.scancode == KEY_F8:
		if locked:
			locked = false
			emit_signal("override_requested")
			status_label.text = "AI enabled for this match"
			panel.show()
			_fit_to_viewport()
			get_tree().set_input_as_handled()
			return
		if panel.visible:
			hide_panel()
		else:
			emit_signal("pause_requested")
			panel.show()
			_fit_to_viewport()
		get_tree().set_input_as_handled()
		return
	if panel.visible and event.scancode in [KEY_ENTER, KEY_KP_ENTER]:
		_on_start_pressed()
		get_tree().set_input_as_handled()


func _build_ui() -> void:
	panel = PanelContainer.new()
	panel.name = "YomiNeuralConfigPanel"
	if ResourceLoader.exists(GAME_THEME):
		panel.theme = load(GAME_THEME)
	var background = StyleBoxFlat.new()
	background.bg_color = Color(0, 0, 0, 0.92)
	background.border_color = Color(1, 1, 1)
	background.set_border_width_all(1)
	panel.add_stylebox_override("panel", background)
	add_child(panel)

	var margin = MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_constant_override("margin_" + side, 8)
	panel.add_child(margin)

	var root = VBoxContainer.new()
	root.add_constant_override("separation", 4)
	margin.add_child(root)

	var title = Label.new()
	title.text = "YOMI NEURAL"
	title.align = Label.ALIGN_CENTER
	root.add_child(title)

	difficulty_option = _add_option_row(root, "Level", ["human-ish", "strong", "monster", "no-mercy"])
	playstyle_option = _add_option_row(root, "Style", ["balanced", "aggressive", "mobile", "defensive"])
	player_option = _add_option_row(root, "AI plays", ["P1", "P2", "Both"])

	overlay_check = CheckBox.new()
	overlay_check.text = "Show what it thinks"
	root.add_child(overlay_check)

	start_button = Button.new()
	start_button.text = "Start (Enter)"
	start_button.connect("pressed", self, "_on_start_pressed")
	root.add_child(start_button)

	status_label = Label.new()
	status_label.align = Label.ALIGN_CENTER
	status_label.modulate = Color(1, 1, 1, 0.6)
	root.add_child(status_label)


func _fit_to_viewport() -> void:
	if panel == null:
		return
	var viewport_size = get_viewport().get_visible_rect().size
	var content = panel.get_combined_minimum_size()
	panel.rect_size = Vector2(max(PANEL_WIDTH, content.x), content.y)
	panel.rect_position = ((viewport_size - panel.rect_size) / 2.0).floor()


func _add_option_row(parent, label_text: String, values: Array):
	var row = HBoxContainer.new()
	row.add_constant_override("separation", 8)
	parent.add_child(row)
	var label = Label.new()
	label.text = label_text
	label.rect_min_size = Vector2(60, 0)
	row.add_child(label)
	var option = OptionButton.new()
	option.rect_min_size = Vector2(120, 0)
	option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for value in values:
		option.add_item(str(value))
	row.add_child(option)
	return option


func _select_text(option, value: String) -> void:
	if option == null:
		return
	for index in range(option.get_item_count()):
		if option.get_item_text(index).to_lower() == value.to_lower():
			option.select(index)
			return


func _select_player(value: String) -> void:
	match value.to_lower():
		"p2":
			_select_text(player_option, "P2")
		"both":
			_select_text(player_option, "Both")
		_:
			_select_text(player_option, "P1")


func _on_start_pressed() -> void:
	var player_text = player_option.get_item_text(player_option.selected).to_lower()
	var controlled_player = "both" if player_text == "both" else player_text
	var settings = {
		"difficulty": difficulty_option.get_item_text(difficulty_option.selected),
		"playstyle": playstyle_option.get_item_text(playstyle_option.selected),
		"controlled_player": controlled_player,
		"overlay": overlay_check.pressed,
	}
	emit_signal("start_requested", settings)
	hide_panel()
