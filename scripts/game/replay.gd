class_name Replay
extends RefCounted
## Action replays: a scene-light ring buffer of the last few seconds of play (the ball, every player's skeleton,
## the bats, stumps and bails) and a player that shows a slice of it again in slow motion.
##
## Recording copies what the game has already posed, so nothing is simulated twice. While a replay plays, the rigs'
## own processing is switched off by the caller and this class writes the recorded poses straight onto the skeletons.

const HZ := 30.0                  # snapshots per second
const SPAN := 8.0                 # seconds kept
const SPEED := 0.5                # playback speed (1 = real time)
const MAX_WINDOW := 4.0           # longest slice replayed, in recorded seconds
const LEAD_IN := 1.0             # seconds shown before the bat meets the ball
const NO_HIT_WINDOW := 2.6        # slice length when there was no contact (bowled, stumped)
const HOLD := 0.9                 # seconds the last frame stays up, in real time


class Snap:
	var t := 0.0
	var ball := Vector3.ZERO
	var ball_visible := false
	var xf: Array[Transform3D] = []        # players (global), then the extra nodes (local)
	var visible := PackedByteArray()
	var bones := PackedFloat32Array()      # 7 floats a bone: position, rotation quaternion


var frames: Array[Snap] = []
var clock := 0.0                  # recorded time
var contact_t := -1.0             # when the bat met the ball in the current ball, -1 if it did not
var start_t := 0.0                # the slice being replayed
var end_t := 0.0
var play_t := 0.0
var hold_left := 0.0
var _acc := 0.0
var _cursor := 0
var playing := false


func clear() -> void:
	frames.clear()
	clock = 0.0
	_acc = 0.0
	contact_t = -1.0
	playing = false


## The bat met the ball now.
func mark_contact() -> void:
	contact_t = clock


## Everything a snapshot holds, in a fixed order: players, then bats, stumps and bails.
static func _players(actors: Actors) -> Array:
	var list: Array = [actors.batter, actors.non_striker, actors.bowler, actors.umpire, actors.leg_umpire]
	list.append_array(actors.fielders)
	return list


static func _extras(actors: Actors, w: Dictionary) -> Array:
	var list: Array = [actors.bat, actors.ns_bat]
	for key in ["stumps_striker", "stumps_bowler"]:
		var s: Node3D = w[key]
		list.append(s)
		list.append(s.get_node("Bail0"))
		list.append(s.get_node("Bail1"))
	return list


## Call every frame while the ball is in play.
func record(delta: float, actors: Actors, w: Dictionary) -> void:
	clock += delta
	_acc += delta
	if _acc < 1.0 / HZ:
		return
	_acc = fmod(_acc, 1.0 / HZ)
	var snap := Snap.new()
	snap.t = clock
	var ball: Node3D = w["ball"]
	snap.ball = ball.global_position
	snap.ball_visible = ball.visible
	for r in _players(actors):
		var rig: Rig = r
		snap.xf.append(rig.global_transform)
		snap.visible.append(1 if rig.visible else 0)
		var sk: Skeleton3D = rig.body.skel
		for i in sk.get_bone_count():
			var p := sk.get_bone_pose_position(i)
			var q := sk.get_bone_pose_rotation(i)
			snap.bones.append_array(PackedFloat32Array([p.x, p.y, p.z, q.x, q.y, q.z, q.w]))
	for n in _extras(actors, w):
		snap.xf.append((n as Node3D).transform)
	frames.append(snap)
	while frames.size() > 1 and clock - frames[0].t > SPAN:
		frames.pop_front()


func can_play() -> bool:
	return frames.size() > 8


## Picks the slice to show and starts at its beginning. Returns false when there is nothing worth replaying.
func begin() -> bool:
	if not can_play():
		return false
	end_t = frames[frames.size() - 1].t
	if contact_t > 0.0:
		start_t = contact_t - LEAD_IN
	else:
		start_t = end_t - NO_HIT_WINDOW
	start_t = maxf(start_t, end_t - MAX_WINDOW)
	start_t = maxf(start_t, frames[0].t)
	play_t = start_t
	hold_left = HOLD
	_cursor = 0
	playing = true
	return true


## Seconds into the replay where the bat meets the ball (negative if no contact), for camera cuts.
func contact_in_play() -> float:
	return contact_t - start_t if contact_t > 0.0 else -1.0


func replay_time() -> float:
	return play_t - start_t


## Advances the replay by real time `delta` and poses the scene. Returns true once it has finished.
func tick(delta: float, actors: Actors, w: Dictionary) -> bool:
	if play_t < end_t:
		play_t = minf(play_t + delta * SPEED, end_t)
	else:
		hold_left -= delta
	_apply(play_t, actors, w)
	if hold_left <= 0.0:
		playing = false
	return not playing


func _apply(t: float, actors: Actors, w: Dictionary) -> void:
	while _cursor < frames.size() - 2 and frames[_cursor + 1].t <= t:
		_cursor += 1
	var a: Snap = frames[_cursor]
	var b: Snap = frames[mini(_cursor + 1, frames.size() - 1)]
	var u := 0.0 if b.t <= a.t else clampf((t - a.t) / (b.t - a.t), 0.0, 1.0)

	var ball: Node3D = w["ball"]
	ball.global_position = a.ball.lerp(b.ball, u)
	ball.visible = a.ball_visible

	var players := _players(actors)
	var bi := 0
	for i in players.size():
		var rig: Rig = players[i]
		rig.global_transform = a.xf[i].interpolate_with(b.xf[i], u)
		rig.visible = a.visible[i] == 1
		var sk: Skeleton3D = rig.body.skel
		for k in sk.get_bone_count():
			var o := bi + k * 7
			var pa := Vector3(a.bones[o], a.bones[o + 1], a.bones[o + 2])
			var pb := Vector3(b.bones[o], b.bones[o + 1], b.bones[o + 2])
			var qa := Quaternion(a.bones[o + 3], a.bones[o + 4], a.bones[o + 5], a.bones[o + 6])
			var qb := Quaternion(b.bones[o + 3], b.bones[o + 4], b.bones[o + 5], b.bones[o + 6])
			sk.set_bone_pose_position(k, pa.lerp(pb, u))
			sk.set_bone_pose_rotation(k, qa.slerp(qb, u))
		bi += sk.get_bone_count() * 7
	var extras := _extras(actors, w)
	for j in extras.size():
		(extras[j] as Node3D).transform = a.xf[players.size() + j].interpolate_with(b.xf[players.size() + j], u)
