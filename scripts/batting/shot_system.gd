class_name ShotSystem
extends RefCounted
## 360-degree batting: direction x footwork x stroke type, and the bat-ball contact model.
## Field angle a: 0 = straight back past the bowler, negative = off side, positive = leg side, +-180 = behind.

const SWING_TIME := 0.16     # seconds from pressing the shot key to bat meeting ball
const TYPES: Array[String] = ["defend", "ground", "loft", "sweep"]


## dir.x: -1 off side, +1 leg side. dir.y: +1 down the ground, -1 behind square. No direction = play with the line.
static func angle_from_input(dir: Vector2, ball_x: float) -> float:
	if dir == Vector2.ZERO:
		if ball_x < -0.2:
			return -45.0
		if ball_x > 0.12:
			return 55.0
		return 5.0
	if dir == Vector2(0, -1):
		return 160.0
	return rad_to_deg(atan2(dir.x, dir.y))


static func shot_name(type: String, foot: String, a: float, style: String) -> String:
	var back := foot == "back"
	var adv := foot == "advance"
	if type == "defend":
		return "Back-foot defence" if back else "Forward defence"
	if type == "sweep":
		if a < -30.0:
			return "Reverse sweep"
		if a > 120.0:
			return "Paddle sweep"
		if a < 60.0:
			return "Slog sweep"
		return "Sweep"
	var loft := type == "loft"
	if absf(a) <= 15.0:
		if adv:
			return "Down the track, lofted straight" if loft else "Down the track, straight drive"
		if back:
			return "Lofted punch" if loft else "Back-foot punch"
		return "Lofted straight drive" if loft else "Straight drive"
	if a < 0.0:
		var o := -a
		if o <= 40.0:
			if back:
				return "Slap over mid-off" if loft else "Back-foot drive"
			return "Lofted off drive" if loft else "Off drive"
		if o <= 75.0:
			if back:
				return "Lofted back-foot cover drive" if loft else "Back-foot cover punch"
			return "Inside-out over cover" if loft else "Cover drive"
		if o <= 115.0:
			if back:
				return "Upper cut" if loft else "Square cut"
			return "Slash over point" if loft else "Square drive"
		if back:
			return "Upper cut over third man" if loft else "Late cut"
		return "Reverse ramp" if loft else "Steer to third man"
	if a <= 40.0:
		if back:
			return "Slog over mid-on" if loft else "Clip off the pads"
		return "Lofted on drive" if loft else "On drive"
	if a <= 80.0:
		if back:
			return "Pull over midwicket" if loft else "Pull along the ground"
		return "Heave to cow corner" if loft else "Flick through midwicket"
	if a <= 120.0:
		if back:
			return ("Hook" if style == "pace" else "Pull over square leg") if loft else "Pull"
		return "Lofted flick" if loft else "Whip to square leg"
	if back:
		return "Hook to fine leg" if loft else "Glance off the hips"
	return "Scoop over fine leg" if loft else "Leg glance"


static func timing_label(e: float) -> String:
	var a := absf(e)
	if a < 0.015:
		return "Perfect timing"
	var w := "early" if e < 0.0 else "late"
	if a < 0.04:
		return "Slightly " + w
	if a < 0.1:
		return w.capitalize()
	return "Far too " + w


## Where the ball should be (x at contact) for this shot direction.
static func ideal_line(a: float) -> float:
	if a < -15.0:
		return -0.12 - 0.2 * absf(sin(deg_to_rad(a)))
	if a > 15.0:
		return 0.04 + 0.08 * sin(deg_to_rad(minf(a, 90.0)))
	return -0.03


## Comfortable ball height at contact (min, max) for a stroke.
static func ideal_height(type: String, foot: String) -> Vector2:
	if type == "sweep":
		return Vector2(0.05, 0.6)
	if foot == "back":
		return Vector2(0.75, 1.7) if type == "loft" else Vector2(0.45, 1.3)
	if foot == "advance":
		return Vector2(0.1, 1.1)
	return Vector2(0.05, 0.9) if type != "ground" else Vector2(0.08, 0.85)


static func dir_vec(angle_deg: float, elev_deg: float) -> Vector3:
	var a := deg_to_rad(angle_deg)
	var e := deg_to_rad(elev_deg)
	return Vector3(sin(a) * cos(e), sin(e), cos(a) * cos(e))


