class_name Actors
extends RefCounted
## Everyone on the field: builds the rigs and animates them (strokes, bowling action, fielding, keeping,
## umpire signals). The game tells it what is happening; it decides how bodies move.

const BAT_STANCE_POS := Vector3(-0.02, 0.88, -0.3)
const BAT_STANCE_ROT := Vector3(0.0, 0.0, 0.35)
const BAT_BACKLIFT_POS := Vector3(0.14, 1.18, -0.2)
const BAT_BACKLIFT_ROT := Vector3(0.0, 0.0, 1.9)
const BATTER_HOME := Vector3(0.17, 0.0, 0.95)

var root: Node3D
var batter: Rig
var non_striker: Rig
var bowler: Rig
var umpire: Rig
var leg_umpire: Rig
var fielders: Array = []         # Rig per fielding position; the bowler doubles as the last position
var bat: Node3D
var ns_bat: Node3D
var time := 0.0

var _bat_keys: Array = []         # [abs_time, pos, rot]
var _fielder_jobs := {}           # index -> job Dictionary
var _signal := ""
var _signal_until := 0.0
var _bowl_style := "pace"
var _ball_pos := Vector3.ZERO
var batters_running := false
static var realistic := true     # false: the old primitive figures (faster, used by the rig gallery)
## -1 while a left-hander is on strike: everything on the field is shown mirrored (the game logic is not).
var mirror := 1.0


func M(p: Vector3) -> Vector3:
	return Vector3(p.x * mirror, p.y, p.z)


## Side-on stance for the striker; a left-hander is the mirror image of a right-hander.
func _batter_basis() -> Basis:
	return Basis.from_scale(Vector3(mirror, 1.0, 1.0)) * Basis(Vector3.UP, PI / 2.0)


## Coloured limited-overs kit: shirt in the team colour, trousers a darker shade of it.
static func batting_kit(col: Color) -> Dictionary:
	return {"shirt": col, "trousers": col.darkened(0.55), "headgear": "helmet", "cap": col.darkened(0.45), "pads": true, "gloves": true}


static func fielding_kit(col: Color, keeper: bool = false) -> Dictionary:
	if keeper:
		return {"shirt": col, "trousers": col.darkened(0.55), "headgear": "cap", "cap": col.darkened(0.4), "pads": true, "keeper": true}
	return {"shirt": col, "trousers": col.darkened(0.55), "headgear": "cap", "cap": col.darkened(0.4)}


func setup(root_: Node3D, bat_col: Color, field_col: Color) -> void:
	root = root_
	batter = _rig(batting_kit(bat_col))
	batter.rotation.y = PI / 2.0         # side-on: faces the off side, front shoulder to the bowler
	bat = _make_bat(batter)
	non_striker = _rig(batting_kit(bat_col))
	ns_bat = _make_bat(non_striker)
	bowler = _rig(fielding_kit(field_col))
	var ump_kit := {"shirt": Color(0.72, 0.84, 0.95), "trousers": Color(0.1, 0.1, 0.12), "headgear": "hat",
		"cap": Color(0.95, 0.95, 0.9), "shoes": Color(0.08, 0.08, 0.08)}
	umpire = _rig(ump_kit)
	leg_umpire = _rig(ump_kit)
	for i in 10:
		fielders.append(_rig(fielding_kit(field_col, i == 0)))


## Removes every player (used between innings, when the kits swap).
func clear() -> void:
	for r in [batter, non_striker, bowler, umpire, leg_umpire]:
		if r != null:
			(r as Node).queue_free()
	for f in fielders:
		(f as Node).queue_free()
	fielders.clear()


## Batters set off: bats carried in one hand, bodies upright so the run cycle takes over.
func set_running(on: bool) -> void:
	if on == batters_running:
		return
	batters_running = on
	if on:
		_bat_keys.clear()
		batter.transform.basis = Basis.IDENTITY
		batter.set_pose(Poses.STAND, 8.0)
		non_striker.set_pose(Poses.STAND, 8.0)


var _built := 0


## Each player: an invisible animation rig driving a realistic, kitted human body.
func _rig(kit: Dictionary) -> Rig:
	var r := Rig.new()
	root.add_child(r)
	var k := kit.duplicate()
	k["skin_tone"] = [0, 1, 2, 0, 3, 1, 2, 0, 1, 3, 2, 0, 1, 2, 3, 0][_built % 16]
	_built += 1
	if realistic:
		r.build(k, false)
		r.body = HumanBody.dress(r, k)
	else:
		r.build(k)
	return r


