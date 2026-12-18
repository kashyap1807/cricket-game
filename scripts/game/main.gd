extends Node3D
## Cricket prototype: one innings under T20I playing conditions.
## You bat (computer bowls) or you bowl (computer bats). Run with "-- --autoplay" for computer v computer.

enum Mode { BAT, BOWL, AUTO }
enum Phase { READY, RUNUP, FLIGHT, IN_FIELD, REVIEW_WINDOW, REPLAY, RESULT, INNINGS_OVER }

const OVERS := 3
const RUNUP_TIME := 1.5
const READY_TIME := 1.3
const RESULT_TIME := 2.4
const REVIEW_WINDOW_TIME := 5.0
const REPLAY_TIME := 7.5
const BATTER_SKILL := 0.78
const AI_AGGRESSION := 0.55
const BAT_IDLE := 0.35
const BAT_BACKLIFT := 1.7

var rng := RandomNumberGenerator.new()
var mode := Mode.BAT
var phase := Phase.READY
var phase_t := 0.0
var ms: MatchState
var hud: Hud
var w: Dictionary = {}

# Bowling choices (when you bowl)
var style := "pace"
var kind_idx := 0
var aim := Vector3(-0.1, 0.0, 6.0)
var meter_value := 0.0
var meter_locked := -1.0
var last_speed := ""

# The current ball
var d: Delivery
var flight: Dictionary = {}
var t := 0.0
var res: Dictionary = {}
var fast_short := false
var swing_started := false
var charge := false
var field: Array = []
var hit: Dictionary = {}
var hit_t := 0.0
var fielder_start := Vector3.ZERO
var on_field_out := false
var lbw_review: Dictionary = {}
var reviewing_side := ""
var replay_reviewed := false
var trail_points: Array[Vector3] = []
var cam_pos := Vector3(0.6, 9.0, 52.0)
var cam_look := Vector3(0.0, 0.9, 1.5)
var force_lbw := false   # developer flag "-- --force-lbw": every ball pads up, to check the DRS replay


func _ready() -> void:
	rng.randomize()
	if "--autoplay" in OS.get_cmdline_user_args():
		mode = Mode.AUTO
	force_lbw = "--force-lbw" in OS.get_cmdline_user_args()
	w = WorldBuilder.build(self)
	hud = Hud.new()
	add_child(hud)
	_new_innings()


func _mode_name() -> String:
	return ["BAT", "BOWL", "AUTO"][mode]


func _kinds(s: String) -> Array[String]:
	return Delivery.PACE_TYPES if s == "pace" else Delivery.SPIN_TYPES


## You choose when bowling; otherwise the computer alternates a fast bowler and an off-spinner by over.
func _bowling_style() -> String:
	if mode == Mode.BOWL:
		return style
	return "pace" if (ms.legal_balls / 6) % 2 == 0 else "spin"


func _new_innings() -> void:
	ms = MatchState.new(OVERS)
	if mode == Mode.BOWL:
		ms.batting_team = "Highland Tigers"
		ms.bowling_team = "Coastal Kings (you)"
	elif mode == Mode.BAT:
		ms.batting_team = "Coastal Kings (you)"
		ms.bowling_team = "Highland Tigers"
	hud.set_help(_mode_name())
	hud.show_message("New innings", Hud.WHITE, "%d overs under T20I playing conditions" % OVERS)
	hud.set_commentary("")
	_to_ready()


func _to_ready() -> void:
	phase = Phase.READY
	phase_t = 0.0
	res = {}
	hit = {}
	swing_started = false
	charge = false
	meter_locked = -1.0
	meter_value = 0.0
	trail_points.clear()
	_clear_tracking()
	hud.hide_drs()
	hud.set_prompt("")
	field = Fielding.field_for(_bowling_style(), ms.is_powerplay())
	_place_fielders()
	_reset_players()
	_show_foreground(true)
	(w["ball"] as Node3D).visible = false


# ---------------------------------------------------------------- per frame

