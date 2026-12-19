extends Node3D
## The game: menu, toss, two innings under ICC playing conditions (T20I or ODI), the chase and the result.
## You bat (the computer bowls) or bowl (the computer bats) depending on which side is batting.
## "-- --autoplay" starts a quick computer-v-computer match; "--force-lbw" makes every ball pad up (developer check).

enum Mode { BAT, BOWL, AUTO }
enum Phase { MENU, TOSS, READY, RUNUP, FLIGHT, IN_FIELD, REVIEW_WINDOW, REPLAY, ACTION_REPLAY, RESULT, BREAK, MATCH_OVER }

const RUNUP_TIME := 1.6
const READY_TIME := 1.3
const RESULT_TIME := 2.4
const REVIEW_WINDOW_TIME := 5.0
const REPLAY_TIME := 7.5
const FORMATS: Array[String] = ["Quick 5 overs", "T10", "T20", "ODI 50"]
const DIFFICULTIES: Array[String] = ["Easy", "Normal", "Hard"]
const MENU_ROWS: Array[String] = ["Format", "Your team", "Opponent", "Difficulty", "Pitch", "Time", "Graphics", "Replays", "Toss call", "Mode"]
const GAME_CAM_POS := Vector3(0.0, 11.0, 33.0)
const GAME_CAM_LOOK := Vector3(0.0, 0.2, 5.5)
const GAME_CAM_FOV := 21.0
const CHASE_CAM_HEIGHT := 22.0
const CHASE_CAM_Z := 60.0
const CHASE_VIEW := 16.0          # metres of field the chase camera keeps in frame (vertically)
const RESULT_RECORD_TIME := 0.6   # the recorder keeps running this long into RESULT so the stumps going over are caught
const QUALITY_NAMES: Array[String] = ["High", "Balanced", "Performance"]
const PITCH_NAMES: Array[String] = ["Balanced", "Green seamer", "Dusty turner", "Flat road"]

var rng := RandomNumberGenerator.new()
var mode := Mode.BAT
var phase := Phase.MENU
var phase_t := 0.0
var game: Match
var st: MatchState
var hud: Hud
var w: Dictionary = {}
var actors: Actors
var autoplay := false
var force_lbw := false

var menu_sel := 0
var menu := {"Format": 0, "Your team": 0, "Opponent": 1, "Difficulty": 1, "Pitch": 0, "Time": 0, "Graphics": 1, "Replays": 0, "Toss call": 0, "Mode": 0}
var card_page := -1

# Your bowling choices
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
var field_t := 0.0
var run: Running
var throw_started := false
var throw_from := Vector3.ZERO
var stumps_broken := false
var on_field_out := false
var lbw_review: Dictionary = {}
var reviewing_side := ""
var replay_reviewed := false
var trail_points: Array[Vector3] = []
var cam_pos := Vector3(0.6, 9.0, 52.0)
var cam_look := Vector3(0.0, 0.9, 1.5)
var mir := 1.0
var sfx: Sfx
var cam_mode := 0
const CAM_NAMES: Array[String] = ["Standard", "Batter's eye", "Stump cam", "Side-on"]
var land_t := INF

# Action replays (four, six, wicket)
var replay := Replay.new()
var replay_pending := false
var replay_kind := ""             # "bowled", "wicket" or "boundary": picks the replay cameras
var replay_big := false           # a six: the boundary camera sits higher
var replay_end_ball := Vector3.ZERO
var replay_stage := 0
var bounce_played := false     # -1 while a left-hander is on strike: the field is shown mirrored, the logic is unchanged


func _ready() -> void:
	rng.randomize()
	var args := OS.get_cmdline_user_args()
	force_lbw = "--force-lbw" in args
	Actors.realistic = not ("--simple" in args)
	if "--no-replays" in args:
		menu["Replays"] = 1
	if "--fps" in args:
		print("GPU: %s (%s)" % [RenderingServer.get_video_adapter_name(), RenderingServer.get_video_adapter_vendor()])
	w = WorldBuilder.build(self, Team.make(Team.ALL[0]).color, Team.make(Team.ALL[1]).color)
	hud = Hud.new()
	add_child(hud)
	sfx = Sfx.new()
	add_child(sfx)
	actors = Actors.new()
	actors.setup(self, Team.make(Team.ALL[0]).color, Team.make(Team.ALL[1]).color)
	actors.new_ball("pace", Fielding.field_for("pace", 2))
	if "--night" in args:
		menu["Time"] = 1
	for arg in args:
		if arg.begins_with("--quality="):
			menu["Graphics"] = clampi(int(arg.substr(10)), 0, 2)
	for arg in args:
		if arg.begins_with("--cam="):
			cam_mode = clampi(int(arg.substr(6)), 0, CAM_NAMES.size() - 1)
	if "--autoplay" in args:
		menu["Mode"] = 1
		_start_match()
	else:
		_to_menu()


# ================================================================== menu, toss, innings

func _to_menu() -> void:
	phase = Phase.MENU
	phase_t = 0.0
	_show_length_bands(false)
	sfx.crowd_level(-22.0)
	hud.set_in_play(false)
	hud.hide_card()
	hud.hide_drs()
	hud.set_prompt("")
	hud.show_message("")
	_draw_menu()


func _draw_menu() -> void:
	var lines: Array[String] = []
	for i in MENU_ROWS.size():
		var key := MENU_ROWS[i]
		lines.append("%s %-11s  < %s >" % [">" if i == menu_sel else " ", key, _menu_value(key)])
	lines.append("")
	lines.append("  Up/Down choose   Left/Right change   ENTER play")
	hud.show_menu("CRICKET LEAGUE 2026", "\n".join(lines))


func _menu_value(key: String) -> String:
	var i: int = menu[key]
	match key:
		"Format":
			return FORMATS[i]
		"Your team", "Opponent":
			return Team.ALL[i]
		"Difficulty":
			return DIFFICULTIES[i]
		"Toss call":
			return ["Heads", "Tails"][i]
		"Pitch":
			return PITCH_NAMES[i]
		"Time":
			return ["Day", "Day/night (floodlights)"][i]
		"Graphics":
			return QUALITY_NAMES[i]
		"Replays":
			return ["On", "Off"][i]
	return ["Play the match", "Watch computer v computer"][i]


func _menu_key(code: int) -> void:
	var key := MENU_ROWS[menu_sel]
	var counts := {"Format": FORMATS.size(), "Your team": 4, "Opponent": 4, "Difficulty": 3, "Pitch": 4, "Time": 2, "Graphics": 3, "Replays": 2, "Toss call": 2, "Mode": 2}
	match code:
		KEY_UP:
			menu_sel = (menu_sel + MENU_ROWS.size() - 1) % MENU_ROWS.size()
		KEY_DOWN:
			menu_sel = (menu_sel + 1) % MENU_ROWS.size()
		KEY_LEFT, KEY_RIGHT:
			var step := 1 if code == KEY_RIGHT else -1
			menu[key] = (int(menu[key]) + step + counts[key]) % counts[key]
			if menu["Your team"] == menu["Opponent"]:
				menu["Opponent"] = (int(menu["Opponent"]) + step + 4) % 4
		KEY_ENTER, KEY_KP_ENTER:
			_start_match()
			return
	_draw_menu()