func _make_bat(owner: Rig) -> Node3D:
	var pivot := Node3D.new()
	pivot.name = "Bat"
	owner.add_child(pivot)
	var wood := WorldBuilder.mat(Color(0.88, 0.77, 0.55), 0.55)
	WorldBuilder.cylinder(0.017, 0.3, WorldBuilder.mat(Color(0.12, 0.12, 0.14), 0.8), Vector3(0, -0.15, 0), pivot)
	WorldBuilder.box(Vector3(0.108, 0.56, 0.035), wood, Vector3(0, -0.58, 0.0), pivot)
	WorldBuilder.box(Vector3(0.05, 0.4, 0.03), wood, Vector3(0, -0.62, 0.028), pivot)   # the spine on the back
	WorldBuilder.box(Vector3(0.09, 0.08, 0.002), WorldBuilder.mat(Color(0.8, 0.1, 0.1), 0.5), Vector3(0, -0.4, -0.019), pivot)
	return pivot


# ------------------------------------------------------------------ between balls

func new_ball(style: String, field: Array, mirror_: float = 1.0) -> void:
	mirror = mirror_
	_bowl_style = style
	batters_running = false
	_fielder_jobs.clear()
	_signal = ""
	batter.transform = Transform3D(_batter_basis(), M(BATTER_HOME))
	batter.snap_pose(Poses.BAT_STANCE)
	bat.position = BAT_STANCE_POS
	bat.rotation = BAT_STANCE_ROT
	_bat_keys.clear()

	non_striker.position = M(Vector3(1.05, 0.0, 19.6))
	non_striker.rotation = Vector3.ZERO
	non_striker.snap_pose(Poses.STAND)
	ns_bat.position = Vector3(0.28, 0.85, -0.12)
	ns_bat.rotation = Vector3(0.4, 0.0, 0.15)

	bowler.position = M(Vector3(-1.3, 0.0, 34.0) if style == "pace" else Vector3(-0.9, 0.0, 25.5))
	bowler.rotation = Vector3.ZERO
	bowler.snap_pose(Poses.STAND)
	bowler.hand_target = {"l": null, "r": null}
	bowler.hand_global = {"l": null, "r": null}

	umpire.position = M(Vector3(0.35, 0.0, 22.3))
	umpire.rotation = Vector3.ZERO
	umpire.snap_pose(Poses.STAND)
	umpire.set_pose(Poses.SIGNAL_NONE)
	leg_umpire.position = M(Vector3(24.0, 0.0, 1.0))
	leg_umpire.look_at(Vector3(0.0, 0.0, 1.0), Vector3.UP)
	leg_umpire.snap_pose(Poses.STAND)

	for i in fielders.size():
		var f: Rig = fielders[i]
		f.hand_global = {"l": null, "r": null}
		f.hand_target = {"l": null, "r": null}
		f.rotation = Vector3.ZERO
		if i >= field.size() - 1:
			f.visible = false
			continue
		f.visible = true
		f.position = M(field[i][1])
		f.look_at(Vector3(0.0, 0.0, 1.0), Vector3.UP)
		f.snap_pose(Poses.KEEPER if i == 0 else Poses.STAND)
		if i == 0:
			f.hand_target = {"l": Vector3(-0.08, 0.5, -0.4), "r": Vector3(0.08, 0.5, -0.4)}