func _process(delta: float) -> void:
	phase_t += delta
	match phase:
		Phase.READY:
			_tick_ready(delta)
		Phase.RUNUP:
			_tick_runup()
		Phase.FLIGHT:
			_tick_flight(delta)
		Phase.IN_FIELD:
			_tick_field(delta)
		Phase.REVIEW_WINDOW:
			if phase_t >= REVIEW_WINDOW_TIME:
				_start_replay(false)
		Phase.REPLAY:
			_tick_replay()
		Phase.RESULT:
			if phase_t >= RESULT_TIME:
				_after_result()
		Phase.INNINGS_OVER:
			if mode == Mode.AUTO and phase_t > 5.0:
				_new_innings()
	_update_camera(delta)
	_update_trail()
	hud.set_score(ms, _mode_name())
	hud.set_bowling(mode == Mode.BOWL, style, _kinds(style), kind_idx, aim, meter_value, last_speed)


func _tick_ready(delta: float) -> void:
	var marker: Node3D = w["marker"]
	if mode == Mode.BOWL:
		var mv := Vector2.ZERO
		if Input.is_key_pressed(KEY_LEFT):
			mv.x -= 1.0
		if Input.is_key_pressed(KEY_RIGHT):
			mv.x += 1.0
		if Input.is_key_pressed(KEY_UP):
			mv.y += 1.0
		if Input.is_key_pressed(KEY_DOWN):
			mv.y -= 1.0
		aim.x = clampf(aim.x + mv.x * 0.7 * delta, -1.2, 1.0)
		aim.z = clampf(aim.z - mv.y * 4.0 * delta, 0.4, 12.0)   # up on screen = further away = fuller
		marker.visible = true
		marker.position = Vector3(aim.x, 0.03, aim.z)
		hud.set_prompt("SPACE to run in" if phase_t > 0.8 else "")
	else:
		marker.visible = false
		if phase_t >= READY_TIME:
			_begin_runup()


func _begin_runup() -> void:
	phase = Phase.RUNUP
	phase_t = 0.0
	hud.set_prompt("")


func _tick_runup() -> void:
	var s := _bowling_style()
	var f := clampf(phase_t / RUNUP_TIME, 0.0, 1.0)
	var start := Vector3(-1.3, 0.0, 34.0) if s == "pace" else Vector3(-0.9, 0.0, 25.5)
	var stop := Vector3(-0.52, 0.0, 18.6) if s == "pace" else Vector3(-0.59, 0.0, 19.1)
	var b: Node3D = w["bowler"]
	b.position = start.lerp(stop, f)
	b.position.y = absf(sin(phase_t * 13.0)) * 0.07
	(w["bowler_arm"] as Node3D).rotation.x = -clampf((f - 0.7) / 0.3, 0.0, 1.0) * TAU
	if mode == Mode.BOWL and meter_locked < 0.0:
		meter_value = f * 1.15
	if f > 0.6:
		var bat: Node3D = w["bat"]
		bat.rotation.z = lerpf(BAT_IDLE, BAT_BACKLIFT, clampf((f - 0.6) / 0.4, 0.0, 1.0))
	if phase_t >= RUNUP_TIME:
		_release()


func _release() -> void:
	var s := _bowling_style()
	var kind := ""
	var target := Vector3.ZERO
	var speed := 0.0
	var front_foot_nb := false
	if mode == Mode.BOWL:
		kind = _kinds(s)[kind_idx]
		var v := meter_locked if meter_locked >= 0.0 else 0.6
		var err := maxf(0.0, absf(v - 0.85) - 0.07)
		target = aim + Vector3(rng.randfn(0.0, 0.04 + err * 0.6), 0.0, rng.randfn(0.0, 0.12 + err * 2.0))
		front_foot_nb = v > 1.0
		speed = (139.0 if s == "pace" else 86.0) + rng.randf_range(-3.0, 3.0)
	else:
		var plan := AiBowler.choose(s, not ms.fast_short_would_be_no_ball(), rng)
		if force_lbw:
			plan = {"kind": "Inswinger" if s == "pace" else "Off-break", "target": Vector3(rng.randf_range(-0.35, 0.1), 0.0, 3.2), "speed": plan["speed"]}
		kind = plan["kind"]
		target = plan["target"]
		speed = plan["speed"]
		front_foot_nb = rng.randf() < 0.03
	d = Delivery.make(s, kind, target, speed, rng)
	flight = BallSim.simulate_delivery(d)
	fast_short = BallResolver.is_fast_short(d, flight)
	var bouncer_nb := fast_short and ms.fast_short_would_be_no_ball()
	d.no_ball = front_foot_nb or bouncer_nb
	last_speed = "%d km/h %s" % [roundi(d.speed_kmh), kind]
	t = 0.0
	phase = Phase.FLIGHT
	phase_t = 0.0
	(w["ball"] as Node3D).visible = true
	(w["marker"] as Node3D).visible = false
	var land_v = flight["landing"]
	var land: Vector3 = d.target if land_v == null else land_v
	hud.set_commentary("%s  -  %s, %s" % [last_speed, Delivery.length_name(s, land.z), Delivery.line_name(land.x).to_lower()])
	if d.no_ball:
		hud.show_message("NO BALL", Hud.AMBER, "Front-foot no ball - free hit next" if front_foot_nb else "Second fast short ball this over (clause 41.6)", 1.8)
	elif fast_short:
		hud.show_message("", Hud.WHITE, "Fast short ball: that's the one bouncer for this over", 1.6)
	if mode != Mode.BAT:
		var shot := AiBatter.decide(d, flight, BATTER_SKILL, AI_AGGRESSION, rng)
		if force_lbw:
			shot = {"leave": true}
		res = BallResolver.resolve_ball(d, flight, shot, rng)


