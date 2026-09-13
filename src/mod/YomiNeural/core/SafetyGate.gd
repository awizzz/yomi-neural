extends Reference

# Network control is intentionally compiled out of the 0.0.x line. Do not turn this
# into a user-facing option: the gate must fail closed before any action is applied.
const NETWORK_CONTROL_COMPILED_IN := false


func evaluate(tree: SceneTree) -> Dictionary:
	if tree == null:
		return _deny("scene tree unavailable")

	var peer = tree.network_peer
	if peer != null:
		if not NETWORK_CONTROL_COMPILED_IN:
			return _deny("network control disabled in this build")
		return _deny("network session could not be proven experimental and consented")

	return {"allowed": true, "reason": "offline/local scene tree"}


func _deny(reason: String) -> Dictionary:
	return {"allowed": false, "reason": reason}
