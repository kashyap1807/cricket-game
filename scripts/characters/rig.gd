class_name Rig
extends Node3D
## Articulated cricketer. A joint hierarchy with shaped body parts, animated by:
##   - a base pose (pelvis, chest, feet, arms) that blends smoothly towards whatever pose is set,
##   - two-bone IK for legs (feet targets) and optionally for arms (hand targets),
##   - an automatic run/walk cycle driven by how fast the character is actually moving,
##   - head tracking of a look target (usually the ball).
## The rig faces -z in its own space; +x is its right.

const UPPER_ARM := 0.29
const FORE_ARM := 0.27
const THIGH := 0.45
const SHIN := 0.43
const ANKLE_H := 0.08
const STAND_PELVIS := Vector3(0.0, 0.93, 0.0)

var kit: Dictionary = {}
var pelvis: Node3D
var chest: Node3D
var head: Node3D
var shoulder := {}
var elbow := {}
var wrist := {}
var hip := {}
var knee := {}
var ankle := {}

## Current (smoothed) pose values and their targets. Positions are in rig space.
var cur := {}
var tgt := {}
var blend_rate := 10.0
## Hand IK targets in rig space (Vector3) or null for forward kinematics (arm_l / arm_r rotations).
var hand_target := {"l": null, "r": null}
## Global-space hand targets take priority over rig-space ones (used for catching / holding the bat).
var hand_global := {"l": null, "r": null}
var look_target = null
var gait_enabled := true
var gait_scale := 1.0

var body: HumanBody = null        # the realistic skinned human this rig drives (null = show the primitive figure)
var _visual := true
var _last_pos := Vector3.ZERO
var _speed := 0.0
var _vel_local := Vector3.ZERO
var _phase := 0.0
var _first := true


static func default_pose() -> Dictionary:
	return {
		"pelvis": STAND_PELVIS, "pelvis_rot": Vector3.ZERO, "chest_rot": Vector3.ZERO,
		"foot_l": Vector3(-0.12, 0.0, 0.0), "foot_r": Vector3(0.12, 0.0, 0.0),
		"foot_yaw_l": 0.0, "foot_yaw_r": 0.0,
		"arm_l": Vector3(0.05, 0.0, -0.12), "arm_r": Vector3(0.05, 0.0, 0.12),
		"elbow_l": 0.15, "elbow_r": 0.15,
	}