func _tick_flight(delta: float) -> void:
	t += delta
	var bw: Node3D = w["bowler"]
	bw.position = bw.position.move_toward(Vector3(0.3, 0.0, 16.2), delta * 5.0)
	var samples: Array = flight["samples"]
	if res.is_empty():
		# You did not play a shot: the ball reaches you and you have left it.
		var reach := BallSim.state_at_z(samples, 1.3)
		if reach.is_empty() or t >= float(reach["t"]):
			res = BallResolver.resolve_ball(d, flight, {"leave": true}, rng, t)
			_leave_pose()
	if not res.is_empty() and not swing_started:
		var sh: Dictionary = res["shot"]
		if sh.get("leave", false):
			if t >= float(res.get("contact_t", 0.0)) - 0.35:
				_leave_pose()
		elif t >= float(res["contact_t"]) - ShotSystem.SWING_TIME:
			_swing(sh)
	var kind: String = res.get("kind", "")
	if kind == "hit" or kind == "edge":
		if t >= float(res["t"]):
			_begin_field()
			return
	elif kind != "" and t >= float(res["t"]):
		_place_ball(res["pos"])
		_end_delivery()
		return
	_place_ball(BallSim.pos_at_t(samples, t))


func _tick_field(delta: float) -> void:
	hit_t += delta
	var path: Array = hit["path"]
	var et: float = hit["t"]
	_place_ball(BallSim.pos_at_t(path, minf(hit_t, et)))
	var fi: int = hit["fielder"]
	if fi >= 0:
		var n := _fielder_node(fi)
		var p: Vector3 = hit["point"]
		n.position = fielder_start.lerp(Vector3(p.x, 0.0, p.z), clampf(hit_t / maxf(et, 0.01), 0.0, 1.0))
	if hit_t >= et + 0.3:
		_finish_hit()


func _tick_replay() -> void:
	var samples: Array = flight["samples"]
	var st := BallSim.state_at_z(samples, 0.0)
	var t_end: float = st.get("t", res["t"])
	var rt := minf(phase_t * 0.32, t_end)
	_place_ball(BallSim.pos_at_t(samples, rt))
	var a: Dictionary = res["lbw"]
	var rows: Array = []
	if phase_t > 1.4:
		var lc: String = a["landing"]
		rows.append(["PITCHING", lc, Hud.RED if lc == LbwEngine.OUTSIDE_LEG else Hud.GREEN])
	if phase_t > 2.4:
		var imp: Dictionary = a["impact"]
		var ic: String = imp["cat"]
		var txt := ic if imp["side"] == "" else "%s (%s)" % [ic, imp["side"]]
		var col := Hud.GREEN
		if ic == LbwEngine.UMPIRES_CALL:
			col = Hud.AMBER
		elif ic == LbwEngine.OUTSIDE and not (not a["genuine_shot"] and imp["side"] == "off"):
			col = Hud.RED
		if not a["genuine_shot"]:
			txt += "  - no shot"
		rows.append(["IMPACT", txt, col])
	if phase_t > 3.4:
		var wc: String = a["wicket"]
		rows.append(["WICKETS", wc, Hud.GREEN if wc == LbwEngine.HITTING else (Hud.AMBER if wc == LbwEngine.UMPIRES_CALL else Hud.RED)])
	var decision := ""
	var dcol := Hud.WHITE
	if phase_t > 4.4:
		var out: bool = lbw_review["out"]
		decision = "OUT" if out else "NOT OUT"
		dcol = Hud.RED if out else Hud.GREEN
		if replay_reviewed:
			decision += "\n" + String(lbw_review["status"])
	var title := "DRS REVIEW (%s)  on-field: %s" % [reviewing_side, "OUT" if on_field_out else "NOT OUT"] if replay_reviewed \
		else "BALL TRACKING (not reviewed)  on-field: %s" % ("OUT" if on_field_out else "NOT OUT")
	hud.show_drs(title, rows, decision, dcol)
	if phase_t >= REPLAY_TIME:
		_finish_lbw()


