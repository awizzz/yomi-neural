extends Reference

# Turns a table of outcomes into one pick, for a game where both players choose
# at the same time.

const ROUNDS := 160
# Options worse than the best by this many times the looseness are never drawn:
# a crowd of poor options must not add up to a real chance.
const CLOSE_CALL := 2.0
const SLIP_CHOICES := 4
const SLIP_LIMIT := 60.0

var rng := RandomNumberGenerator.new()


# How likely each answer is once both sides have adapted to each other. `grid`
# holds one row per option of ours and one column per answer.
func adapted_answers(grid: Array) -> Array:
	var rows = grid.size()
	var columns = grid[0].size()
	var my_regret = _zeros(rows)
	var their_regret = _zeros(columns)
	var their_total = _zeros(columns)
	for _round in range(ROUNDS):
		var mine = _shares(my_regret)
		var theirs = _shares(their_regret)
		var my_values = []
		var average = 0.0
		for row in range(rows):
			var value = 0.0
			for column in range(columns):
				value += grid[row][column] * theirs[column]
			my_values.append(value)
			average += value * mine[row]
		for column in range(columns):
			var value = 0.0
			for row in range(rows):
				value += grid[row][column] * mine[row]
			their_regret[column] = max(0.0, their_regret[column] + average - value)
			their_total[column] += theirs[column]
		for row in range(rows):
			my_regret[row] = max(0.0, my_regret[row] + my_values[row] - average)
	for column in range(columns):
		their_total[column] /= ROUNDS
	return their_total


# Index of the drawn entry. `values` is sorted, best first; close calls are
# drawn at random so the AI cannot be read.
func draw(values: Array, looseness: float) -> int:
	var weights = []
	var total = 0.0
	for value in values:
		var loss = (values[0] - value) / max(0.5, looseness)
		var weight = exp(-loss) if loss <= CLOSE_CALL else 0.0
		weights.append(weight)
		total += weight
	var ticket = rng.randf() * total
	for index in range(values.size()):
		ticket -= weights[index]
		if ticket <= 0.0:
			return index
	return 0


# A believable mistake: one of the next best options, never a disaster.
func slip(values: Array) -> int:
	var last = 0
	while last + 1 < values.size() and last < SLIP_CHOICES and values[0] - values[last + 1] <= SLIP_LIMIT:
		last += 1
	return rng.randi_range(1, last) if last > 0 else 0


func _zeros(count: int) -> Array:
	var result = []
	for _index in range(count):
		result.append(0.0)
	return result


func _shares(regret: Array) -> Array:
	var total = 0.0
	for value in regret:
		total += value
	var result = []
	for value in regret:
		result.append(value / total if total > 0.0 else 1.0 / regret.size())
	return result