## The bowler's approach and action. f: 0..1 through the run-up.
func runup(f: float, style: String) -> void:
	var start := M(Vector3(-1.3, 0.0, 34.0) if style == "pace" else Vector3(-0.9, 0.0, 25.5))
	var stop := M(Vector3(-0.52, 0.0, 18.75) if style == "pace" else Vector3(-0.59, 0.0, 19.2))
	var p := start.lerp(stop, f)
	# Gather and leap into the delivery stride.
	p.y = maxf(0.0, sin(clampf((f - 0.8) / 0.12, 0.0, 1.0) * PI)) * (0.28 if style == "pace" else 0.1)
	bowler.position = p
	if f < 0.8:
		bowler.set_pose({"arm_r": Vector3(0.2, 0.0, 0.12)}, 8.0)
	elif f < 0.92:
		bowler.set_pose(Poses.BOWL_GATHER, 16.0)
		_set_bowling_arm(lerpf(0.2, -1.2, (f - 0.8) / 0.12))
	else:
		_set_bowling_arm(lerpf(-1.2, -PI - 0.3, (f - 0.92) / 0.08))

	# Fielders walk in as the bowler runs in; the non-striker backs up.
	for i in range(1, fielders.size()):
		var fr: Rig = fielders[i]
		if not fr.visible:
			continue
		if f > 0.45 and f < 0.95:
			var to := (Vector3(0.0, 0.0, 1.0) - fr.position)
			to.y = 0.0
			fr.position += to.normalized() * 0.022
		if f > 0.75:
			fr.set_pose(Poses.READY, 6.0)
	non_striker.position.z = lerpf(19.6, 18.6, clampf((f - 0.5) / 0.5, 0.0, 1.0))
	if f > 0.6:
		batter.set_pose({"chest_rot": Vector3(-0.3, 0.12, 0.0)}, 6.0)
		_bat_to(BAT_BACKLIFT_POS.lerp(BAT_STANCE_POS, 1.0 - clampf((f - 0.6) / 0.4, 0.0, 1.0)),
			BAT_BACKLIFT_ROT.lerp(BAT_STANCE_ROT, 1.0 - clampf((f - 0.6) / 0.4, 0.0, 1.0)))


func _set_bowling_arm(angle: float) -> void:
	bowler.cur["arm_r"] = Vector3(angle, 0.0, 0.1)
	bowler.tgt["arm_r"] = Vector3(angle, 0.0, 0.1)
	bowler.cur["elbow_r"] = 0.05
	bowler.tgt["elbow_r"] = 0.05


func _bat_to(pos: Vector3, rot: Vector3) -> void:
	bat.position = pos
	bat.rotation = rot


## Follow-through after release (called every frame while the ball is in flight).
func follow_through(t_since_release: float) -> void:
	var k := clampf(t_since_release / 0.35, 0.0, 1.0)
	_set_bowling_arm(lerpf(-PI - 0.3, -TAU + 0.1, k))
	bowler.set_pose(Poses.BOWL_FOLLOW, 10.0)
	bowler.position = bowler.position.move_toward(M(Vector3(0.4, 0.0, 15.8)), 0.09)
	bowler.position.y = 0.0


# ------------------------------------------------------------------ batting

static func shot_family(type: String, foot: String, angle: float) -> String:
	if type == "sweep":
		return "sweep"
	if type == "defend":
		return "vertical"
	if foot == "back" and angle > 40.0 and angle < 150.0:
		return "pull"
	if foot == "back" and angle < -60.0:
		return "cut"
	if type == "loft" and angle > 60.0 and angle < 150.0:
		return "pull"
	return "vertical"


## Plays a stroke so the bat arrives at contact_time (absolute, on this object's clock).
func start_shot(shot: Dictionary, contact_in: float) -> void:
	var type: String = shot["type"]
	var foot: String = shot["foot"]
	var angle: float = shot.get("angle", 0.0)
	var fam := shot_family(type, foot, angle)
	var tc := time + maxf(contact_in, 0.05)
	var t0 := time
	var yaw := deg_to_rad(clampf(angle, -120.0, 120.0)) * 0.6
	match fam:
		"sweep":
			batter.set_pose(Poses.BAT_SWEEP, 16.0)
		_:
			batter.set_pose(Poses.BAT_BACK_FOOT if foot == "back" else Poses.BAT_FRONT_FOOT, 16.0)
	if foot == "advance":
		var tw := root.create_tween()
		tw.tween_property(batter, "position", M(BATTER_HOME + Vector3(0.0, 0.0, 1.6)), 0.35)
	var contact_pos := Vector3(-0.05, 0.98, -0.4) if foot == "back" else Vector3(-0.45, 0.72, -0.36)
	_bat_keys = [[t0, bat.position, bat.rotation]]
	match fam:
		"vertical":
			_bat_keys.append([tc - 0.15, BAT_BACKLIFT_POS, Vector3(0.0, yaw * 0.3, 1.9)])
			_bat_keys.append([tc, contact_pos, Vector3(0.0, yaw, 0.05)])
			if type == "defend":
				_bat_keys.append([tc + 0.45, contact_pos + Vector3(0.05, 0.02, 0.0), Vector3(0.1, yaw, 0.1)])
			else:
				_bat_keys.append([tc + 0.3, Vector3(-0.4, 1.45, -0.18), Vector3(0.0, yaw, -2.3)])
		"pull":
			_bat_keys.append([tc - 0.15, Vector3(0.05, 1.28, -0.25), Vector3(0.0, 0.0, 1.9)])
			_bat_keys.append([tc - 0.05, Vector3(-0.1, 1.12, -0.38), Vector3(1.4, 0.7, 0.0)])
			_bat_keys.append([tc, Vector3(-0.2, 1.05, -0.28), Vector3(1.45, 1.57, 0.0)])
			_bat_keys.append([tc + 0.28, Vector3(0.05, 1.25, 0.28), Vector3(1.3, 3.0, 0.0)])
		"cut":
			_bat_keys.append([tc - 0.15, Vector3(0.05, 1.3, -0.25), Vector3(0.0, 0.0, 2.0)])
			_bat_keys.append([tc, Vector3(-0.12, 1.0, -0.45), Vector3(1.4, 1.1, 0.0)])
			_bat_keys.append([tc + 0.28, Vector3(-0.05, 1.3, -0.5), Vector3(1.2, -0.4, 0.0)])
		"sweep":
			_bat_keys.append([tc - 0.15, Vector3(0.0, 1.0, -0.3), Vector3(0.0, 0.0, 1.8)])
			_bat_keys.append([tc, Vector3(-0.5, 0.5, -0.35), Vector3(1.5, 1.57, 0.0)])
			_bat_keys.append([tc + 0.3, Vector3(-0.15, 0.75, 0.25), Vector3(1.35, 3.0, 0.0)])