func _start_match() -> void:
	autoplay = menu["Mode"] == 1
	_apply_conditions()
	var fmt := MatchFormat.by_name(FORMATS[menu["Format"]])
	game = Match.new(fmt, Team.make(Team.ALL[menu["Your team"]]), Team.make(Team.ALL[menu["Opponent"]]))
	hud.hide_menu()
	var call: String = ["Heads", "Tails"][menu["Toss call"]]
	var won := game.toss(call, rng)
	if won and not autoplay:
		phase = Phase.TOSS
		hud.show_menu("You won the toss!", "You called %s - correct.\n\n  1  Bat first\n  2  Bowl first" % call)
		return
	var winner := 0 if won else 1
	var chose := "bat" if rng.randf() < 0.5 else "bowl"
	var bat_first := winner if chose == "bat" else 1 - winner
	_begin_match(bat_first, winner, chose)


func _apply_conditions() -> void:
	Delivery.pitch = PITCH_NAMES[menu["Pitch"]]
	Delivery.night = menu["Time"] == 1
	WorldBuilder.set_night(w, Delivery.night)
	WorldBuilder.set_quality(w, menu["Graphics"])


## Starts a quick match directly (used by the automated play test).
func start_quick_match(you_bat_first: bool) -> void:
	menu["Format"] = 0
	menu["Mode"] = 0
	autoplay = false
	game = Match.new(MatchFormat.by_name(FORMATS[0]), Team.make(Team.ALL[0]), Team.make(Team.ALL[1]))
	hud.hide_menu()
	_begin_match(0 if you_bat_first else 1, 0, "bat" if you_bat_first else "bowl")


func _begin_match(bat_first: int, winner: int, chose: String) -> void:
	game.start(bat_first, winner, chose)
	hud.hide_menu()
	_start_innings()
	hud.show_message(game.toss_text, Hud.AMBER, "%s, %d overs a side  -  %s pitch%s" % [game.format.name, game.format.overs,
		Delivery.pitch.to_lower(), ", under lights" if Delivery.night else ""], 3.5)


func _start_innings() -> void:
	st = game.current()
	if autoplay:
		mode = Mode.AUTO
	else:
		mode = Mode.BAT if st.batting == game.teams[0] else Mode.BOWL
	actors.clear()
	actors = Actors.new()
	actors.setup(self, st.batting.color, st.bowling.color)
	hud.hide_card()
	card_page = -1
	hud.set_in_play(true)
	hud.set_help(_mode_name())
	sfx.crowd_level(-13.0)
	if st.target > 0:
		hud.show_message("%s need %d to win" % [st.batting.name, st.target], Hud.AMBER,
			"%d balls, required rate %.2f" % [st.balls_left(), st.required_rate()], 3.5)
	_to_ready()


func _mode_name() -> String:
	return ["BAT", "BOWL", "AUTO"][mode]


func _kinds(s: String) -> Array[String]:
	return Delivery.PACE_TYPES if s == "pace" else Delivery.SPIN_TYPES


func _style() -> String:
	var s: String = st.bowling.player(st.bowler).get("style", "")
	return s if s != "" else "pace"


func _bowler_speed() -> float:
	var p := st.bowling.player(st.bowler)
	if _style() == "spin":
		return 86.0
	return float(p.get("pace", 0)) if int(p.get("pace", 0)) > 0 else 125.0


## The computer batter's skill: the striker's batting rating, adjusted for difficulty.
func _batter_skill() -> float:
	var base := 0.45 + 0.45 * float(st.striker_card().get("bat", 0.7))
	return clampf(base + [-0.1, 0.0, 0.06][menu["Difficulty"]], 0.3, 0.95)


## How hard the batting side is pushing: rises at the death and with the required rate.
func _aggression() -> float:
	var a := 0.45
	var progress := float(st.legal_balls) / (st.format.overs * 6.0)
	a += 0.25 * clampf((progress - 0.7) / 0.3, 0.0, 1.0)
	if st.target > 0 and st.balls_left() > 0:
		a += clampf((st.required_rate() - 7.5) * 0.05, -0.2, 0.35)
	if st.wickets >= 7:
		a -= 0.1
	return clampf(a, 0.15, 0.95)


func _to_ready() -> void:
	phase = Phase.READY
	phase_t = 0.0
	res = {}
	hit = {}
	run = null
	swing_started = false
	charge = false
	throw_started = false
	stumps_broken = false
	meter_locked = -1.0
	meter_value = 0.0
	trail_points.clear()
	replay.clear()
	replay_pending = false
	_clear_tracking()
	hud.hide_drs()
	hud.set_prompt("")
	if st.bowler == "":
		st.set_bowler(Match.pick_bowler(st, rng))
		hud.set_commentary("New over: %s (%s)" % [st.bowler, "fast" if _style() == "pace" else "spin"])
	mir = -1.0 if st.striker_card().get("hand", "R") == "L" else 1.0
	if autoplay and OS.get_cmdline_user_args().has("--log-frames"):
		print("frame %d striker %s %s" % [Engine.get_frames_drawn(), st.striker_card()["name"], "LEFT" if mir < 0.0 else "right"])
	_reset_field()


func _reset_field() -> void:
	field = Fielding.field_for(_style(), st.max_outside())
	actors.new_ball(_style(), field, mir)
	for key in ["stumps_striker", "stumps_bowler"]:
		var s: Node3D = w[key]
		s.rotation = Vector3.ZERO
		for i in 2:
			var bail: Node3D = s.get_node("Bail%d" % i)
			bail.position = Vector3(-0.055 + i * 0.11, Dims.STUMP_HEIGHT + 0.007, 0.0)
			bail.rotation = Vector3.ZERO
	(w["ball"] as Node3D).visible = false


# ================================================================== per frame

var _fps_t := 0.0