## kit keys: shirt, trousers, skin, headgear ("helmet" | "cap" | "hat" | ""), pads, gloves, keeper, shoes
## visual = false builds only the joints (an invisible driver for a HumanBody).
func build(kit_: Dictionary, visual: bool = true) -> Rig:
	kit = kit_
	_visual = visual
	var shirt := WorldBuilder.mat(kit.get("shirt", Color(0.2, 0.3, 0.7)), 0.85)
	var trousers := WorldBuilder.mat(kit.get("trousers", Color(0.95, 0.95, 0.93)), 0.9)
	var skin := WorldBuilder.mat(kit.get("skin", Color(0.6, 0.43, 0.32)), 0.7)
	var shoes := WorldBuilder.mat(kit.get("shoes", Color(0.95, 0.95, 0.95)), 0.6)
	var pad_m := WorldBuilder.mat(Color(0.97, 0.97, 0.95), 0.7)

	pelvis = _joint(self, "Pelvis", STAND_PELVIS)
	var hips := WorldBuilder.capsule(0.13, 0.36, trousers, Vector3(0, -0.02, 0), pelvis)
	hips.rotation.z = PI / 2.0
	hips.scale = Vector3(1.0, 1.0, 0.85)
	chest = _joint(pelvis, "Chest", Vector3(0.0, 0.08, 0.0))
	var torso := WorldBuilder.capsule(0.17, 0.6, shirt, Vector3(0.0, 0.25, 0.0), chest)
	torso.scale = Vector3(1.18, 1.0, 0.72)
	var neck_j := _joint(chest, "Neck", Vector3(0.0, 0.5, 0.0))
	WorldBuilder.cylinder(0.045, 0.1, skin, Vector3(0, 0.03, 0), neck_j)
	head = _joint(neck_j, "Head", Vector3(0.0, 0.08, 0.0))
	var skull := WorldBuilder.sphere(0.1, skin, Vector3(0.0, 0.07, 0.0), head)
	skull.scale = Vector3(0.95, 1.1, 1.0)
	WorldBuilder.sphere(0.018, skin, Vector3(0.0, 0.05, -0.1), head)   # nose
	_headgear(String(kit.get("headgear", "")), kit.get("cap", Color(0.1, 0.15, 0.35)))

	for side in ["l", "r"]:
		var sx := -1.0 if side == "l" else 1.0
		shoulder[side] = _joint(chest, "Shoulder_" + side, Vector3(sx * 0.2, 0.43, 0.0))
		WorldBuilder.sphere(0.065, shirt, Vector3.ZERO, shoulder[side])
		WorldBuilder.capsule(0.052, UPPER_ARM + 0.08, shirt, Vector3(0, -UPPER_ARM / 2.0, 0), shoulder[side])
		elbow[side] = _joint(shoulder[side], "Elbow_" + side, Vector3(0, -UPPER_ARM, 0))
		WorldBuilder.capsule(0.042, FORE_ARM + 0.06, skin, Vector3(0, -FORE_ARM / 2.0, 0), elbow[side])
		wrist[side] = _joint(elbow[side], "Wrist_" + side, Vector3(0, -FORE_ARM, 0))
		if kit.get("keeper", false):
			var g := WorldBuilder.box(Vector3(0.13, 0.17, 0.08), pad_m, Vector3(0, -0.06, 0), wrist[side])
			g.rotation.x = 0.2
		elif kit.get("gloves", false):
			WorldBuilder.sphere(0.058, pad_m, Vector3(0, -0.05, 0), wrist[side])
		else:
			WorldBuilder.sphere(0.045, skin, Vector3(0, -0.04, 0), wrist[side])

		hip[side] = _joint(pelvis, "Hip_" + side, Vector3(sx * 0.1, -0.04, 0.0))
		WorldBuilder.capsule(0.078, THIGH + 0.1, trousers, Vector3(0, -THIGH / 2.0, 0), hip[side])
		knee[side] = _joint(hip[side], "Knee_" + side, Vector3(0, -THIGH, 0))
		WorldBuilder.capsule(0.06, SHIN + 0.06, trousers, Vector3(0, -SHIN / 2.0, 0), knee[side])
		if kit.get("pads", false):
			WorldBuilder.box(Vector3(0.15, SHIN + 0.12, 0.09), pad_m, Vector3(0, -SHIN / 2.0 + 0.04, -0.06), knee[side])
			var roll := WorldBuilder.capsule(0.03, 0.16, pad_m, Vector3(0, 0.07, -0.08), knee[side])
			roll.rotation.z = PI / 2.0
		ankle[side] = _joint(knee[side], "Ankle_" + side, Vector3(0, -SHIN, 0))
		WorldBuilder.box(Vector3(0.1, 0.075, 0.27), shoes, Vector3(0, -0.045, -0.06), ankle[side])

	cur = default_pose()
	tgt = cur.duplicate()
	if not visual:
		_strip_meshes(self)
	return self


func _strip_meshes(n: Node) -> void:
	for c in n.get_children():
		if c is MeshInstance3D:
			c.queue_free()
		else:
			_strip_meshes(c)


func _joint(parent: Node3D, n: String, pos: Vector3) -> Node3D:
	var j := Node3D.new()
	j.name = n
	j.position = pos
	parent.add_child(j)
	return j


