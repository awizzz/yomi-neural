extends Reference

# The mod is declared client-side, so an opponent is never told it is installed.
# That is only fair because the AI refuses every match with someone else in it.
# Do not turn this into an option: anything that cannot be read counts as online.
const NETWORK_CONTROL_COMPILED_IN := false

# Set once per match by F8 in an online game. Resets on game_started.
var override_this_match := false


func evaluate(tree: SceneTree, game) -> Dictionary:
	if tree == null:
		return _deny("scene tree unavailable")
	if tree.network_peer != null:
		if not override_this_match:
			return _deny("online match")

	# Steam matches have no Godot peer; the game keeps its own flags for them.
	var network = tree.root.get_node_or_null("Network")
	var lobby = tree.root.get_node_or_null("SteamLobby")
	if network == null or lobby == null:
		return _deny("network state unavailable")
	if override_this_match:
		return {"allowed": true, "reason": "online/override"}
	if not _is_false(network.get("multiplayer_active")):
		return _deny("online match")
	if not _is_false(network.get("relay_spectating")) or not _is_false(lobby.get("SPECTATING")):
		return _deny("spectating")

	if game == null or not is_instance_valid(game):
		return _deny("no match")
	var singleplayer = game.get("singleplayer")
	if not (singleplayer is bool and singleplayer):
		return _deny("online match")
	return {"allowed": true, "reason": "offline/local"}


func _is_false(value) -> bool:
	return value is bool and not value


func _deny(reason: String) -> Dictionary:
	return {"allowed": false, "reason": reason}