func _process(delta: float) -> void:
	phase_t += delta
	if OS.get_cmdline_user_args().has("--fps"):
		_fps_t += delta
		if _fps_t > 2.0:
			_fps_t = 0.0
			print("FPS %d" % Engine.get_frames_per_second())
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
		Phase.ACTION_REPLAY:
			_tick_action_replay(delta)
		Phase.RESULT:
			if phase_t >= RESULT_TIME:
				if replay_pending:
					_begin_action_replay()
				else:
					_after_result()
		Phase.BREAK:
			if autoplay and phase_t > 6.0:
				_start_innings()
		Phase.MATCH_OVER:
			if autoplay and phase_t > 10.0:
				_start_match()
	var ball: Node3D = w["ball"]
	if phase == Phase.RUNUP:
		ball.visible = true
		ball.global_position = (actors.bowler.wrist["r"] as Node3D).global_position + Vector3(0, -0.05, 0)
	var live := phase == Phase.FLIGHT or phase == Phase.IN_FIELD
	if phase != Phase.ACTION_REPLAY:
		actors.update(delta, ball.global_position, live)
	if _replays_on() and (phase in [Phase.RUNUP, Phase.FLIGHT, Phase.IN_FIELD] or (phase == Phase.RESULT and phase_t < RESULT_RECORD_TIME)):
		replay.record(delta, actors, w)
	_update_camera(delta)
	_update_trail()
	_update_guides()
	if st != null and phase != Phase.MENU and phase != Phase.TOSS:
		hud.set_score(st, _mode_name(), game.innings.size())
		var bname := st.bowler if st.bowler != "" else st.last_over_bowler
		hud.set_bowling(mode == Mode.BOWL and phase in [Phase.READY, Phase.RUNUP, Phase.FLIGHT], bname,
			_style() if st.bowler != "" else "pace", _kinds(_style()), kind_idx, aim, meter_value, last_speed)
		_update_big_screen()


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
		aim.x = clampf(aim.x + mv.x * mir * 0.7 * delta, -1.2, 1.0)
		aim.z = clampf(aim.z - mv.y * 4.0 * delta, 0.4, 12.0)
		marker.visible = true
		marker.position = _vis(Vector3(aim.x, 0.03, aim.z))
		_show_length_bands(true)
		var hint := "SPACE to run in"
		if st.this_over.is_empty() and st.legal_balls % 6 == 0:
			hint += "     B to change bowler"
		hud.set_prompt(hint if phase_t > 0.6 else "")
	else:
		marker.visible = false
		if phase_t >= READY_TIME:
			_begin_runup()


func _begin_runup() -> void:
	phase = Phase.RUNUP
	phase_t = 0.0
	hud.set_prompt("")
	_show_length_bands(false)


var _bands: Node3D
var _bands_key := ""


## While you aim a delivery, the pitch is painted with the length zones of Delivery.length_name, each labelled.
func _show_length_bands(on: bool) -> void:
	if _bands == null:
		_bands = Node3D.new()
		add_child(_bands)
	_bands.visible = on
	if not on:
		return
	var s := _style()
	var key := "%s%d" % [s, int(mir)]
	if key == _bands_key:
		return
	_bands_key = key
	for c in _bands.get_children():
		c.queue_free()
	var edges: Array = [0.0, 1.6, 4.0, 7.0, 10.0, 13.0] if s == "pace" else [0.0, 1.6, 3.2, 5.5, 9.0]
	var cols := [Color(0.95, 0.3, 0.3), Color(0.95, 0.7, 0.2), Color(0.3, 0.9, 0.4), Color(0.3, 0.6, 1.0), Color(0.7, 0.4, 1.0)]
	for i in edges.size() - 1:
		var z0: float = edges[i]
		var z1: float = edges[i + 1]
		var mid := (z0 + z1) * 0.5
		var quad := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(2.2, z1 - z0 - 0.06)
		quad.mesh = pm
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = Color(cols[i], 0.3)
		quad.material_override = m
		quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		quad.position = Vector3(0.0, 0.03, mid)   # the pitch top is at 0.015
		_bands.add_child(quad)
		var lab := Label3D.new()
		lab.text = Delivery.length_name(s, mid)
		lab.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lab.font_size = 40
		lab.pixel_size = 0.012
		lab.outline_size = 10
		lab.modulate = Color(cols[i]).lightened(0.35)
		lab.no_depth_test = true
		lab.position = _vis(Vector3(-3.1, 0.25, mid))
		_bands.add_child(lab)


func _tick_runup() -> void:
	var f := clampf(phase_t / RUNUP_TIME, 0.0, 1.0)
	actors.runup(f, _style())
	if mode == Mode.BOWL and meter_locked < 0.0:
		meter_value = f * Hud.METER_MAX
	if phase_t >= RUNUP_TIME:
		_release()


func _release() -> void:
	var s := _style()
	var kind := ""
	var target := Vector3.ZERO
	var front_foot_nb := false
	var rating := float(st.bowling.player(st.bowler).get("bowl", 0.6))
	if mode == Mode.BOWL:
		kind = _kinds(s)[kind_idx]
		var v := meter_locked if meter_locked >= 0.0 else 0.6
		var err := maxf(0.0, absf(v - Hud.METER_IDEAL) - Hud.METER_GOOD)
		target = aim + Vector3(rng.randfn(0.0, 0.04 + err * 0.6), 0.0, rng.randfn(0.0, 0.12 + err * 2.0))
		front_foot_nb = v > Hud.METER_NO_BALL   # clause 21.5: front foot over the popping crease
		if not front_foot_nb:
			var verdict := "Perfect release: right on target"
			if meter_locked < 0.0:
				verdict = "You didn't time the release: it could go anywhere"
			elif err > 0.0:
				verdict = ("Released early" if v < Hud.METER_IDEAL else "Released late") + ": it may stray from the target"
			hud.show_message("", Hud.GREEN if err == 0.0 and meter_locked >= 0.0 else Hud.AMBER, verdict, 1.4)
	else:
		var plan := AiBowler.choose(s, not st.fast_short_would_be_no_ball(), rng)
		if force_lbw:
			plan = {"kind": "Inswinger" if s == "pace" else "Off-break", "target": Vector3(rng.randf_range(-0.35, 0.1), 0.0, 3.2)}
		kind = plan["kind"]
		target = plan["target"]
		# Weaker bowlers spray it more.
		var spread := (1.0 - rating) * 1.2
		target += Vector3(rng.randfn(0.0, 0.08 * spread), 0.0, rng.randfn(0.0, 0.45 * spread))
		target.z = maxf(0.4, target.z)
		front_foot_nb = rng.randf() < 0.025
	d = Delivery.make(s, kind, target, _bowler_speed() + rng.randf_range(-3.0, 3.0), rng)
	flight = BallSim.simulate_delivery(d)
	land_t = INF
	bounce_played = false
	for smp in flight["samples"]:
		if smp[2]:
			land_t = smp[0]
			break
	fast_short = BallResolver.is_fast_short(d, flight)
	var bouncer_nb := fast_short and st.fast_short_would_be_no_ball()
	d.no_ball = front_foot_nb or bouncer_nb
	last_speed = "%d km/h %s" % [roundi(d.speed_kmh), kind]
	t = 0.0
	phase = Phase.FLIGHT
	phase_t = 0.0
	(w["marker"] as Node3D).visible = false
	var land_v = flight["landing"]
	var land: Vector3 = d.target if land_v == null else land_v
	# Batting (Easy, Normal): where it will pitch. Bowling: where your ball actually pitched, next to your target.
	if ((mode == Mode.BAT and int(menu["Difficulty"]) < 2) or mode == Mode.BOWL) and land_v != null:
		var ring: Node3D = w["pitch_ring"]
		ring.position = _vis(Vector3(land.x, 0.025, land.z))
		ring.visible = true
	hud.set_commentary("%s to %s  -  %s, %s" % [st.bowler, st.striker_card()["name"], last_speed,
		("%s, %s" % [Delivery.length_name(s, land.z), Delivery.line_name(land.x)]).to_lower()])
	if d.no_ball:
		actors.umpire_signal("no_ball", 2.0)
		hud.show_message("NO BALL", Hud.AMBER, "Front-foot no ball - free hit next" if front_foot_nb else "Fast short ball limit for the over (clause 41.6)", 1.8)
	if mode != Mode.BAT:
		var shot := AiBatter.decide(d, flight, _batter_skill(), _aggression(), rng)
		if force_lbw:
			shot = {"leave": true}
		res = BallResolver.resolve_ball(d, flight, shot, rng)


