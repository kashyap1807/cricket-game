class_name LbwEngine
extends RefCounted
## Leg before wicket, following Law 36 and the ball-tracking part of the ICC DRS protocol
## (Men's playing conditions, October 2026, Appendix D 3.4 and 3.6).
##
## A "track" is a Dictionary:
##   landing      Vector3 or null  where the ball pitched (null = full toss before impact)
##   impact       Vector3          ball centre at first interception by the batter
##   at_stumps    Vector3 or null  projected ball centre as it passes the plane of the wicket (z = 0)
##   genuine_shot bool             did the batter make a genuine attempt to play the ball with the bat
##   no_ball      bool
##   off_sign     float            -1 when the off side is negative x (right-hander), +1 for a left-hander

const IN_LINE := "In line"
const OUTSIDE_OFF := "Outside off"
const OUTSIDE_LEG := "Outside leg"
const FULL_TOSS := "Full toss"
const UMPIRES_CALL := "Umpire's call"
const OUTSIDE := "Outside"
const HITTING := "Hitting"
const MISSING := "Missing"

const STATUS_SUCCESSFUL := "Successful"
const STATUS_UNSUCCESSFUL := "Unsuccessful"
const STATUS_UMPIRES_CALL := "Unchanged - Umpire's call"


## LANDING (3.4.4): centre of the ball relative to the Landing Zone (between the outer edges of the stumps).
static func landing_category(landing, off_sign: float) -> String:
	if landing == null:
		return FULL_TOSS
	var x: float = (landing as Vector3).x
	if absf(x) <= Dims.WICKET_HALF_WIDTH:
		return IN_LINE
	return OUTSIDE_OFF if signf(x) == off_sign else OUTSIDE_LEG


## IMPACT (3.4.5): In line if the centre is inside the Impact Zone, Umpire's call if only part of the ball is.
static func impact_category(impact: Vector3, off_sign: float) -> Dictionary:
	var ax := absf(impact.x)
	if ax <= Dims.WICKET_HALF_WIDTH:
		return {"cat": IN_LINE, "side": ""}
	var side := "off" if signf(impact.x) == off_sign else "leg"
	if ax <= Dims.WICKET_HALF_WIDTH + Dims.BALL_RADIUS:
		return {"cat": UMPIRES_CALL, "side": side}
	return {"cat": OUTSIDE, "side": side}


## WICKET (3.4.6): Hitting if the centre is inside the Wicket Zone, Umpire's call if the ball only clips it.
static func wicket_category(at_stumps) -> String:
	if at_stumps == null:
		return MISSING
	var p: Vector3 = at_stumps
	var ax := absf(p.x)
	var touches := ax <= Dims.WICKET_HALF_WIDTH + Dims.BALL_RADIUS and p.y <= Dims.WICKET_TOP + Dims.BALL_RADIUS
	if not touches:
		return MISSING
	if ax <= Dims.WICKET_HALF_WIDTH and p.y <= Dims.WICKET_TOP:
		return HITTING
	return UMPIRES_CALL


static func analyse(track: Dictionary) -> Dictionary:
	var off_sign: float = track.get("off_sign", -1.0)
	var landing = track.get("landing")
	var impact: Vector3 = track["impact"]
	var l2i := 0.0
	if landing != null:
		var lp: Vector3 = landing
		l2i = Vector2(impact.x - lp.x, impact.z - lp.z).length()
	return {
		"landing": landing_category(landing, off_sign),
		"impact": impact_category(impact, off_sign),
		"wicket": wicket_category(track.get("at_stumps")),
		"impact_distance": maxf(impact.z, 0.0),
		"landing_to_impact": l2i,
		"genuine_shot": track.get("genuine_shot", true),
		"no_ball": track.get("no_ball", false),
	}


## Law 36 applied with perfect information: what an on-field umpire is trying to judge.
static func law_out(a: Dictionary) -> bool:
	if a["no_ball"]:
		return false
	if a["landing"] == OUTSIDE_LEG:
		return false
	var imp: Dictionary = a["impact"]
	# 36.1.4: impact between wicket and wicket, or outside off if no genuine shot was offered.
	var impact_ok: bool = imp["cat"] != OUTSIDE or (not a["genuine_shot"] and imp["side"] == "off")
	if not impact_ok:
		return false
	return a["wicket"] != MISSING