## s keys: type, foot, angle, timing_error, ball_pos, ball_vel, movement, skill, style.
## Returns {result: hit | edge | miss | played_on, name, timing, quality, vel, edge}.
static func evaluate(s: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var type: String = s["type"]
	var foot: String = s["foot"]
	var a: float = s["angle"]
	var e: float = s["timing_error"]
	var bp: Vector3 = s["ball_pos"]
	var bv: Vector3 = s["ball_vel"]
	var movement: float = s.get("movement", 0.0)
	var skill: float = s.get("skill", 0.8)
	var style: String = s.get("style", "pace")
	var out := {"name": shot_name(type, foot, a, style), "timing": timing_label(e), "quality": 0.0,
		"result": "miss", "vel": Vector3.ZERO, "edge": ""}

	var window := 0.15 if type == "defend" else 0.1
	var tq := clampf(1.0 - absf(e) / window, 0.0, 1.0)
	if tq <= 0.0:
		return out
	var lq := 1.0 - clampf((absf(bp.x - ideal_line(a)) - 0.22) / 0.5, 0.0, 1.0) * 0.85
	var hr := ideal_height(type, foot)
	var hd := maxf(hr.x - bp.y, bp.y - hr.y)
	var hq := 1.0 - clampf(hd / 0.5, 0.0, 1.0) * 0.9
	if type == "sweep" and style == "pace":
		hq *= 0.45
	var mq := 1.0 - clampf(movement / 0.35, 0.0, 1.0) * 0.6
	var q := tq * lq * hq * mq * (0.85 + 0.15 * skill)
	out["quality"] = q

	var p_miss := pow(1.0 - q, 2.0) * 0.5
	var p_edge := (1.0 - q) * 0.28 + minf(movement, 0.4) * 0.25
	if type == "defend":
		p_edge *= 0.6
		p_miss *= 0.7
	var r := rng.randf()
	if r < p_miss:
		return out
	var speed_in := bv.length()

	if r < p_miss + p_edge:
		out["result"] = "edge"
		var kind := "outside"
		if hq < 0.4 and (foot == "back" or type == "loft") and rng.randf() < 0.6:
			kind = "top"
		elif bp.x > ideal_line(a):
			kind = "inside"
		out["edge"] = kind
		var ang := 0.0
		var el := 0.0
		var spd := 0.0
		match kind:
			"outside":
				ang = -155.0 + rng.randf_range(-22.0, 22.0)
				el = rng.randf_range(2.0, 14.0)
				spd = speed_in * rng.randf_range(0.35, 0.65)
			"inside":
				if absf(bp.x) < 0.2 and rng.randf() < 0.35:
					out["result"] = "played_on"
					return out
				ang = 150.0 + rng.randf_range(-20.0, 20.0)
				el = rng.randf_range(-4.0, 6.0)
				spd = speed_in * rng.randf_range(0.3, 0.5)
			_:
				ang = 150.0 + rng.randf_range(-50.0, 30.0)
				el = rng.randf_range(55.0, 72.0)
				spd = rng.randf_range(13.0, 20.0)
		if type == "defend":
			spd *= 0.5
		out["vel"] = dir_vec(ang, el) * spd
		return out

	out["result"] = "hit"
	var spd2 := 0.0
	var el2 := 0.0
	match type:
		"defend":
			spd2 = 4.0 + 5.0 * q
			el2 = -3.0
		"ground":
			spd2 = 15.0 + 20.0 * q + 0.12 * speed_in
			# Kept down along the ground; a ball that is too short or too full pops up off a mistimed drive.
			el2 = rng.randf_range(-4.0, 2.0) + (1.0 - hq) * 16.0 + (1.0 - tq) * 8.0
		"loft":
			spd2 = 19.0 + 19.0 * q + 0.1 * speed_in
			el2 = rng.randf_range(24.0, 36.0)
			if q < 0.33:
				el2 = rng.randf_range(48.0, 62.0)
				spd2 *= 0.75
		"sweep":
			spd2 = 13.0 + 17.0 * q
			el2 = rng.randf_range(2.0, 10.0) if q > 0.5 else rng.randf_range(20.0, 45.0)
	# Early contact sends the ball squarer on the leg side, late contact squarer on the off side.
	var ang2 := a - e * 260.0 + rng.randfn(0.0, (1.0 - q) * 14.0)
	out["vel"] = dir_vec(ang2, el2) * spd2
	return out
