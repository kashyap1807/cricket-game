class_name Fielding
extends RefCounted
## Field placements (within T20I fielding restrictions) and the fielding outcome of a hit ball.
## A field is an Array of [name, Vector3]; index 0 is the wicket-keeper, 1 the slip, last the bowler.

const RUN_SPEED := 7.5
const REACTION := 0.35


## max_outside: fielders allowed outside the 30-yard circle in this phase (2, 4 or 5).
static func field_for(style: String, max_outside: int) -> Array:
	var f: Array = []
	if style == "pace":
		f.append(["Wicket-keeper", Vector3(0.0, 0.0, -13.5)])
		f.append(["Slip", Vector3(-1.6, 0.0, -14.5)])
	else:
		f.append(["Wicket-keeper", Vector3(0.0, 0.0, -0.9)])
		f.append(["Slip", Vector3(-1.1, 0.0, -2.0)])
	f.append(["Point", Vector3(-24.0, 0.0, 1.0)])
	f.append(["Fine leg", Vector3(14.0, 0.0, -48.0)])
	f.append(["Third man", Vector3(-20.0, 0.0, -46.0)])
	f.append(["Square leg", Vector3(24.0, 0.0, -1.0)])
	if max_outside <= 2:
		f.append(["Cover", Vector3(-21.0, 0.0, 13.0)])
		f.append(["Mid-off", Vector3(-9.0, 0.0, 27.0)])
		f.append(["Mid-on", Vector3(9.0, 0.0, 27.0)])
		f.append(["Midwicket", Vector3(22.0, 0.0, 12.0)])
	else:
		f.append(["Deep cover", Vector3(-46.0, 0.0, 34.0)])
		f.append(["Mid-off", Vector3(-9.0, 0.0, 27.0)])
		if max_outside >= 5:
			f.append(["Long-on", Vector3(18.0, 0.0, 70.0)])
		else:
			f.append(["Mid-on", Vector3(9.0, 0.0, 27.0)])
		f.append(["Deep midwicket", Vector3(47.0, 0.0, 33.0)])
	f.append(["Bowler", Vector3(0.8, 0.0, 15.0)])
	return f


## Metres a fielder covers in dt seconds from standing (accelerates at ~9 m/s^2 to top speed).
static func covered(dt: float) -> float:
	if dt <= 0.0:
		return 0.0
	var a := 9.0
	var t_top := RUN_SPEED / a
	if dt <= t_top:
		return 0.5 * a * dt * dt
	return 0.5 * a * t_top * t_top + RUN_SPEED * (dt - t_top)


static func count_outside_circle(field: Array) -> int:
	var n := 0
	for f in field:
		if Dims.is_outside_circle(f[1]):
			n += 1
	return n


## Plays out a hit ball. Returns {kind: caught | six | four | fielded, t, point, path, fielder, runs, dropped}.
static func resolve(start: Vector3, vel: Vector3, field: Array, rng: RandomNumberGenerator) -> Dictionary:
	var path := BallSim.simulate_hit(start, vel)
	var tried := {}
	var dropped := false
	for i in range(1, path.size()):
		var t: float = path[i][0]
		var p: Vector3 = path[i][1]
		var air: bool = path[i][2]
		if Dims.dist_from_centre(p) >= Dims.BOUNDARY_RADIUS:
			return {"kind": "six" if air else "four", "t": t, "point": p, "path": path.slice(0, i + 1),
				"fielder": -1, "runs": 6 if air else 4, "dropped": dropped}
		var prev: Vector3 = path[i - 1][1]
		var hspeed := Vector2(p.x - prev.x, p.z - prev.z).length() / BallSim.HIT_DT
		for fi in field.size():
			if fi == field.size() - 1 and t < 0.6:
				continue   # bowler still in the follow-through
			var fpos: Vector3 = field[fi][1]
			var dist := Vector2(p.x - fpos.x, p.z - fpos.z).length()
			var close_in := fi <= 1
			if close_in and p.z > 0.0:
				continue   # keeper and slip only take balls that have gone past the stumps
			var run := maxf(0.0, t - 0.15) * 4.0 if close_in else covered(t - REACTION)
			if air and p.y > 0.05 and p.y < 2.6 and t > 0.1:
				var reach := (0.8 + (0.6 if p.y < 2.0 else 0.3)) if close_in else (1.0 + (1.4 if p.y < 2.0 else 0.6))
				if run + reach >= dist and not tried.has(fi):
					tried[fi] = true
					var stretch := clampf((dist - run) / reach, 0.0, 1.0)
					var pc := clampf(0.95 - 0.6 * stretch * stretch - maxf(0.0, hspeed - 18.0) * 0.035, 0.05, 0.96)
					if rng.randf() < pc:
						return {"kind": "caught", "t": t, "point": p, "path": path.slice(0, i + 1),
							"fielder": fi, "runs": 0, "dropped": false, "catch_chance": pc}
					dropped = true
					return _fielded(path, i, fi, true)
			elif (not air or p.y <= 0.6) and run + (1.5 if hspeed > 12.0 else 0.9) >= dist:
				# A hard-hit ball at full stretch is only half-stopped: a dive saves runs but may not hold it.
				return _fielded(path, i, fi, dropped)
	# The ball stopped before anyone reached it: the nearest fielder runs to it.
	var last := path.size() - 1
	var lp: Vector3 = path[last][1]
	var best := 0
	var best_d := INF
	for fi in field.size():
		var fp: Vector3 = field[fi][1]
		var dd := Vector2(lp.x - fp.x, lp.z - fp.z).length()
		if dd < best_d:
			best_d = dd
			best = fi
	var res := _fielded(path, last, best, dropped)
	res["t"] = maxf(float(path[last][0]), REACTION + best_d / RUN_SPEED)
	res["runs"] = _runs_for(res["t"], lp)
	return res


static func _fielded(path: Array, i: int, fi: int, dropped: bool) -> Dictionary:
	var t: float = path[i][0]
	var p: Vector3 = path[i][1]
	return {"kind": "fielded", "t": t, "point": p, "path": path.slice(0, i + 1), "fielder": fi,
		"runs": _runs_for(t, p), "dropped": dropped}


## Runs completed before the return reaches the stumps (backing up, a quick first run ~2.7 s, then ~2.9 s each).
static func _runs_for(t_fielded: float, p: Vector3) -> int:
	var to_stumps := minf(Vector2(p.x, p.z).length(), Vector2(p.x, p.z - Dims.PITCH_LENGTH).length())
	var total := t_fielded + 0.6 + to_stumps / 26.0
	var runs := 0
	for n in range(1, 4):
		if 2.7 + 2.9 * (n - 1) <= total:
			runs = n
	return runs