# ---------------------------------------------------------------- input

func _unhandled_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	match k.keycode:
		KEY_TAB:
			mode = Mode.BOWL if mode == Mode.BAT else Mode.BAT
			_new_innings()
			return
		KEY_ENTER, KEY_KP_ENTER:
			_new_innings()
			return
		KEY_H:
			hud.toggle_help()
			return
		KEY_R:
			if phase == Phase.REVIEW_WINDOW:
				_start_replay(true)
			return
		KEY_SPACE:
			if mode == Mode.BOWL and phase == Phase.READY:
				_begin_runup()
			elif mode == Mode.BOWL and phase == Phase.RUNUP:
				if meter_locked < 0.0:
					meter_locked = meter_value
			else:
				_skip()
			return
	if mode == Mode.BAT:
		_bat_key(k.keycode)
	elif mode == Mode.BOWL:
		_bowl_key(k.keycode)


func _skip() -> void:
	match phase:
		Phase.READY:
			if mode != Mode.BOWL:
				_begin_runup()
		Phase.RESULT:
			_after_result()
		Phase.REVIEW_WINDOW:
			_start_replay(false)
		Phase.REPLAY:
			if phase_t > 1.0:
				_finish_lbw()


func _bat_key(code: int) -> void:
	match code:
		KEY_A:
			_user_shot("defend")
		KEY_S:
			_user_shot("ground")
		KEY_D:
			_user_shot("loft")
		KEY_F:
			_user_shot("sweep")
		KEY_C:
			if phase == Phase.RUNUP or (phase == Phase.FLIGHT and res.is_empty() and t < 0.25):
				charge = true
				hud.show_message("", Hud.WHITE, "Charging down the track!", 1.0)


func _bowl_key(code: int) -> void:
	if code >= KEY_1 and code <= KEY_6:
		kind_idx = code - KEY_1
	elif code == KEY_T and phase == Phase.READY:
		style = "spin" if style == "pace" else "pace"
		field = Fielding.field_for(style, ms.is_powerplay())
		_place_fielders()
		_reset_players()


## You pressed a stroke key: everything about the shot is fixed now (direction held, footwork, timing).
func _user_shot(type: String) -> void:
	if phase != Phase.FLIGHT or not res.is_empty():
		return
	var dir := Vector2.ZERO
	if Input.is_key_pressed(KEY_LEFT):
		dir.x -= 1.0
	if Input.is_key_pressed(KEY_RIGHT):
		dir.x += 1.0
	if Input.is_key_pressed(KEY_UP):
		dir.y += 1.0
	if Input.is_key_pressed(KEY_DOWN):
		dir.y -= 1.0
	var foot := BallResolver.auto_foot(d, flight["landing"])
	if Input.is_key_pressed(KEY_SHIFT):
		foot = "back"
	if charge:
		foot = "advance"
	if type == "sweep":
		foot = "front"
	var at := BallSim.state_at_z(flight["samples"], BallResolver.contact_z(foot))
	if at.is_empty():
		return
	var e := t + ShotSystem.SWING_TIME - float(at["t"])
	var angle := ShotSystem.angle_from_input(dir, (at["pos"] as Vector3).x)
	var shot := {"leave": false, "type": type, "foot": foot, "angle": angle, "timing_error": e, "skill": BATTER_SKILL}
	res = BallResolver.resolve_ball(d, flight, shot, rng, t)
	_swing(shot)


# ---------------------------------------------------------------- outcomes