func _headgear(kind: String, col: Color) -> void:
	match kind:
		"helmet":
			var shell := WorldBuilder.sphere(0.125, WorldBuilder.mat(col, 0.35), Vector3(0, 0.09, 0.005), head)
			shell.scale = Vector3(1.0, 0.95, 1.08)
			var peak := WorldBuilder.box(Vector3(0.2, 0.015, 0.08), WorldBuilder.mat(col, 0.35), Vector3(0, 0.12, -0.13), head)
			peak.rotation.x = -0.25
			var grille_m := WorldBuilder.mat(Color(0.75, 0.75, 0.78), 0.3)
			for i in 3:
				WorldBuilder.box(Vector3(0.17, 0.008, 0.008), grille_m, Vector3(0, 0.07 - i * 0.04, -0.13 + i * 0.005), head)
		"cap":
			var c := WorldBuilder.cylinder(0.105, 0.07, WorldBuilder.mat(col, 0.8), Vector3(0, 0.14, 0), head)
			c.scale = Vector3(1.0, 1.0, 1.05)
			WorldBuilder.box(Vector3(0.15, 0.01, 0.1), WorldBuilder.mat(col, 0.8), Vector3(0, 0.11, -0.13), head)
		"hat":
			WorldBuilder.cylinder(0.11, 0.08, WorldBuilder.mat(col, 0.9), Vector3(0, 0.15, 0), head)
			WorldBuilder.cylinder(0.2, 0.01, WorldBuilder.mat(col, 0.9), Vector3(0, 0.11, 0), head)


## Blend towards a pose (missing keys keep their current targets).
func set_pose(p: Dictionary, rate: float = 10.0) -> void:
	for k in p:
		tgt[k] = p[k]
	blend_rate = rate


## Jump straight to a pose (no blending), e.g. when re-placing a player between balls.
func snap_pose(p: Dictionary) -> void:
	set_pose(p)
	for k in p:
		cur[k] = p[k]
	_first = true


func speed() -> float:
	return _speed


func _process(delta: float) -> void:
	var gp := global_position
	if _first:
		_last_pos = gp
		_first = false
	var v := (gp - _last_pos) / maxf(delta, 0.0001)
	_last_pos = gp
	var sp := Vector2(v.x, v.z).length()
	if sp > 14.0:
		sp = 0.0   # teleported, not running
	var k := 1.0 - exp(-12.0 * delta)
	_speed = lerpf(_speed, sp, k)
	_vel_local = _vel_local.lerp(global_basis.inverse() * Vector3(v.x, 0.0, v.z) if sp <= 14.0 else Vector3.ZERO, k)

	var kb := 1.0 - exp(-blend_rate * delta)
	for key in tgt:
		var a = cur.get(key)
		var b = tgt[key]
		if a is float or a is int:
			cur[key] = lerpf(a, b, kb)
		else:
			cur[key] = (a as Vector3).lerp(b, kb)
	_apply(delta)


