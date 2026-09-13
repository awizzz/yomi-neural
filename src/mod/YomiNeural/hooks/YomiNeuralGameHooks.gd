extends "res://GameHooks.gd"


func game_started(match_data):
	.game_started(match_data)
	if _skip_game():
		return
	var runtime = _runtime()
	if runtime != null:
		runtime.call_deferred("yomi_neural_game_started", game, match_data)


func player_actionable(player):
	.player_actionable(player)
	if _skip_game():
		return
	var runtime = _runtime()
	if runtime != null:
		runtime.call_deferred("yomi_neural_player_actionable", game, player)


func player_acted(player, action, data, extra):
	.player_acted(player, action, data, extra)
	if _skip_game():
		return
	var runtime = _runtime()
	if runtime != null:
		runtime.call_deferred("yomi_neural_player_acted", game, player, action, data, extra)


func game_ended(winner):
	.game_ended(winner)
	if _skip_game():
		return
	var runtime = _runtime()
	if runtime != null:
		runtime.call_deferred("yomi_neural_game_ended", game, winner)


func _skip_game() -> bool:
	if game == null or not is_instance_valid(game):
		return true
	return bool(game.is_ghost)


func _runtime():
	var tree = get_tree()
	if tree == null:
		return null
	for node in tree.get_nodes_in_group("yomi_neural_runtime"):
		if node != null and is_instance_valid(node):
			return node
	return null
