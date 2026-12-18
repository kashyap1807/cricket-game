class_name BallSim
extends RefCounted
## Deterministic flight model for a cricket ball: gravity, air drag, swing, drift, bounce, seam and spin.
## Paths are arrays of samples [time, position, flag] at a fixed time step.

const DT := 1.0 / 240.0
const DRAG_K := 0.006        # 0.5 * rho * Cd * A / m for a 156 g ball
const HIT_DT := 1.0 / 60.0
const ROLL_DECEL := 2.6      # outfield rolling resistance (m/s^2)


## Simulates a delivery from release until it passes z_end behind the striker (or 3 s elapse).
## Sample flag = has the ball pitched yet. Returns {"samples": Array, "landing": Vector3 or null}.
static func simulate_delivery(d: Delivery, z_end: float = -14.0) -> Dictionary:
	var pos := d.release_pos
	var vel := d.release_vel
	var t := 0.0
	var bounced := false
	var landing = null
	var samples: Array = [[0.0, pos, false]]
	while t < 3.0 and pos.z > z_end:
		var acc := Vector3(0.0, -Dims.GRAVITY, 0.0) - vel * vel.length() * DRAG_K
		if not bounced:
			# Swing builds through the flight (late swing), drift is the spinner's sideways float.
			acc.x += d.swing * clampf(t / 0.3, 0.0, 1.0) + d.drift
		vel += acc * DT
		var prev := pos
		pos += vel * DT
		t += DT
		if pos.y <= Dims.BALL_RADIUS and vel.y < 0.0:
			# Exact touchdown point between the two steps.
			var f := (prev.y - Dims.BALL_RADIUS) / maxf(prev.y - pos.y, 0.000001)
			pos = prev.lerp(pos, clampf(f, 0.0, 1.0))
			pos.y = Dims.BALL_RADIUS
			if not bounced:
				bounced = true
				landing = pos
				vel.y = -vel.y * d.bounce_e
				var h := Vector2(vel.x, vel.z) * d.skid
				vel.x = h.x + d.seam + d.turn
				vel.z = h.y
			else:
				vel.y = -vel.y * 0.3
				vel.x *= 0.8
				vel.z *= 0.8
		samples.append([t, pos, bounced])
	return {"samples": samples, "landing": landing}


## Flight of a hit ball over the outfield. Sample flag = still in the air (has not touched the ground).
static func simulate_hit(start: Vector3, vel0: Vector3, max_t: float = 9.0) -> Array:
	var pos := start
	var vel := vel0
	var t := 0.0
	var airborne := true
	var out: Array = [[0.0, pos, true]]
	var sub := 4
	var h := HIT_DT / sub
	while t < max_t:
		for i in sub:
			var on_ground := pos.y <= Dims.BALL_RADIUS + 0.001 and vel.y <= 0.0
			if on_ground:
				var hv := Vector2(vel.x, vel.z)
				var sp := maxf(0.0, hv.length() - ROLL_DECEL * h)
				hv = hv.normalized() * sp if sp > 0.0 else Vector2.ZERO
				vel = Vector3(hv.x, 0.0, hv.y)
			else:
				vel += (Vector3(0.0, -Dims.GRAVITY, 0.0) - vel * vel.length() * DRAG_K) * h
			pos += vel * h
			if pos.y < Dims.BALL_RADIUS:
				pos.y = Dims.BALL_RADIUS
				airborne = false
				if vel.y < -1.2:
					vel.y = -vel.y * 0.35
					vel.x *= 0.75
					vel.z *= 0.75
				else:
					vel.y = 0.0
		t += HIT_DT
		out.append([t, pos, airborne])
		if not airborne and Vector2(vel.x, vel.z).length() < 0.05:
			break
	return out


## First crossing of the plane z (ball travelling towards -z). Returns {} if never reached.
static func state_at_z(samples: Array, z: float) -> Dictionary:
	for i in range(1, samples.size()):
		var p: Vector3 = samples[i][1]
		if p.z <= z:
			var q: Vector3 = samples[i - 1][1]
			var f := 0.0 if is_equal_approx(q.z, p.z) else (q.z - z) / (q.z - p.z)
			var t0: float = samples[i - 1][0]
			var t1: float = samples[i][0]
			return {"t": lerpf(t0, t1, f), "pos": q.lerp(p, f), "vel": (p - q) / maxf(t1 - t0, 0.000001), "idx": i}
	return {}


## Interpolated position at time t on a uniformly sampled path.
static func pos_at_t(samples: Array, t: float) -> Vector3:
	var n := samples.size()
	if n == 0:
		return Vector3.ZERO
	if n == 1:
		return samples[0][1]
	var t0: float = samples[0][0]
	var tn: float = samples[n - 1][0]
	var dt := (tn - t0) / float(n - 1)
	var fi := clampf((t - t0) / dt, 0.0, float(n - 1))
	var i := int(fi)
	if i >= n - 1:
		return samples[n - 1][1]
	var a: Vector3 = samples[i][1]
	var b: Vector3 = samples[i + 1][1]
	return a.lerp(b, fi - i)


## Index of the sample at or just after time t.
static func index_at_t(samples: Array, t: float) -> int:
	for i in samples.size():
		if float(samples[i][0]) >= t:
			return i
	return samples.size() - 1
