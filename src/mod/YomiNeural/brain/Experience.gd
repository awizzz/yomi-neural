extends Reference

# What playing itself taught the AI about its own moves: how many points more or
# less than the simulations say each one is worth. Learned from 1475 scraps, the
# way `tools/arena.py --lessons Cowboy` does it. A character without lessons is judged on the
# simulations alone.
const LESSONS := {
	"SwordGuy": {
		"free": {
			"ImpaleTeleport": -114.0, "UpwardSwipe": -56.0, "TechRoll": -42.0,
			"LightningSliceNeutral": -30.0, "DownwardCleave": -28.0, "AnkleCutter": -25.0,
			"ParryAfterWhiff": -25.0, "HSlash2": -24.0, "Getup": -23.0, "TimeSplitter": -23.0,
			"BackSlash": -21.0, "GunReel": -14.0, "Taunt": -14.0, "AirGrab": -13.0,
			"ChargeDash": -11.0, "Pommel": -9.0, "Brandish": -9.0,
			"Continue": 8.0, "UpwardSwipeAir": 8.0, "DoubleJump": 10.0, "ParrySuper": 10.0,
			"1000CutsEnd": 13.0, "Grab": 14.0, "Shoot2": 15.0, "ParryHigh": 16.0,
			"DashForward1k": 16.0, "Wait": 17.0, "3ComboDown": 20.0, "AirDash2": 20.0,
			"SuperJump": 20.0, "ForesightNeutral": 20.0, "Dash1k": 20.0, "Dash": 21.0,
			"AirDash1k": 25.0, "3Combo": 26.0, "DownwardCleaveGround": 27.0, "Fall": 28.0,
			"VAirSlash": 35.0, "SpotDodge": 39.0, "DashForward": 53.0,
		},
		"helpless": {
			"Continue": -57.0, "Grab": -50.0, "AirDash1k": -46.0, "Fall": -38.0,
			"ForesightNeutral": -25.0, "LightningSlice": -24.0, "ImpaleTeleport": -21.0,
			"Roll": -21.0, "GunReel": -20.0, "SuperJump": -19.0, "AirGrab": -18.0,
			"LassoPull": -15.0, "LassoReel": -14.0, "3ComboDown": -12.0, "Pommel": -10.0,
			"ParryHigh": -9.0,
			"FastTeleport": 8.0, "UpwardSwipe": 8.0, "OffensiveBurst": 10.0, "DoubleJump": 11.0,
			"UpwardSwipeAir": 11.0, "Stinger": 12.0, "VAirSlash": 13.0, "GunThrow": 19.0,
			"DashForward1k": 19.0, "Brandish": 21.0, "1000Cuts": 21.0, "1000CutsEnd": 23.0,
			"DownwardCleave": 28.0, "HSlash2": 34.0, "Wait": 34.0, "DashForward": 39.0,
			"VSlash": 46.0,
		},
	},
}
# Learned mostly against the same character. Checked on scraps against the four
# others, 0.53 of it holds, give or take 0.14, while the rival is free to act.
const ELSEWHERE := 0.55


# Move name -> points to add to what it is worth, as things stand.
func lessons(fighter, rival) -> Dictionary:
	var pages = LESSONS.get(fighter.filename.get_file().get_basename(), {})
	if rival.busy_interrupt:
		return pages.get("helpless", {})
	var page = pages.get("free", {})
	if fighter.filename == rival.filename:
		return page
	var weaker = {}
	for name in page:
		weaker[name] = page[name] * ELSEWHERE
	return weaker