func _begin_field() -> void:
	var ev: Dictionary = res["eval"]
	hit = Fielding.resolve(res["pos"], res["exit_vel"], field, rng)
	hit_t = 0.0
	phase = Phase.IN_FIELD
	phase_t = 0.0
	var fi: int = hit["fielder"]
	fielder_start = _fielder_node(fi).position if fi >= 0 else Vector3.ZERO
	var title := String(ev["name"])
	if res["kind"] == "edge":
		title = {"outside": "Outside edge!", "inside": "Inside edge", "top": "Top edge!"}.get(String(ev["edge"]), "Edge")
	hud.show_message(title, Hud.WHITE, "%s   -   contact %d%%" % [ev["timing"], roundi(float(ev["quality"]) * 100.0)], 1.6)


func _finish_hit() -> void:
	var b := {"runs": 0, "no_ball": d.no_ball, "fast_short": fast_short}
	var fi: int = hit["fielder"]
	var fname: String = field[fi][0] if fi >= 0 else ""
	var ev: Dictionary = res["eval"]
	var head := ""
	var sub := ""
	var col := Hud.WHITE
	match String(hit["kind"]):
		"caught":
			b["wicket"] = "Caught"
			head = "OUT! Caught behind" if fi == 0 else "OUT! Caught"
			sub = "%s, caught by %s" % [ev["name"], fname]
			col = Hud.RED
		"six":
			b["runs"] = 6
			head = "SIX!"
			sub = String(ev["name"])
			col = Hud.AMBER
		"four":
			b["runs"] = 4
			head = "FOUR!"
			sub = String(ev["name"])
			col = Hud.AMBER
		_:
			var r: int = hit["runs"]
			b["runs"] = r
			head = "No run" if r == 0 else ("%d run" % r if r == 1 else "%d runs" % r)
			sub = "%s, fielded at %s" % [ev["name"], fname.to_lower()]
			if hit.get("dropped", false):
				head = "DROPPED!  " + head
				col = Hud.AMBER
	_complete_ball(b, head, col, sub)


func _end_delivery() -> void:
	var b := {"runs": 0, "no_ball": d.no_ball, "fast_short": fast_short}
	match String(res["kind"]):
		"bowled":
			b["wicket"] = "Bowled"
			(w["stumps_striker"] as Node3D).rotation.x = -0.35
			_complete_ball(b, "PLAYED ON!" if res.get("played_on", false) else "BOWLED!", Hud.RED, "Timber!")
		"stumped":
			b["wicket"] = "Stumped"
			(w["stumps_striker"] as Node3D).rotation.x = 0.25
			_complete_ball(b, "STUMPED!", Hud.RED, "Charged, missed, and the keeper did the rest")
		"pad":
			_lbw_appeal()
		_:
			var wide := not d.no_ball and BallResolver.is_wide(flight)
			b["wide"] = wide
			var sh: Dictionary = res["shot"]
			var head := "Wide" if wide else ("Left alone" if sh.get("leave", false) else "Beaten!")
			var sub := ""
			if res.has("eval"):
				var ev: Dictionary = res["eval"]
				sub = "Played and missed: %s (%s)" % [String(ev["name"]).to_lower(), String(ev["timing"]).to_lower()]
			_complete_ball(b, head, Hud.WHITE, sub)


func _lbw_appeal() -> void:
	on_field_out = bool(res["umpire_out"])
	var protected := ms.free_hit_now or d.no_ball
	if protected:
		on_field_out = false
	hud.show_message("HOWZAT!", Hud.AMBER, "Umpire: %s" % ("OUT" if on_field_out else "not out"), 3.0)
	reviewing_side = "batting" if on_field_out else "fielding"
	var user_side := ""
	if mode == Mode.BAT:
		user_side = "batting"
	elif mode == Mode.BOWL:
		user_side = "fielding"
	if not protected and int(ms.reviews[reviewing_side]) > 0:
		if reviewing_side == user_side:
			phase = Phase.REVIEW_WINDOW
			phase_t = 0.0
			hud.set_prompt("R = review (%d left)      SPACE = accept" % ms.reviews[reviewing_side])
			return
		if user_side != reviewing_side:
			var truth := LbwEngine.review(res["lbw"], on_field_out)
			if (bool(truth["out"]) != on_field_out and rng.randf() < 0.8) or rng.randf() < 0.07:
				_start_replay(true)
				return
	_start_replay(false)


func _start_replay(reviewed: bool) -> void:
	replay_reviewed = reviewed
	phase = Phase.REPLAY
	phase_t = 0.0
	hud.set_prompt("")
	if reviewed:
		lbw_review = LbwEngine.review(res["lbw"], on_field_out)
		ms.use_review(reviewing_side, lbw_review["status"])
	else:
		lbw_review = {"out": on_field_out, "status": "", "reason": ""}
	_show_foreground(false)
	_draw_tracking()


