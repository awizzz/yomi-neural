extends Reference

# Read-through view over a fighter's states_map that only iterates over the
# states touched since the last copy. Fighter.copy_to() walks every state of a
# character (100+), which is most of the cost of cloning a position; handing it
# this view keeps lookups complete while the walk stays short.

var _all := {}
var _touched := []


func setup(all_states: Dictionary, touched: Array) -> void:
	_all = all_states
	_touched = touched


func _get(key):
	return _all.get(key)


func has(key) -> bool:
	return _all.has(key)


func keys() -> Array:
	return _touched


func values() -> Array:
	var result = []
	for key in _touched:
		result.append(_all[key])
	return result


func size() -> int:
	return _touched.size()


func empty() -> bool:
	return _touched.empty()


func _iter_init(arg) -> bool:
	arg[0] = 0
	return not _touched.empty()


func _iter_next(arg) -> bool:
	arg[0] += 1
	return arg[0] < _touched.size()


func _iter_get(arg):
	return _touched[arg]