func leave_ball() -> void:
	batter.set_pose(Poses.BAT_LEAVE, 10.0)
	_bat_keys = [[time, bat.position, bat.rotation], [time + 0.22, Vector3(0.1, 1.5, -0.12), Vector3(0.0, 0.0, 2.7)]]


# ------------------------------------------------------------------ fielding

## A fielder runs to a point, arriving at arrive_at seconds from now. kind: "catch" | "dive" | "field" | "back_up"
func fielder_chase(i: int, point: Vector3, arrive_in: float, kind: String) -> void:
	var r := fielder_rig(i)
	var p := M(point)
	_fielder_jobs[i] = {"kind": kind, "from": r.position, "to": Vector3(p.x, 0.0, p.z),
		"t0": time, "t1": time + maxf(arrive_in, 0.05), "done": false}


func fielder_throw(i: int) -> void:
	var r := fielder_rig(i)
	r.set_pose(Poses.THROW_WINDUP, 14.0)
	var job: Dictionary = _fielder_jobs.get(i, {})
	job["throw_at"] = time + 0.3
	_fielder_jobs[i] = job


func fielder_rig(i: int) -> Rig:
	if i == fielders.size():
		return bowler
	return fielders[i]


# ------------------------------------------------------------------ umpire

func umpire_signal(kind: String, seconds: float = 2.5) -> void:
	_signal = kind
	_signal_until = time + seconds
	match kind:
		"out":
			umpire.set_pose(Poses.SIGNAL_OUT, 9.0)
		"six":
			umpire.set_pose(Poses.SIGNAL_SIX, 9.0)
		"four":
			umpire.set_pose(Poses.SIGNAL_FOUR, 9.0)
		"wide":
			umpire.set_pose(Poses.SIGNAL_WIDE, 9.0)
		"no_ball":
			umpire.set_pose(Poses.SIGNAL_NO_BALL, 9.0)


func celebrate() -> void:
	for f in fielders:
		if (f as Rig).visible:
			(f as Rig).set_pose(Poses.CELEBRATE, 6.0)
	bowler.set_pose(Poses.CELEBRATE, 6.0)


func show_foreground(show: bool) -> void:
	for r in [bowler, non_striker, umpire, batter]:
		(r as Node3D).visible = show


# ------------------------------------------------------------------ per frame

