class_name BallResolver
extends RefCounted
## Scene-free logic for one delivery: footwork, bat contact, pad/stump interception and LBW data.
## The game scene and the automated tests both use this, so what is tested is what is played.


static func auto_foot(d: Delivery, landing) -> String:
	if landing == null:
		return "front"
	var z: float = (landing as Vector3).z
	return "front" if z < (5.0 if d.style == "pace" else 4.2) else "back"


## Where the bat meets the ball (z) for each footwork.
static func contact_z(foot: String) -> float:
	match foot:
		"front":
			return 1.75
		"back":
			return 0.6
		"advance":
			return 2.9
	return 1.2


## The batter's legs and body (right-hander, guard on middle) for each footwork. AABB = min corner + size.
static func pad_box(foot: String) -> AABB:
	match foot:
		"front":
			return AABB(Vector3(-0.06, 0.0, 1.25), Vector3(0.26, 1.5, 0.3))
		"back":
			return AABB(Vector3(-0.14, 0.0, 0.3), Vector3(0.34, 1.5, 0.3))
		"advance":
			return AABB(Vector3(-0.08, 0.0, 2.4), Vector3(0.28, 1.5, 0.3))
	return AABB(Vector3(-0.05, 0.0, 0.8), Vector3(0.36, 1.5, 0.3))   # stance (leaving the ball)


## How far (m) the ball ended up from where the batter expected it at contact.
static func movement(d: Delivery, flight: Dictionary, cz: float, seen: float) -> float:
	var expected := BallSim.simulate_delivery(d.as_read_by_batter(seen), cz - 1.0)
	var a := BallSim.state_at_z(flight["samples"], cz)
	var b := BallSim.state_at_z(expected["samples"], cz)
	if a.is_empty() or b.is_empty():
		return 0.0
	var pa: Vector3 = a["pos"]
	var pb: Vector3 = b["pos"]
	return absf(pa.x - pb.x)


## First thing the unhit ball meets after time from_t: the batter's body, the stumps, or the keeper.
static func find_interception(samples: Array, from_t: float, pad: AABB, keeper_z: float) -> Dictionary:
	var grown := pad.grow(Dims.BALL_RADIUS)
	var start := maxi(BallSim.index_at_t(samples, from_t), 1)
	for i in range(start, samples.size()):
		var p: Vector3 = samples[i][1]
		if grown.has_point(p):
			return {"kind": "pad", "t": samples[i][0], "pos": p}
		var prev: Vector3 = samples[i - 1][1]
		if prev.z > 0.0 and p.z <= 0.0:
			var c := prev.lerp(p, prev.z / (prev.z - p.z))
			if absf(c.x) <= Dims.WICKET_HALF_WIDTH + Dims.BALL_RADIUS and c.y <= Dims.WICKET_TOP + Dims.BALL_RADIUS:
				return {"kind": "bowled", "t": samples[i][0], "pos": c}
		if p.z <= keeper_z:
			return {"kind": "keeper", "t": samples[i][0], "pos": p}
	var last := samples.size() - 1
	return {"kind": "keeper", "t": samples[last][0], "pos": samples[last][1]}


## Ball-tracking data for an LBW appeal: the uninterrupted path tells us where the ball was going.
static func lbw_track(flight: Dictionary, impact: Vector3, genuine: bool, no_ball: bool) -> Dictionary:
	var landing = flight["landing"]
	if landing != null and (landing as Vector3).z < impact.z:
		landing = null   # struck on the full: it had not pitched before hitting the batter
	var at := BallSim.state_at_z(flight["samples"], 0.0)
	return {"landing": landing, "impact": impact, "at_stumps": at.get("pos"), "genuine_shot": genuine,
		"no_ball": no_ball, "off_sign": -1.0}


## Resolves a delivery against a chosen shot. shot: {leave} or {type, foot, angle, timing_error, movement?, skill}.
## Returns {kind: hit | edge | pad | bowled | keeper | stumped, t, pos, contact_t, eval, lbw, umpire_out, ...}.
static func resolve_ball(d: Delivery, flight: Dictionary, shot: Dictionary, rng: RandomNumberGenerator, from_t: float = 0.0) -> Dictionary:
	var samples: Array = flight["samples"]
	var leave: bool = shot.get("leave", false)
	var foot: String = "stance" if leave else String(shot["foot"])
	var cz := contact_z(foot)
	var at := BallSim.state_at_z(samples, cz)
	var res := {"shot": shot, "foot": foot, "contact_t": at.get("t", 0.0), "genuine": not leave}
	var keeper_z := -13.0 if d.style == "pace" else -0.8

	if not leave and not at.is_empty():
		var mv: float = shot.get("movement", -1.0)
		if mv < 0.0:
			mv = movement(d, flight, cz, 0.6)
		var ev := ShotSystem.evaluate({
			"type": shot["type"], "foot": foot, "angle": shot["angle"], "timing_error": shot["timing_error"],
			"ball_pos": at["pos"], "ball_vel": at["vel"], "movement": mv,
			"skill": shot.get("skill", 0.8), "style": d.style}, rng)
		res["eval"] = ev
		match String(ev["result"]):
			"hit", "edge":
				res["kind"] = ev["result"]
				res["t"] = at["t"]
				res["pos"] = at["pos"]
				res["exit_vel"] = ev["vel"]
				return res
			"played_on":
				res["kind"] = "bowled"
				res["played_on"] = true
				res["t"] = float(at["t"]) + 0.12
				res["pos"] = Vector3(0.0, 0.3, 0.05)
				return res

	var inter := find_interception(samples, from_t, pad_box(foot), keeper_z)
	res.merge(inter, true)
	if inter["kind"] == "pad":
		var track := lbw_track(flight, inter["pos"], not leave, d.no_ball)
		res["track"] = track
		res["lbw"] = LbwEngine.analyse(track)
		res["umpire_out"] = false if d.no_ball else LbwEngine.umpire_decision(track, rng)
	elif inter["kind"] == "keeper" and foot == "advance" and d.style == "spin" and rng.randf() < 0.85:
		res["kind"] = "stumped"
	return res


## Did a delivery that nobody touched count as a Wide (clause 22)? Uses where it passed the popping crease.
static func is_wide(flight: Dictionary) -> bool:
	var c := BallSim.state_at_z(flight["samples"], Dims.POPPING_CREASE)
	if c.is_empty():
		return false
	var p: Vector3 = c["pos"]
	return p.x < Dims.OFF_WIDE_X or p.x > Dims.LEG_WIDE_X or p.y > Dims.HEAD_HEIGHT


## Clause 41.6: a fast short ball passes (or would pass) above shoulder height of the striker standing upright.
static func is_fast_short(d: Delivery, flight: Dictionary) -> bool:
	if d.style != "pace":
		return false
	var c := BallSim.state_at_z(flight["samples"], Dims.POPPING_CREASE)
	return not c.is_empty() and (c["pos"] as Vector3).y > Dims.SHOULDER_HEIGHT