func _tick_flight(delta: float) -> void:
	t += delta
	if not bounce_played and t >= land_t:
		bounce_played = true
		sfx.play("bounce", -6.0)
	actors.follow_through(t)
	var samples: Array = flight["samples"]
	if res.is_empty():
		# You did not play a shot: the ball reaches you and you have left it.
		var reach := BallSim.state_at_z(samples, 1.3)
		if reach.is_empty() or t >= float(reach["t"]):
			res = BallResolver.resolve_ball(d, flight, {"leave": true}, rng, t)
			actors.leave_ball()
			swing_started = true
	if not res.is_empty() and not swing_started:
		var sh: Dictionary = res["shot"]
		if sh.get("leave", false):
			if t >= float(res.get("contact_t", 0.0)) - 0.35:
				actors.leave_ball()
				swing_started = true
		elif t >= float(res["contact_t"]) - ShotSystem.SWING_TIME:
			actors.start_shot(sh, float(res["contact_t"]) + float(sh.get("timing_error", 0.0)) - t)
			swing_started = true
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
	field_t += delta
	var fielded: bool = hit["kind"] == "fielded"
	if fielded:
		run.step(delta, rng)
		_place_runners()
	var et: float = hit["t"]
	var fi: int = hit["fielder"]
	if field_t <= et:
		_place_ball(BallSim.pos_at_t(hit["path"], field_t))
	elif fielded:
		var fr := actors.fielder_rig(fi)
		if not throw_started and field_t >= run.throw_release - 0.3:
			throw_started = true
			actors.fielder_throw(fi)
		if field_t < run.throw_release:
			_place_ball_vis((fr.wrist["r"] as Node3D).global_position)
			throw_from = (w["ball"] as Node3D).global_position
		elif field_t < run.t_arrive:
			var end := _vis(_end_point(run.throw_end))
			var u := (field_t - run.throw_release) / maxf(run.t_arrive - run.throw_release, 0.01)
			var p := throw_from.lerp(end, u)
			p.y += 4.0 * throw_from.distance_to(end) * 0.04 * u * (1.0 - u)
			_place_ball_vis(p)
		else:
			_place_ball(_end_point(run.throw_end))
			if not stumps_broken and field_t >= run.t_break and (run.direct_hit or not run.run_out.is_empty()):
				stumps_broken = true
				_break_wicket("stumps_striker" if run.throw_end == "S" else "stumps_bowler")
	if fielded:
		if run.finished and field_t >= maxf(et, minf(run.t_break, et + 20.0)) + 0.4:
			_finish_hit()
	elif field_t >= et + 0.5:
		_finish_hit()


func _end_point(end: String) -> Vector3:
	return Vector3(0.0, 0.85, -0.35) if end == "S" else Vector3(0.0, 0.85, Dims.PITCH_LENGTH + 0.35)


## Puts the two batters where the running model says they are.
func _place_runners() -> void:
	if not run.running and run.runs == 0 and not run.returning and is_equal_approx(float(run.pos["a"]), Running.CREASE_S):
		return
	actors.set_running(true)
	var a: Rig = actors.batter
	var b: Rig = actors.non_striker
	var pa := _vis(Vector3(0.75, 0.0, float(run.pos["a"])))
	var pb := _vis(Vector3(-0.75, 0.0, float(run.pos["b"])))
	var dir := Vector3(0, 0, 1.0 if run.heading > 0 else -1.0)
	a.position = pa
	b.position = pb
	if run.heading != 0:
		a.look_at(pa + dir, Vector3.UP)
		b.look_at(pb - dir, Vector3.UP)


func _tick_replay() -> void:
	var samples: Array = flight["samples"]
	var stz := BallSim.state_at_z(samples, 0.0)
	var t_end: float = stz.get("t", res["t"])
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


# ================================================================== input

func _unhandled_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	var code := k.keycode
	if phase == Phase.MENU:
		_menu_key(code)
		return
	if phase == Phase.TOSS:
		if code == KEY_1 or code == KEY_2:
			_begin_match(0 if code == KEY_1 else 1, 0, "bat" if code == KEY_1 else "bowl")
		return
	match code:
		KEY_ESCAPE:
			_to_menu()
			return
		KEY_K:
			_toggle_card()
			return
		KEY_H:
			hud.toggle_help()
			return
		KEY_V:
			cam_mode = (cam_mode + 1) % CAM_NAMES.size()
			hud.show_message("", Hud.WHITE, "Camera: %s   (V to change)" % CAM_NAMES[cam_mode], 1.5)
			return
		KEY_ENTER, KEY_KP_ENTER:
			if phase == Phase.BREAK:
				_start_innings()
			elif phase == Phase.MATCH_OVER:
				_to_menu()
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
		_bat_key(code)
	elif mode == Mode.BOWL:
		_bowl_key(code)


func _skip() -> void:
	match phase:
		Phase.READY:
			if mode != Mode.BOWL:
				_begin_runup()
		Phase.RESULT:
			replay_pending = false
			_after_result()
		Phase.ACTION_REPLAY:
			_end_action_replay()
		Phase.REVIEW_WINDOW:
			_start_replay(false)
		Phase.REPLAY:
			if phase_t > 1.0:
				_finish_lbw()


func _bat_key(code: int) -> void:
	match code:
		# One shot key: S plays along the ground, SHIFT + S goes over the top (D does the same). The arrows held
		# at that moment pick the direction; the footwork comes from the length of the ball.
		KEY_S:
			_user_shot("loft" if Input.is_key_pressed(KEY_SHIFT) else "ground")
		KEY_D:
			_user_shot("loft")
		KEY_A:
			_user_shot("defend")
		KEY_F:
			_user_shot("sweep")
		KEY_C:
			if phase == Phase.RUNUP or (phase == Phase.FLIGHT and res.is_empty() and t < 0.25):
				charge = true
				hud.show_message("", Hud.WHITE, "Charging down the track!", 1.0)
		KEY_E:
			if phase == Phase.IN_FIELD and run != null and not run.finished:
				run.user_call = true
				hud.set_prompt("YES! Running...      Q = stop")
		KEY_Q:
			if phase == Phase.IN_FIELD and run != null and not run.finished:
				run.send_back()
				hud.set_prompt("NO! Stay home")


