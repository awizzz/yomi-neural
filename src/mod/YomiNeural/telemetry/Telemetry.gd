extends Reference

var enabled := true
var path := "user://yomi_neural/telemetry/decisions.jsonl"


func configure(config: Dictionary) -> void:
	enabled = bool(config.get("telemetry", true))
	if enabled:
		var directory = Directory.new()
		var error = directory.make_dir_recursive("user://yomi_neural/telemetry")
		if error != OK and error != ERR_ALREADY_EXISTS:
			printerr("YOMI Neural telemetry directory creation failed: %s" % error)


func emit(event: Dictionary) -> void:
	if not enabled:
		return
	var file = File.new()
	var exists = file.file_exists(path)
	var mode = File.READ_WRITE if exists else File.WRITE
	var error = file.open(path, mode)
	if error != OK:
		printerr("YOMI Neural telemetry open failed: %s" % error)
		return
	if exists:
		file.seek_end()
	file.store_line(to_json(event))
	file.close()