func _finish_lbw() -> void:
	var out: bool = lbw_review["out"]
	var b := {"runs": 0, "no_ball": d.no_ball, "fast_short": fast_short}
	if out:
		b["wicket"] = "LBW"
	hud.hide_drs()
	_clear_tracking()
	_show_foreground(true)
	var sub := ""
	if replay_reviewed:
		sub = "Review %s: %s" % [String(lbw_review["status"]).to_lower(), lbw_review["reason"]]
	_complete_ball(b, "OUT! LBW" if out else "NOT OUT", Hud.RED if out else Hud.GREEN, sub)


func _complete_ball(b: Dictionary, head: String, col: Color, sub: String) -> void:
	var note := ms.record(b)
	if note != "":
		head = "NOT OUT"
		sub = note
		col = Hud.AMBER
	hud.show_message(head, col, sub, RESULT_TIME + 0.3)
	if mode == Mode.AUTO:
		print("%s ov  %-28s %-22s %s  -> %s" % [ms.overs_text(), last_speed, head, sub, ms.score_text()])
	phase = Phase.RESULT
	phase_t = 0.0


func _after_result() -> void:
	if ms.is_over():
		phase = Phase.INNINGS_OVER
		phase_t = 0.0
		hud.show_message("Innings complete: %s (%s ov)" % [ms.score_text(), ms.overs_text()], Hud.AMBER,
			"ENTER for a new innings, TAB to switch batting / bowling", 600.0)
		return
	_to_ready()


# ---------------------------------------------------------------- visuals

func _place_ball(p: Vector3) -> void:
	(w["ball"] as Node3D).position = p


func _fielder_node(i: int) -> Node3D:
	if i == field.size() - 1:
		return w["bowler"]
	return (w["fielders"] as Array)[i]


func _place_fielders() -> void:
	var nodes: Array = w["fielders"]
	for i in nodes.size():
		var n: Node3D = nodes[i]
		if i >= field.size() - 1:
			n.visible = false
			continue
		n.visible = true
		n.position = field[i][1]
		n.look_at(Vector3(0.0, 0.0, 1.0), Vector3.UP)


func _reset_players() -> void:
	var batter: Node3D = w["batter"]
	batter.position = Vector3(0.13, 0.0, 0.95)
	var bat: Node3D = w["bat"]
	bat.rotation = Vector3(0.0, 0.0, BAT_IDLE)
	var s := _bowling_style()
	var b: Node3D = w["bowler"]
	b.position = Vector3(-1.3, 0.0, 34.0) if s == "pace" else Vector3(-0.9, 0.0, 25.5)
	b.rotation = Vector3.ZERO
	(w["bowler_arm"] as Node3D).rotation = Vector3.ZERO
	(w["stumps_striker"] as Node3D).rotation = Vector3.ZERO


func _foot_position(foot: String) -> Vector3:
	match foot:
		"front":
			return Vector3(0.07, 0.0, 1.4)
		"back":
			return Vector3(0.0, 0.0, 0.45)
		"advance":
			return Vector3(0.07, 0.0, 2.55)
	return Vector3(0.13, 0.0, 0.95)


func _swing(shot: Dictionary) -> void:
	swing_started = true
	var batter: Node3D = w["batter"]
	var bat: Node3D = w["bat"]
	var foot: String = shot["foot"]
	var tw := create_tween()
	tw.tween_property(batter, "position", _foot_position(foot), 0.14 if foot != "advance" else 0.3)
	var angle: float = shot.get("angle", 0.0)
	bat.rotation.y = deg_to_rad(clampf(angle, -120.0, 120.0)) * 0.6
	var bt := create_tween()
	if shot["type"] == "defend":
		bt.tween_property(bat, "rotation:z", 0.15, ShotSystem.SWING_TIME)
	else:
		bt.tween_property(bat, "rotation:z", 0.0, ShotSystem.SWING_TIME)
		bt.tween_property(bat, "rotation:z", -2.1, 0.22)


func _leave_pose() -> void:
	swing_started = true
	var bt := create_tween()
	bt.tween_property(w["bat"], "rotation:z", 2.6, 0.2)


