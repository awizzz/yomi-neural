extends Reference

const PROFILES := {
	"human-ish": {
		"mistake_rate": 0.16,
		"adaptation_strength": 0.35,
		"top_k": 4,
		"weight_scale": {"damage": 0.85, "risk": 0.75, "kill": 0.65, "meter": 0.75},
	},
	"strong": {
		"mistake_rate": 0.035,
		"adaptation_strength": 0.75,
		"top_k": 3,
		"weight_scale": {"damage": 1.0, "risk": 1.0, "kill": 1.0, "meter": 1.0},
	},
	"monster": {
		"mistake_rate": 0.008,
		"adaptation_strength": 1.0,
		"top_k": 2,
		"weight_scale": {"damage": 1.12, "risk": 1.10, "kill": 1.35, "meter": 1.05},
	},
	"no-mercy": {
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
