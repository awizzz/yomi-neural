extends Reference

# simulations / max_think_msec: how much the strategist may play out per turn.
# looseness: how many hit points it will give away to stay unpredictable.
# mistake_rate: how often it settles for a near miss. drop_rate: how often it
# fumbles the next hit of a combo.
# The other values belong to the simple fallback policy.
const PROFILES := {
	"human-ish": {
		"simulations": 25,
		"max_think_msec": 3000,
		"looseness": 45.0,
		"habit_weight": 0.3,
		"drop_rate": 0.25,
		"mistake_rate": 0.25,
		"adaptation_strength": 0.35,
		"top_k": 4,
		"weight_scale": {"damage": 0.85, "risk": 0.75, "kill": 0.65, "meter": 0.75},
	},
	"strong": {
		"simulations": 100,
		"max_think_msec": 5000,
		"looseness": 11.0,
		"habit_weight": 0.8,
		"drop_rate": 0.0,
		"mistake_rate": 0.035,
		"adaptation_strength": 0.75,
		"top_k": 3,
		"weight_scale": {"damage": 1.0, "risk": 1.0, "kill": 1.0, "meter": 1.0},
	},
	"monster": {
		"simulations": 180,
		"max_think_msec": 7000,
		"looseness": 8.0,
		"habit_weight": 0.6,
		"drop_rate": 0.0,
		"mistake_rate": 0.008,
		"adaptation_strength": 1.0,
		"top_k": 2,
		"weight_scale": {"damage": 1.12, "risk": 1.10, "kill": 1.35, "meter": 1.05},
	},
	"no-mercy": {
		"simulations": 420,
		"max_think_msec": 16000,
		"looseness": 5.0,
		"habit_weight": 0.6,
		"drop_rate": 0.0,
		"mistake_rate": 0.0,
		"adaptation_strength": 1.25,
		"top_k": 1,
		"weight_scale": {"damage": 1.25, "risk": 1.22, "kill": 1.75, "meter": 1.12},
	},
}

const ALIASES := {
	"human": "human-ish",
	"humanish": "human-ish",
	"normal": "strong",
	"hard": "monster",
	"nightmare": "no-mercy",
	"nomercy": "no-mercy",
	"no_mercy": "no-mercy",
}


func resolve(name: String) -> Dictionary:
	var normalized = name.strip_edges().to_lower().replace("_", "-")
	normalized = str(ALIASES.get(normalized, normalized))
	if not PROFILES.has(normalized):
		normalized = "strong"
	var result = PROFILES[normalized].duplicate(true)
	result["name"] = normalized
	return result