## The on-field umpire judges by eye: small errors in line and height, and benefit of the doubt when it is close.
static func umpire_decision(track: Dictionary, rng: RandomNumberGenerator, error_m: float = 0.03) -> bool:
	var t := track.duplicate()
	if t.get("landing") != null:
		var l: Vector3 = t["landing"]
		l.x += rng.randfn(0.0, error_m)
		t["landing"] = l
	var i: Vector3 = t["impact"]
	i.x += rng.randfn(0.0, error_m)
	t["impact"] = i
	if t.get("at_stumps") != null:
		var s: Vector3 = t["at_stumps"]
		s.x += rng.randfn(0.0, error_m * 1.5)
		s.y += rng.randfn(0.0, error_m * 2.0)
		t["at_stumps"] = s
	var a := analyse(t)
	if not law_out(a):
		return false
	# Only just clipping the stumps, or struck a long way down the pitch: umpires tend to say not out.
	if a["wicket"] == UMPIRES_CALL and rng.randf() < 0.5:
		return false
	if a["impact_distance"] > 2.5 and rng.randf() < 0.6:
		return false
	return true


## A Player Review of an LBW decision (Appendix D 3.4), and how the review is categorised (3.6).
## Returns {"out": bool, "status": String, "reason": String}.
static func review(a: Dictionary, on_field_out: bool) -> Dictionary:
	if a["no_ball"]:
		return _finish(false, on_field_out, "No ball", false)
	if a["landing"] == OUTSIDE_LEG:
		return _finish(false, on_field_out, "Pitched outside leg", false)
	var imp: Dictionary = a["impact"]
	var cat: String = imp["cat"]
	var side: String = imp["side"]
	var genuine: bool = a["genuine_shot"]
	var wk: String = a["wicket"]

	if not on_field_out:
		# 3.4.5.4 / 3.4.5.5: to overturn Not out the impact must be clearly in line
		# (or, with no shot offered, in line or on the off side).
		var impact_ok := cat == IN_LINE if genuine else (cat == IN_LINE or side == "off")
		if not impact_ok:
			var uc := cat == UMPIRES_CALL
			return _finish(false, on_field_out, "Impact umpire's call" if uc else "Impact outside the line", uc)
		# 3.4.6.4: the ball must be shown Hitting (centre inside the Wicket Zone).
		if wk == MISSING:
			return _finish(false, on_field_out, "Missing the stumps", false)
		if wk == UMPIRES_CALL:
			return _finish(false, on_field_out, "Wickets umpire's call", true)
		var dist: float = a["impact_distance"]
		if dist >= 3.0:
			return _finish(false, on_field_out, "Impact 3 m or more from the stumps", false)
		if dist > 2.5 and a["landing"] != FULL_TOSS and float(a["landing_to_impact"]) < 0.4:
			return _finish(false, on_field_out, "Impact over 2.5 m away, under 40 cm after pitching", false)
		return _finish(true, on_field_out, "Hitting the stumps", false)

	# Out decision: overturned only if the technology shows it clearly not out.
	var impact_reverses := cat == OUTSIDE if genuine else (cat == OUTSIDE and side == "leg")
	if impact_reverses:
		return _finish(false, on_field_out, "Impact outside the line", false)
	if wk == MISSING:
		return _finish(false, on_field_out, "Missing the stumps", false)
	var used_uc := cat == UMPIRES_CALL or wk == UMPIRES_CALL
	return _finish(true, on_field_out, "Umpire's call" if used_uc else "Hitting the stumps", used_uc)


static func _finish(final_out: bool, on_field_out: bool, reason: String, umpires_call: bool) -> Dictionary:
	var status := STATUS_UNSUCCESSFUL
	if final_out != on_field_out:
		status = STATUS_SUCCESSFUL
	elif umpires_call:
		status = STATUS_UMPIRES_CALL
	return {"out": final_out, "status": status, "reason": reason}