func _bowl_key(code: int) -> void:
	if code >= KEY_1 and code <= KEY_6:
		kind_idx = code - KEY_1
	elif (code == KEY_Q or code == KEY_E) and phase == Phase.READY:
		kind_idx = (kind_idx + (1 if code == KEY_E else -1) + _kinds(_style()).size()) % _kinds(_style()).size()
	elif code == KEY_B and phase == Phase.READY and st.this_over.is_empty() and st.legal_balls % 6 == 0:
		# Next eligible bowler.
		var options: Array = []
		for p in st.bowling.bowlers():
			if st.can_bowl(p["name"]):
				options.append(p["name"])
		if options.size() > 1:
			var i := options.find(st.bowler)
			st.set_bowler(options[(i + 1) % options.size()])
			kind_idx = 0
			_reset_field()
			hud.set_commentary("Bowling change: %s (%s)" % [st.bowler, "fast" if _style() == "pace" else "spin"])


## You pressed a stroke key: everything about the shot is fixed now (direction held, footwork, timing).
func _user_shot(type: String) -> void:
	if phase != Phase.FLIGHT or not res.is_empty():
		return
	var dir := _aim_input()
	var foot := BallResolver.auto_foot(d, flight["landing"])
	if charge:
		foot = "advance"
	if type == "sweep":
		foot = "front"
	var at := BallSim.state_at_z(flight["samples"], BallResolver.contact_z(foot))
	if at.is_empty():
		return
	var e := t + ShotSystem.SWING_TIME - float(at["t"])
	if menu["Difficulty"] == 0:
		e *= 0.65     # Easy: more forgiving timing
	var angle := ShotSystem.angle_from_input(dir, (at["pos"] as Vector3).x)
	var shot := {"leave": false, "type": type, "foot": foot, "angle": angle, "timing_error": e,
		"skill": 0.45 + 0.45 * float(st.striker_card().get("bat", 0.7))}
	res = BallResolver.resolve_ball(d, flight, shot, rng, t)
	actors.start_shot(shot, ShotSystem.SWING_TIME)
	swing_started = true
	hud.show_timing(e)


## The arrow keys as a shot direction in the logic frame: x -1 off side, +1 leg side; y +1 straight, -1 fine.
## The arrows follow the screen, so for a left-hander (field shown mirrored) the off side is on the right.
func _aim_input() -> Vector2:
	var dir := Vector2.ZERO
	if Input.is_key_pressed(KEY_LEFT):
		dir.x -= 1.0
	if Input.is_key_pressed(KEY_RIGHT):
		dir.x += 1.0
	if Input.is_key_pressed(KEY_UP):
		dir.y += 1.0
	if Input.is_key_pressed(KEY_DOWN):
		dir.y -= 1.0
	dir.x *= mir
	return dir


## While you bat: an arrow on the ground shows where the held arrows will send the ball, and a ring shows where
## the delivery will pitch (Easy and Normal only), so you can read the length before it lands.
func _update_guides() -> void:
	var arrow: Node3D = w["aim_arrow"]
	var dir := _aim_input() if mode == Mode.BAT else Vector2.ZERO
	var aiming := phase in [Phase.READY, Phase.RUNUP, Phase.FLIGHT] and res.is_empty() and dir != Vector2.ZERO
	arrow.visible = aiming
	if aiming:
		var a := deg_to_rad(ShotSystem.angle_from_input(dir, 0.0))
		var v := _vis(Vector3(sin(a), 0.0, cos(a)))
		arrow.position = _vis(Vector3(0.0, 0.03, 1.0))
		arrow.rotation = Vector3(0.0, atan2(v.x, v.z), 0.0)
	var ring: Node3D = w["pitch_ring"]
	if ring.visible and (phase != Phase.FLIGHT or t > land_t + 0.35):
		ring.visible = false


# ================================================================== outcomes

func _begin_field() -> void:
	var ev: Dictionary = res["eval"]
	hit = Fielding.resolve(res["pos"], res["exit_vel"], field, rng)
	run = Running.new()
	run.start(hit, 0.5 if mode == Mode.BAT else _aggression(), rng)
	replay.mark_contact()
	field_t = 0.0
	throw_started = false
	phase = Phase.IN_FIELD
	phase_t = 0.0
	var fi: int = hit["fielder"]
	var kind: String = hit["kind"]
	if fi >= 0:
		var job := "field"
		if kind == "caught":
			job = "dive" if float(hit.get("catch_chance", 1.0)) < 0.55 else "catch"
		elif hit.get("dropped", false):
			job = "dive"
		actors.fielder_chase(fi, hit["point"], float(hit["t"]), job)
	else:
		var nearest := _nearest_fielder(hit["point"])
		actors.fielder_chase(nearest, hit["point"], float(hit["t"]) + 0.6, "back_up")
	if fi != 0:
		actors.fielder_chase(0, Vector3(0.0, 0.0, -0.8), 1.8, "back_up")
	if fi != field.size() - 1:
		actors.fielder_chase(field.size() - 1, Vector3(0.6, 0.0, 20.6), 1.6, "back_up")
	sfx.bat(float(ev["quality"]), res["kind"] == "edge")
	var title := String(ev["name"])
	if res["kind"] == "edge":
		title = {"outside": "Outside edge!", "inside": "Inside edge", "top": "Top edge!"}.get(String(ev["edge"]), "Edge")
	hud.show_message(title, Hud.WHITE, "%s   -   contact %d%%" % [ev["timing"], roundi(float(ev["quality"]) * 100.0)], 1.6)
	if mode == Mode.BAT and kind == "fielded":
		hud.set_prompt("E = run      Q = stay")


func _nearest_fielder(p: Vector3) -> int:
	var best := 1
	var bd := INF
	for i in range(1, field.size() - 1):
		var fp: Vector3 = field[i][1]
		var dd := Vector2(fp.x - p.x, fp.z - p.z).length()
		if dd < bd:
			bd = dd
			best = i
	return best


func _finish_hit() -> void:
	hud.set_prompt("")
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
			sub = "%s, caught at %s" % [ev["name"], fname.to_lower()]
			col = Hud.RED
		"six":
			b["runs"] = 6
			b["boundary"] = 6
			head = "SIX!"
			sub = String(ev["name"])
			col = Hud.AMBER
			actors.umpire_signal("six")
		"four":
			b["runs"] = 4
			b["boundary"] = 4
			head = "FOUR!"
			sub = String(ev["name"])
			col = Hud.AMBER
			actors.umpire_signal("four")
		_:
			var r := run.runs
			b["runs"] = r
			head = "No run" if r == 0 else ("%d run" % r if r == 1 else "%d runs" % r)
			sub = "%s, fielded at %s" % [ev["name"], fname.to_lower()]
			if hit.get("dropped", false):
				head = "DROPPED!  " + head
				col = Hud.AMBER
			if not run.run_out.is_empty():
				b["wicket"] = "Run out"
				b["out_batter"] = run.out_batter()
				var who: Dictionary = st.batters[st.striker if b["out_batter"] == "striker" else st.non_striker]
				head = "RUN OUT!"
				sub = "%s short of the %s end%s" % [who["name"], "keeper's" if run.throw_end == "S" else "bowler's",
					" - direct hit!" if run.direct_hit else ""]
				col = Hud.RED
	_complete_ball(b, head, col, sub)