## Replays show only the ball path (like real ball-tracking graphics), so hide the players around the pitch.
func _show_foreground(show: bool) -> void:
	for key in ["bowler", "non_striker", "umpire", "batter"]:
		(w[key] as Node3D).visible = show


func _clear_tracking() -> void:
	for c in (w["tracking"] as Node3D).get_children():
		c.queue_free()


## Ball-tracking graphic: the real path (red) up to impact, the projected path (blue) on to the stumps.
func _draw_tracking() -> void:
	_clear_tracking()
	var root: Node3D = w["tracking"]
	var samples: Array = flight["samples"]
	var t_imp: float = res["t"]
	var st := BallSim.state_at_z(samples, 0.0)
	var t_end: float = st.get("t", t_imp)
	var real_m := WorldBuilder.mat(Color(0.95, 0.25, 0.2, 0.9))
	var proj_m := WorldBuilder.mat(Color(0.2, 0.75, 1.0, 0.6))
	var tt := 0.0
	while tt <= t_end:
		WorldBuilder.sphere(Dims.BALL_RADIUS, real_m if tt <= t_imp else proj_m, BallSim.pos_at_t(samples, tt), root)
		tt += 0.01
	WorldBuilder.box(Vector3(Dims.WICKET_HALF_WIDTH * 2.0, 0.003, Dims.PITCH_LENGTH), WorldBuilder.mat(Color(0.3, 0.9, 0.4, 0.22)),
		Vector3(0.0, 0.021, Dims.PITCH_CENTRE.z), root)
	var a: Dictionary = res["lbw"]
	var track: Dictionary = res["track"]
	if track["landing"] != null:
		var lp: Vector3 = track["landing"]
		var lm := WorldBuilder.cylinder(0.09, 0.004, WorldBuilder.mat(Color(1.0, 1.0, 1.0, 0.85)), Vector3(lp.x, 0.024, lp.z), root)
		lm.name = "Landing"
	var ip: Vector3 = track["impact"]
	WorldBuilder.sphere(0.06, WorldBuilder.mat(Color(1.0, 0.85, 0.2, 0.8)), ip, root)
	var wc: String = a["wicket"]
	var wcol := Color(0.3, 0.95, 0.4, 0.35) if wc == LbwEngine.HITTING else (Color(1.0, 0.7, 0.2, 0.35) if wc == LbwEngine.UMPIRES_CALL else Color(0.95, 0.3, 0.3, 0.35))
	WorldBuilder.box(Vector3(Dims.WICKET_HALF_WIDTH * 2.0, Dims.WICKET_TOP, 0.04), WorldBuilder.mat(wcol), Vector3(0.0, Dims.WICKET_TOP / 2.0, 0.0), root)


func _update_trail() -> void:
	var im: ImmediateMesh = (w["trail"] as MeshInstance3D).mesh
	im.clear_surfaces()
	if phase == Phase.FLIGHT or phase == Phase.IN_FIELD:
		trail_points.append((w["ball"] as Node3D).position)
		if trail_points.size() > 24:
			trail_points.remove_at(0)
	elif phase == Phase.READY:
		trail_points.clear()
	if trail_points.size() >= 2:
		im.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
		for p in trail_points:
			im.surface_add_vertex(p)
		im.surface_end()


func _update_camera(delta: float) -> void:
	var cam: Camera3D = w["camera"]
	# Broadcast view: high behind the bowler's arm, long lens.
	var want_pos := Vector3(0.6, 9.0, 52.0)
	var want_look := Vector3(0.0, 0.7, 1.5)
	var fov := 13.0
	var follow_ball := phase == Phase.IN_FIELD or (phase == Phase.RESULT and not hit.is_empty())
	if follow_ball:
		var bp: Vector3 = (w["ball"] as Node3D).position
		want_pos = Vector3(bp.x * 0.3, 34.0, 64.0)
		want_look = bp
		fov = 46.0
	elif phase == Phase.REPLAY:
		want_pos = Vector3(0.7, 2.1, 14.0)
		want_look = Vector3(0.0, 0.4, 1.2)
		fov = 30.0
	var k := 1.0 - exp(-4.5 * delta)
	cam_pos = cam_pos.lerp(want_pos, k)
	cam_look = cam_look.lerp(want_look, k)
	cam.fov = lerpf(cam.fov, fov, k)
	cam.look_at_from_position(cam_pos, cam_look)