func update(delta: float, ball_pos: Vector3, ball_live: bool) -> void:
	time += delta
	_ball_pos = ball_pos
	# Everyone watches the ball while it is live; otherwise the batter eyes the bowler and the rest the batter.
	for r in [batter, non_striker, bowler, umpire, leg_umpire]:
		if ball_live:
			(r as Rig).look_target = ball_pos
		elif r == batter:
			(r as Rig).look_target = bowler.global_position + Vector3(0, 1.6, 0)
		else:
			(r as Rig).look_target = Vector3(0.0, 1.2, 1.0)
	if batters_running:
		bat.position = Vector3(0.28, 0.92, -0.08)
		bat.rotation = Vector3(0.9, 0.0, 0.15)
		batter.hand_global = {"l": null, "r": bat.to_global(Vector3(0, -0.03, 0))}
	else:
		_update_bat()
		batter.hand_global = {"l": bat.to_global(Vector3(0, -0.03, 0)), "r": bat.to_global(Vector3(0, -0.13, 0))}
	non_striker.hand_global = {"l": null, "r": ns_bat.to_global(Vector3(0, -0.03, 0))}

	for i in fielders.size():
		var f: Rig = fielders[i]
		if not f.visible:
			continue
		f.look_target = ball_pos if ball_live else Vector3(0.0, 1.2, 1.0)
		if _fielder_jobs.has(i):
			_run_job(i, f)
		elif i == 0:
			_keeper_hands(f, ball_pos, ball_live)
	if _fielder_jobs.has(fielders.size()):
		_run_job(fielders.size(), bowler)

	if _signal == "four" and time < _signal_until:
		umpire.cur["arm_r"] = Vector3(1.5, 0.0, 0.3 + 0.9 * sin(time * 9.0))
	if _signal != "" and time >= _signal_until:
		_signal = ""
		umpire.set_pose(Poses.SIGNAL_NONE, 5.0)


func _update_bat() -> void:
	if _bat_keys.size() < 2:
		return
	var last: Array = _bat_keys[_bat_keys.size() - 1]
	if time >= float(last[0]):
		_bat_to(last[1], last[2])
		return
	for k in range(_bat_keys.size() - 1):
		var a: Array = _bat_keys[k]
		var b: Array = _bat_keys[k + 1]
		if time >= float(a[0]) and time < float(b[0]):
			var u := smoothstep(0.0, 1.0, (time - float(a[0])) / maxf(float(b[0]) - float(a[0]), 0.001))
			_bat_to((a[1] as Vector3).lerp(b[1], u), (a[2] as Vector3).lerp(b[2], u))
			return


func _keeper_hands(k: Rig, ball_pos: Vector3, live: bool) -> void:
	var d := k.global_position.distance_to(ball_pos)
	if live and d < 2.2 and ball_pos.z > k.global_position.z - 0.5:
		k.hand_global = {"l": ball_pos + Vector3(-0.06, 0, 0), "r": ball_pos + Vector3(0.06, 0, 0)}
	else:
		k.hand_global = {"l": null, "r": null}


func _run_job(i: int, f: Rig) -> void:
	var job: Dictionary = _fielder_jobs[i]
	if job.is_empty():
		return
	if job.has("t1"):
		var u := clampf((time - float(job["t0"])) / maxf(float(job["t1"]) - float(job["t0"]), 0.01), 0.0, 1.0)
		var to: Vector3 = job["to"]
		var from: Vector3 = job["from"]
		var pos := from.lerp(to, u)
		var move := to - from
		if u < 1.0 and move.length() > 0.3:
			f.position = pos
			f.look_at(f.position + Vector3(move.x, 0.0, move.z), Vector3.UP)
			f.set_pose(Poses.STAND, 8.0)
		elif not job.get("done", false):
			job["done"] = true
			f.position = to
			var kind: String = job["kind"]
			if kind == "dive":
				var side := signf((_ball_pos - f.global_position).dot(f.global_basis.x))
				var tw := root.create_tween()
				tw.tween_property(f, "rotation:z", -side * 1.25, 0.18)
				f.set_pose({"pelvis": Vector3(0, 0.55, 0)}, 14.0)
			elif kind == "field":
				f.set_pose(Poses.PICKUP, 14.0)
		# Hands go to the ball when it is close, for catches and pick-ups.
		var d := f.global_position.distance_to(_ball_pos)
		if d < 2.4 and job["kind"] != "back_up":
			f.hand_global = {"l": _ball_pos + Vector3(-0.05, 0, 0), "r": _ball_pos + Vector3(0.05, 0, 0)}
		else:
			f.hand_global = {"l": null, "r": null}
	if job.has("throw_at") and time >= float(job["throw_at"]) and not job.get("thrown", false):
		job["thrown"] = true
		f.hand_global = {"l": null, "r": null}
		f.rotation.z = 0.0
		f.set_pose(Poses.THROW_RELEASE, 16.0)