func _end_delivery() -> void:
	var b := {"runs": 0, "no_ball": d.no_ball, "fast_short": fast_short}
	match String(res["kind"]):
		"bowled":
			b["wicket"] = "Bowled"
			_break_wicket("stumps_striker")
			_complete_ball(b, "PLAYED ON!" if res.get("played_on", false) else "BOWLED!", Hud.RED, "The stumps are shattered")
		"stumped":
			b["wicket"] = "Stumped"
			_break_wicket("stumps_striker")
			_complete_ball(b, "STUMPED!", Hud.RED, "Charged, missed, and the keeper did the rest")
		"pad":
			_lbw_appeal()
		_:
			var wide := not d.no_ball and BallResolver.is_wide(flight)
			b["wide"] = wide
			if wide:
				actors.umpire_signal("wide")
			var sh: Dictionary = res["shot"]
			var head := "Wide" if wide else ("Left alone" if sh.get("leave", false) else "Beaten!")
			var sub := ""
			if res.has("eval"):
				var ev: Dictionary = res["eval"]
				sub = "Played and missed: %s (%s)" % [String(ev["name"]).to_lower(), String(ev["timing"]).to_lower()]
			_complete_ball(b, head, Hud.WHITE, sub)


func _break_wicket(key: String) -> void:
	sfx.play("stumps")
	var s: Node3D = w[key]
	s.rotation.x = -0.3 if key == "stumps_striker" else 0.3
	for i in 2:
		var bail: Node3D = s.get_node("Bail%d" % i)
		var tw := create_tween()
		tw.tween_property(bail, "position", bail.position + Vector3(rng.randf_range(-0.8, 0.8), 0.4, -0.9 if key == "stumps_striker" else 0.9), 0.25)
		tw.tween_property(bail, "position:y", 0.02, 0.25)
		bail.rotation = Vector3(rng.randf() * 3.0, rng.randf() * 3.0, 0.0)


func _lbw_appeal() -> void:
	on_field_out = bool(res["umpire_out"])
	var protected := st.free_hit_now or d.no_ball
	if protected:
		on_field_out = false
	hud.show_message("HOWZAT!", Hud.AMBER, "Umpire: %s" % ("OUT" if on_field_out else "not out"), 3.0)
	sfx.play("ooh", -2.0)
	if on_field_out:
		actors.umpire_signal("out", 3.0)
	reviewing_side = "batting" if on_field_out else "fielding"
	var user_side := ""
	if mode == Mode.BAT:
		user_side = "batting"
	elif mode == Mode.BOWL:
		user_side = "fielding"
	if not protected and int(st.reviews[reviewing_side]) > 0:
		if reviewing_side == user_side:
			phase = Phase.REVIEW_WINDOW
			phase_t = 0.0
			hud.set_prompt("R = review (%d left)      SPACE = accept" % st.reviews[reviewing_side])
			return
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
		st.use_review(reviewing_side, lbw_review["status"])
	else:
		lbw_review = {"out": on_field_out, "status": "", "reason": ""}
	actors.show_foreground(false)
	_draw_tracking()


func _finish_lbw() -> void:
	var out: bool = lbw_review["out"]
	var b := {"runs": 0, "no_ball": d.no_ball, "fast_short": fast_short}
	if out:
		b["wicket"] = "LBW"
	hud.hide_drs()
	_clear_tracking()
	actors.show_foreground(true)
	var sub := ""
	if replay_reviewed:
		sub = "Review %s: %s" % [String(lbw_review["status"]).to_lower(), lbw_review["reason"]]
	_complete_ball(b, "OUT! LBW" if out else "NOT OUT", Hud.RED if out else Hud.GREEN, sub)


func _complete_ball(b: Dictionary, head: String, col: Color, sub: String) -> void:
	var batter_name: String = st.striker_card()["name"]
	var before_runs: int = st.striker_card()["runs"]
	var ckind := _commentary_kind(b, head)
	var note := st.record(b)
	_crowd_reacts(b, head, note)
	var ctx := {"b": batter_name, "w": st.bowler if st.bowler != "" else st.last_over_bowler, "r": b.get("runs", 0),
		"s": String(res.get("eval", {}).get("name", "shot")).to_lower(),
		"f": (String(field[int(hit["fielder"])][0]).to_lower() if not hit.is_empty() and int(hit["fielder"]) >= 0 else "the fielder")}
	var said := Commentary.line(ckind if note == "" else "not_out", ctx, rng)
	if hit.get("dropped", false) and ckind != "caught":
		said = Commentary.line("dropped", ctx, rng) + "  " + said
	var more := Commentary.extra(st, before_runs, batter_name)
	hud.set_commentary(said + ("   " + more if more != "" else ""))
	if note != "":
		head = "NOT OUT"
		sub = note
		col = Hud.AMBER
	elif String(b.get("wicket", "")) != "":
		actors.celebrate()
		if b["wicket"] != "Run out":
			actors.umpire_signal("out")
			sub += "   (%s)" % batter_name
	hud.show_message(head, col, sub, RESULT_TIME + 0.3)
	if autoplay:
		print("%d.%s %-26s %-18s %s -> %s %s" % [game.innings.size(), st.overs_text(), last_speed, head, sub, st.batting.short, st.score_text()])
	# TV shows a slow-motion replay of every boundary and wicket. An LBW already had the ball-tracking replay,
	# and a wicket voided by a no-ball (note != "") isn't one.
	var wicket := String(b.get("wicket", ""))
	var boundary := int(b.get("boundary", 0))
	replay_pending = false
	if _replays_on() and (boundary > 0 or (wicket != "" and wicket != "LBW" and note == "")):
		replay_pending = true
		replay_big = boundary == 6
		replay_kind = "boundary" if boundary > 0 else ("bowled" if wicket == "Bowled" and not res.get("played_on", false) else "wicket")
	phase = Phase.RESULT
	phase_t = 0.0


func _replays_on() -> bool:
	return int(menu["Replays"]) == 0 and Actors.realistic


## Slow-motion replay of the last ball from other angles: the bodies, ball, bats, stumps and bails are played
## back from the recording; the rigs and Actors are frozen so they don't pose over it.
func _begin_action_replay() -> void:
	replay_pending = false
	if not replay.begin():
		_after_result()
		return
	phase = Phase.ACTION_REPLAY
	phase_t = 0.0
	replay_stage = 0
	replay_end_ball = replay.frames[replay.frames.size() - 1].ball
	if autoplay:
		print("  replay (%s) from frame %d, %.1f s of play at %.1fx" % [replay_kind, Engine.get_frames_drawn(), replay.end_t - replay.start_t, Replay.SPEED])
	for r in Replay._players(actors):
		(r as Rig).set_process(false)
	trail_points.clear()
	hud.show_message("")
	hud.show_replay_tag(true)
	hud.set_commentary("")


func _tick_action_replay(delta: float) -> void:
	if replay.tick(delta, actors, w):
		_end_action_replay()


func _end_action_replay() -> void:
	replay.playing = false
	for r in Replay._players(actors):
		(r as Rig).set_process(true)
	hud.show_replay_tag(false)
	trail_points.clear()
	replay_pending = false
	_after_result()