func _apply(delta: float) -> void:
	var w := clampf((_speed - 0.35) / 1.4, 0.0, 1.0) * gait_scale if gait_enabled else 0.0
	var cycle := clampf(1.0 + _speed * 0.42, 1.3, 4.0)
	_phase = fmod(_phase + delta * _speed / cycle, 1.0)
	var dir := Vector3(_vel_local.x, 0.0, _vel_local.z)
	dir = dir.normalized() if dir.length() > 0.01 else Vector3(0, 0, -1)
	var stride := clampf(_speed * 0.26, 0.25, 1.05)
	var lift := clampf(_speed * 0.045, 0.05, 0.28)
	var run_k := clampf(_speed / 7.0, 0.0, 1.0)

	var pp: Vector3 = cur["pelvis"]
	pp.y -= w * (0.03 + 0.05 * run_k + 0.03 * absf(cos(TAU * 2.0 * _phase)))
	pelvis.position = pp
	pelvis.rotation = cur["pelvis_rot"]
	var cr: Vector3 = cur["chest_rot"]
	cr.x -= w * 0.28 * run_k
	cr.y += w * 0.15 * sin(TAU * _phase)
	chest.rotation = cr

	for side in ["l", "r"]:
		var ph := _phase + (0.0 if side == "l" else 0.5)
		var s := sin(TAU * ph)
		var base_foot: Vector3 = cur["foot_" + side]
		var neutral := Vector3(-0.11 if side == "l" else 0.11, 0.0, 0.0)
		var foot := base_foot.lerp(neutral, w) + (dir * (stride * 0.5 * s) + Vector3(0, lift * maxf(0.0, cos(TAU * ph)), 0)) * w
		var yaw: float = cur["foot_yaw_" + side]
		var t := to_global(foot + Vector3(0, ANKLE_H, 0))
		var knee_hint := to_global(foot + Vector3(0, 0.55, -0.7).rotated(Vector3.UP, yaw))
		_solve(hip[side], knee[side], t, knee_hint, THIGH, SHIN)
		(ankle[side] as Node3D).global_basis = global_basis * Basis(Vector3.UP, yaw)

		var hg = hand_global[side]
		var hl = hand_target[side]
		var sx := -1.0 if side == "l" else 1.0
		if hg != null or hl != null:
			var ht: Vector3 = hg if hg != null else to_global(hl)
			var elbow_hint := to_global(Vector3(sx * 0.45, 0.6, 0.35))
			_solve(shoulder[side], elbow[side], ht, elbow_hint, UPPER_ARM, FORE_ARM)
		else:
			var ar: Vector3 = cur["arm_" + side]
			# Arms swing opposite to the leg on the same side when running.
			ar.x += w * (0.5 + 0.5 * run_k) * -sin(TAU * ph)
			ar.z += w * sx * 0.12
			(shoulder[side] as Node3D).rotation = ar
			(elbow[side] as Node3D).rotation = Vector3(float(cur["elbow_" + side]) + w * 1.1 * run_k, 0.0, 0.0)

	_look()
	if body != null:
		body.retarget()


func _look() -> void:
	if look_target != null:
		var lt: Vector3 = look_target
		var to := lt - head.global_position
		var fwd := -chest.global_basis.z
		if to.length() > 0.2 and fwd.dot(to.normalized()) > -0.2 and absf(to.normalized().y) < 0.97:
			# Look in rig space so a mirrored rig turns its head the right way.
			var dl := (global_basis.inverse() * to).normalized()
			head.global_basis = global_basis * Basis.looking_at(dl, Vector3.UP)
		else:
			head.rotation = Vector3.ZERO
	else:
		head.rotation = Vector3.ZERO


## Two-bone IK: points root_j's -y at the elbow/knee and mid_j's -y at the target, bending towards the pole.
## Solved in the rig's own space, so a mirrored rig (a left-hander) stays consistent.
func _solve(root_j: Node3D, mid_j: Node3D, target: Vector3, pole: Vector3, a: float, b: float) -> void:
	var s := to_local(root_j.global_position)
	var tl := to_local(target)
	var to_t := tl - s
	var dist := to_t.length()
	var dir := to_t / dist if dist > 0.0001 else Vector3.DOWN
	var d := clampf(dist, 0.05, a + b - 0.002)
	var cos_a := clampf((a * a + d * d - b * b) / (2.0 * a * d), -1.0, 1.0)
	var sin_a := sqrt(1.0 - cos_a * cos_a)
	var pd := to_local(pole) - s
	var perp := pd - dir * pd.dot(dir)
	if perp.length() < 0.0001:
		perp = dir.cross(Vector3.RIGHT)
	perp = perp.normalized()
	var e := s + (dir * cos_a + perp * sin_a) * a
	var reach := s + dir * d
	root_j.global_basis = global_basis * _bone_basis(e - s, perp)
	mid_j.global_basis = global_basis * _bone_basis(reach - e, perp)


static func _bone_basis(v: Vector3, hint: Vector3) -> Basis:
	var y := -v.normalized()
	# -z of the bone faces the bend direction, so knee pads and kneecaps face forward.
	var z := -(hint - y * hint.dot(y))
	z = z.normalized() if z.length() > 0.0001 else y.cross(Vector3.RIGHT).normalized()
	var x := y.cross(z)
	return Basis(x, y, z)
