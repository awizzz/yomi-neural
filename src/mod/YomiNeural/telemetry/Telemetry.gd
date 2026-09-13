extends Reference

var enabled := true
var path := "user://yomi_neural/telemetry/decisions.jsonl"


func configure(config: Dictionary) -> void:
	enabled = bool(config.get("telemetry", true))
	if enabled:
		var directory = Directory.new()
		directory.make_dir_recursive("user://yomi_neural/telemetry")


func emit(event: Dictionary) -> void:
	if not enabled:
		return
	var file = File.new()
	var error = file.open(path, File.READ_WRITE)
	if error != OK:
		printerr("YOMI Neural telemetry open failed: %s" % error)
		return
	file.seek_end()
	file.store_line(to_json(event))
	file.close()