func _commentary_kind(b: Dictionary, head: String) -> String:
	match String(b.get("wicket", "")):
		"Caught":
			return "caught_behind" if int(hit.get("fielder", -1)) == 0 else "caught"
		"Bowled":
			return "played_on" if res.get("played_on", false) else "bowled"
		"LBW":
			return "lbw"
		"Run out":
			return "run_out"
		"Stumped":
			return "stumped"
	if int(b.get("boundary", 0)) == 6:
		return "six"
	if int(b.get("boundary", 0)) == 4:
		return "four"
	if b.get("wide", false):
		return "wide"
	var r: int = b.get("runs", 0)
	if r == 1:
		return "single"
	if r >= 2:
		return "twos"
	if head == "Beaten!":
		return "beaten"
	if head == "Left alone":
		return "leave"
	if head == "NOT OUT":
		return "not_out"
	return "dot"


## The crowd jumps up on big moments and settles back down.
func _crowd_excite(level: float) -> void:
	var m := WorldBuilder.crowd_material
	if m == null:
		return
	m.set_shader_parameter("excite", level)
	var tw := create_tween()
	tw.tween_interval(1.2)
	tw.tween_method(func(v: float): m.set_shader_parameter("excite", v), level, 0.0, 2.0)


func _crowd_reacts(b: Dictionary, head: String, note: String) -> void:
	if String(b.get("wicket", "")) != "" and note == "":
		sfx.play("roar", 0.0)
		sfx.play("applause", -6.0)
		_crowd_excite(0.9)
	elif int(b.get("boundary", 0)) == 6:
		sfx.play("roar", 0.0)
		sfx.play("applause", -4.0)
		_crowd_excite(1.0)
	elif int(b.get("boundary", 0)) == 4:
		sfx.play("roar", -5.0)
		sfx.play("applause", -6.0)
		_crowd_excite(0.6)
	elif head == "Beaten!" or head.begins_with("DROPPED"):
		sfx.play("ooh", -3.0)


