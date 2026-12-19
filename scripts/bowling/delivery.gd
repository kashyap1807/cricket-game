class_name Delivery
extends RefCounted
## One ball: the bowler's variation, its release state and the movement it carries.
## Lateral values are for a right-handed batter: + moves towards leg, - towards off.

const PACE_TYPES: Array[String] = ["Seam up", "Inswinger", "Outswinger", "Off-cutter", "Leg-cutter", "Slower ball"]
const SPIN_TYPES: Array[String] = ["Off-break", "Leg-break", "Googly", "Top-spinner", "Arm ball", "Slider"]

var style := "pace"            # "pace" or "spin"
var kind := "Seam up"
var speed_kmh := 135.0
var target := Vector3.ZERO     # intended landing point
var release_pos := Vector3(-0.28, 2.15, 18.6)
var release_vel := Vector3.ZERO
var swing := 0.0               # lateral acceleration in the air (m/s^2)
var drift := 0.0               # spinner's drift (m/s^2)
var seam := 0.0                # sideways velocity gained off the seam on pitching (m/s)
var turn := 0.0                # sideways velocity gained from spin on pitching (m/s)
var bounce_e := 0.5            # vertical restitution of the pitch
var skid := 0.87               # forward speed kept after pitching
var no_ball := false

## Match conditions, set from the menu. Multipliers on how much the ball does.
const PITCHES := {
	"Balanced": {"seam": 1.0, "swing": 1.0, "turn": 1.0, "bounce": 0.0, "skid": 0.0, "uneven": 0.0},
	"Green seamer": {"seam": 1.7, "swing": 1.3, "turn": 0.75, "bounce": 0.04, "skid": 0.01, "uneven": 0.0},
	"Dusty turner": {"seam": 0.8, "swing": 0.9, "turn": 1.6, "bounce": -0.02, "skid": -0.03, "uneven": 0.05},
	"Flat road": {"seam": 0.55, "swing": 0.7, "turn": 0.7, "bounce": 0.02, "skid": 0.03, "uneven": 0.0},
}
static var pitch := "Balanced"
static var night := false


static func make(style_: String, kind_: String, target_: Vector3, base_speed_kmh: float, rng: RandomNumberGenerator) -> Delivery:
	var d := Delivery.new()
	d.style = style_
	d.kind = kind_
	d.target = Vector3(target_.x, Dims.BALL_RADIUS, maxf(target_.z, 0.35))
	var spd := base_speed_kmh
	if style_ == "pace":
		# Right-arm over the wicket: released just to the left of the stumps from the bowler's view.
		d.release_pos = Vector3(-0.28, 2.15, 18.6)
		d.bounce_e = 0.50
		d.skid = 0.87
		d.seam = rng.randf_range(-0.35, 0.35)
		match kind_:
			"Inswinger":
				d.swing = rng.randf_range(3.2, 4.8)
			"Outswinger":
				d.swing = -rng.randf_range(3.2, 4.8)
			"Off-cutter":
				d.seam = rng.randf_range(0.9, 1.5)
				spd *= 0.9
			"Leg-cutter":
				d.seam = -rng.randf_range(0.9, 1.5)
				spd *= 0.9
			"Slower ball":
				spd *= 0.78
				d.bounce_e = 0.44
				d.skid = 0.8
	else:
		d.release_pos = Vector3(-0.35, 1.95, 19.1)
		d.bounce_e = 0.48
		d.skid = 0.78
		match kind_:
			"Off-break":
				d.turn = rng.randf_range(1.4, 2.4)
				d.drift = -0.5
			"Leg-break":
				d.turn = -rng.randf_range(1.6, 2.6)
				d.drift = 0.5
			"Googly":
				d.turn = rng.randf_range(1.3, 2.2)
				d.drift = 0.3
			"Top-spinner":
				d.turn = rng.randf_range(-0.2, 0.2)
				d.bounce_e = 0.58
				d.skid = 0.74
			"Arm ball":
				d.drift = -0.9
				d.skid = 0.9
				spd *= 1.08
			"Slider":
				d.turn = rng.randf_range(-0.3, 0.3)
				d.skid = 0.93
				d.bounce_e = 0.42
				spd *= 1.05
	var c: Dictionary = PITCHES.get(pitch, PITCHES["Balanced"])
	d.seam *= c["seam"]
	d.swing *= float(c["swing"]) * (1.2 if night else 1.0)     # the white ball swings more under lights
	d.turn *= c["turn"]
	d.drift *= c["turn"]
	d.bounce_e += float(c["bounce"]) + rng.randf_range(-float(c["uneven"]), float(c["uneven"]))
	d.skid = clampf(d.skid + float(c["skid"]), 0.6, 0.97)
	d.speed_kmh = spd * rng.randf_range(0.97, 1.03)
	d.solve_release()
	return d


## Finds the release velocity that makes the ball pitch on target, allowing for drag and swing.
func solve_release() -> void:
	var v := speed_kmh / 3.6
	var aim := target
	for i in 12:
		release_vel = _velocity_towards(aim, v)
		var land = BallSim.simulate_delivery(self, -2.0)["landing"]
		if land == null:
			aim.z += 0.5
			continue
		var lp: Vector3 = land
		var err := target - lp
		if absf(err.x) < 0.004 and absf(err.z) < 0.004:
			break
		aim.x += err.x
		aim.z += err.z


func _velocity_towards(aim: Vector3, v: float) -> Vector3:
	var flat := Vector2(aim.x - release_pos.x, aim.z - release_pos.z)
	var dist := flat.length()
	var vh := v * 0.985
	var t := dist / vh
	var vy := (Dims.BALL_RADIUS - release_pos.y + 0.5 * Dims.GRAVITY * t * t) / t
	var dir := flat / dist
	return Vector3(dir.x * vh, vy, dir.y * vh)


## Same delivery as the batter expects it: only the share of swing/drift/turn they picked up.
func as_read_by_batter(seen: float) -> Delivery:
	var c := Delivery.new()
	c.style = style
	c.kind = kind
	c.speed_kmh = speed_kmh
	c.target = target
	c.release_pos = release_pos
	c.release_vel = release_vel
	c.swing = swing * seen
	c.drift = drift * seen
	c.seam = 0.0
	c.turn = turn * seen
	c.bounce_e = bounce_e
	c.skid = skid
	return c


static func length_name(style_: String, z: float) -> String:
	if style_ == "pace":
		if z < 1.6:
			return "Yorker"
		if z < 4.0:
			return "Full"
		if z < 7.0:
			return "Good length"
		if z < 10.0:
			return "Short"
		return "Bouncer"
	if z < 1.6:
		return "Yorker"
	if z < 3.2:
		return "Full / flighted"
	if z < 5.5:
		return "Good length"
	return "Short"


static func line_name(x: float) -> String:
	if x < -0.6:
		return "Wide outside off"
	if x < -0.16:
		return "Outside off"
	if x < -0.07:
		return "Off stump"
	if x <= 0.07:
		return "Middle stump"
	if x <= 0.16:
		return "Leg stump"
	return "Down leg"