func _after_result() -> void:
	if not st.is_over():
		_to_ready()
		return
	if game.next_innings():
		phase = Phase.BREAK
		phase_t = 0.0
		hud.set_in_play(false)
		var prev: MatchState = game.innings[game.innings.size() - 2]
		var nxt: MatchState = game.current()
		var page := game.innings.size() - 2
		if nxt.super_over and nxt.target < 0:
			hud.show_card(_card_text(page) + "

   SCORES LEVEL: a Super Over decides it. %s bat first (6 balls, 2 wickets).   ENTER" % nxt.batting.name)
			hud.show_message("MATCH TIED!", Hud.AMBER, "Super Over%s" % ("" if game.super_overs == 1 else " number %d" % game.super_overs), 600.0)
		elif nxt.super_over:
			hud.show_card(_card_text(page) + "

   %s need %d from their Super Over.   ENTER" % [nxt.batting.name, nxt.target])
			hud.show_message("Super Over", Hud.AMBER, "%s %s" % [prev.batting.name, prev.score_text()], 600.0)
		else:
			hud.show_card(_card_text(page) + "

   %s need %d to win from %d overs.   ENTER to start the chase." % [
				nxt.batting.name, nxt.target, game.format.overs])
			hud.show_message("Innings break", Hud.AMBER, "%s %s (%s ov)" % [prev.batting.name, prev.score_text(), prev.overs_text()], 600.0)
	else:
		phase = Phase.MATCH_OVER
		phase_t = 0.0
		hud.set_in_play(false)
		if autoplay:
			print("RESULT: ", game.result_text)
		card_page = game.innings.size() - 1
		hud.show_card(_card_text(card_page) + "

   K = other innings      ENTER = main menu")
		hud.show_message(game.result_text, Hud.AMBER, "", 600.0)


# ================================================================== scorecard

func _toggle_card() -> void:
	if phase == Phase.BREAK or phase == Phase.MATCH_OVER:
		card_page = (card_page + 1) % game.innings.size() if card_page >= 0 else 0
		hud.show_card(_card_text(card_page) + "\n\n   K = other innings      ENTER = %s" % ("start the chase" if phase == Phase.BREAK else "main menu"))
		return
	if game == null:
		return
	if card_page >= 0:
		card_page = -1
		hud.hide_card()
	else:
		card_page = game.innings.size() - 1
		hud.show_card(_card_text(card_page) + "\n\n   K = close")


func _card_text(i: int) -> String:
	var s: MatchState = game.innings[i]
	var lines: Array[String] = []
	lines.append("%s   %s   %s (%s ov)%s" % ["SUPER OVER" if s.super_over else "INNINGS %d" % (i + 1), s.batting.name.to_upper(), s.score_text(), s.overs_text(),
		"   target %d" % s.target if s.target > 0 else ""])
	lines.append("")
	lines.append("%-18s %-26s %4s %4s %3s %3s %6s" % ["BATTER", "", "R", "B", "4s", "6s", "SR"])
	lines.append_array(s.batting_card_lines())
	lines.append("Extras %d  (wd %d, nb %d)      Total %s" % [s.extras, s.extras_detail["wd"], s.extras_detail["nb"], s.score_text()])
	if not s.fow.is_empty():
		lines.append("Fall of wickets: " + ", ".join(s.fow))
	lines.append("")
	lines.append("%-18s %5s %3s %4s %3s %6s" % ["BOWLER", "O", "M", "R", "W", "ECON"])
	lines.append_array(s.bowling_card_lines())
	return "\n".join(lines)


func _update_big_screen() -> void:
	var label: Label3D = w["screen"]
	var txt := "%s  %s\n(%s ov)" % [st.batting.short, st.score_text(), st.overs_text()]
	if st.target > 0:
		txt += "\nNEED %d OFF %d" % [maxi(0, st.runs_needed()), st.balls_left()]
	label.text = txt


# ================================================================== visuals

## Places the ball at a point in game-logic space (mirrored on screen for a left-hander).
func _place_ball(p: Vector3) -> void:
	_place_ball_vis(_vis(p))


func _place_ball_vis(p: Vector3) -> void:
	var ball: Node3D = w["ball"]
	ball.visible = true
	ball.global_position = p


func _vis(p: Vector3) -> Vector3:
	return Vector3(p.x * mir, p.y, p.z)


func _clear_tracking() -> void:
	for c in (w["tracking"] as Node3D).get_children():
		c.queue_free()


## Ball-tracking graphic: the real path (red) up to impact, the projected path (blue) on to the stumps.
func _draw_tracking() -> void:
	_clear_tracking()
	var root: Node3D = w["tracking"]
	var samples: Array = flight["samples"]
	var t_imp: float = res["t"]
	var stz := BallSim.state_at_z(samples, 0.0)
	var t_end: float = stz.get("t", t_imp)
	var real_m := WorldBuilder.mat(Color(0.95, 0.25, 0.2, 0.9))
	var proj_m := WorldBuilder.mat(Color(0.2, 0.75, 1.0, 0.6))
	var tt := 0.0
	while tt <= t_end:
		WorldBuilder.sphere(Dims.BALL_RADIUS, real_m if tt <= t_imp else proj_m, _vis(BallSim.pos_at_t(samples, tt)), root)
		tt += 0.01
	WorldBuilder.box(Vector3(Dims.WICKET_HALF_WIDTH * 2.0, 0.003, Dims.PITCH_LENGTH), WorldBuilder.mat(Color(0.3, 0.9, 0.4, 0.22)),
		Vector3(0.0, 0.021, Dims.PITCH_CENTRE.z), root)
	var a: Dictionary = res["lbw"]
	var track: Dictionary = res["track"]
	if track["landing"] != null:
		var lp: Vector3 = track["landing"]
		WorldBuilder.cylinder(0.09, 0.004, WorldBuilder.mat(Color(1.0, 1.0, 1.0, 0.85)), _vis(Vector3(lp.x, 0.024, lp.z)), root)
	var ip: Vector3 = track["impact"]
	WorldBuilder.sphere(0.06, WorldBuilder.mat(Color(1.0, 0.85, 0.2, 0.8)), _vis(ip), root)
	var wc: String = a["wicket"]
	var wcol := Color(0.3, 0.95, 0.4, 0.35) if wc == LbwEngine.HITTING else (Color(1.0, 0.7, 0.2, 0.35) if wc == LbwEngine.UMPIRES_CALL else Color(0.95, 0.3, 0.3, 0.35))
	WorldBuilder.box(Vector3(Dims.WICKET_HALF_WIDTH * 2.0, Dims.WICKET_TOP, 0.04), WorldBuilder.mat(wcol), Vector3(0.0, Dims.WICKET_TOP / 2.0, 0.0), root)


func _update_trail() -> void:
	var im: ImmediateMesh = (w["trail"] as MeshInstance3D).mesh
	im.clear_surfaces()
	if phase == Phase.FLIGHT or phase == Phase.ACTION_REPLAY or (phase == Phase.IN_FIELD and field_t <= float(hit.get("t", 0.0))):
		trail_points.append((w["ball"] as Node3D).position)
		if trail_points.size() > 24:
			trail_points.remove_at(0)
	elif phase == Phase.READY or phase == Phase.RUNUP:
		trail_points.clear()
	if trail_points.size() >= 2:
		im.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
		for p in trail_points:
			im.surface_add_vertex(p)
		im.surface_end()


func _update_camera(delta: float) -> void:
	var cam: Camera3D = w["camera"]
	# Game view: high and close behind the bowler's end, looking down the pitch so the batter, keeper and slips
	# fill the middle of the screen and the bowler runs in from the bottom.
	var want_pos := GAME_CAM_POS
	var want_look := GAME_CAM_LOOK
	var fov := GAME_CAM_FOV
	var follow_ball := phase == Phase.IN_FIELD or (phase == Phase.RESULT and not hit.is_empty())
	if phase == Phase.MENU or phase == Phase.TOSS or phase == Phase.BREAK or phase == Phase.MATCH_OVER:
		var a := Time.get_ticks_msec() / 1000.0 * 0.06
		want_pos = Dims.PITCH_CENTRE + Vector3(sin(a) * 58.0, 22.0, cos(a) * 58.0)
		want_look = Dims.PITCH_CENTRE + Vector3(0, 1.0, 0)
		fov = 42.0
	elif follow_ball:
		# A camera in the stand behind the bowler pans with the ball and zooms so about CHASE_VIEW metres of the
		# field stay in frame: the ball and the fielders chasing it stay big at any distance.
		var bp: Vector3 = (w["ball"] as Node3D).position
		want_pos = Vector3(bp.x * 0.35, CHASE_CAM_HEIGHT, CHASE_CAM_Z)
		want_look = Vector3(bp.x, minf(bp.y, 6.0) * 0.5, bp.z)
		fov = clampf(rad_to_deg(2.0 * atan(CHASE_VIEW * 0.5 / maxf(want_pos.distance_to(want_look), 1.0))), 8.0, 42.0)
	elif phase == Phase.ACTION_REPLAY:
		# A low fixed camera that watches the ball and zooms to keep it framed. Bowled: behind the stumps.
		# Boundaries: low at square leg for the stroke, then a cut to the rope as the ball arrives.
		var bp: Vector3 = (w["ball"] as Node3D).position
		var stage := 0
		if replay_kind == "boundary" and replay.replay_time() > replay.contact_in_play() + 0.6:
			stage = 1
		if replay_kind == "bowled":
			want_pos = Vector3(0.25, 0.42, -2.6)
		elif stage == 1:
			var out := Vector3(replay_end_ball.x - Dims.PITCH_CENTRE.x, 0.0, replay_end_ball.z - Dims.PITCH_CENTRE.z)
			out = out.normalized() if out.length() > 1.0 else Vector3(0.0, 0.0, -1.0)
			# Inside the rope, off to one side: the boards and sightscreens stand just behind it.
			want_pos = Dims.PITCH_CENTRE + out * (Dims.BOUNDARY_RADIUS - 10.0) + Vector3(-out.z, 0.0, out.x) * 7.0 \
				+ Vector3(0.0, 1.8 if replay_big else 1.2, 0.0)
		else:
			want_pos = _vis(Vector3(13.0, 1.3, 3.0))
		want_look = Vector3(bp.x, maxf(bp.y, 0.35), bp.z)
		fov = clampf(rad_to_deg(2.0 * atan(5.0 / maxf(want_pos.distance_to(bp), 1.0))), 16.0, 50.0)
		if stage != replay_stage:
			replay_stage = stage
			cam_pos = want_pos
			cam_look = want_look
			cam.fov = fov
	elif phase == Phase.REPLAY:
		want_pos = _vis(Vector3(0.7, 2.1, 14.0))
		want_look = Vector3(0.0, 0.4, 1.2)
		fov = 30.0
	elif cam_mode == 1:
		# Batter's eye: at the striker's eye line, just in front of him, looking down the pitch at the bowler.
		want_pos = _vis(Vector3(-0.32, 1.62, 1.3))
		want_look = _vis(Vector3(-0.15, 1.25, 20.0))
		fov = 40.0
	elif cam_mode == 2:
		want_pos = Vector3(0.0, 0.32, -0.25)
		want_look = Vector3(0.0, 0.75, 20.0)
		fov = 48.0
	elif cam_mode == 3:
		want_pos = _vis(Vector3(-34.0, 3.5, 8.0))
		want_look = Vector3(0.0, 0.8, 9.0)
		fov = 34.0
	var k := 1.0 - exp(-4.5 * delta)
	if cam_mode != 0 and phase in [Phase.READY, Phase.RUNUP, Phase.FLIGHT]:
		k = 1.0 - exp(-12.0 * delta)
	if phase == Phase.ACTION_REPLAY:
		k = 1.0 - exp(-9.0 * delta)
	cam_pos = cam_pos.lerp(want_pos, k)
	cam_look = cam_look.lerp(want_look, k)
	cam.fov = lerpf(cam.fov, fov, k)
	cam.look_at_from_position(cam_pos, cam_look)
