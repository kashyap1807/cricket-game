extends SceneTree
## Plays a whole quick match through the real game with key presses: bats the first innings with timed
## strokes and run calls, then bowls the second innings with the run-up meter.
## godot --headless --path . --fixed-fps 60 -s res://tests/play_smoke.gd

var game
var frames := 0
var started := false
var pressed_this_ball := false
var called_run := false
var ball_no := 0
var shots := ["ground", "loft", "defend", "ground", "ground"]
var dirs := [KEY_LEFT, KEY_RIGHT, KEY_UP, 0, KEY_RIGHT]
var errors := 0


func _initialize() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)


func key(code: int, down: bool = true) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = down
	Input.parse_input_event(e)
	if down:
		var up := InputEventKey.new()
		up.keycode = code
		up.physical_keycode = code
		up.pressed = false
		if code not in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN]:
			Input.parse_input_event(up)


func _process(_delta: float) -> bool:
	frames += 1
	if not started:
		started = true
		game.start_quick_match(true)
		return false
	var P = game.Phase
	if game.phase == P.READY:
		pressed_this_ball = false
		called_run = false
		for k in [KEY_LEFT, KEY_RIGHT, KEY_UP]:
			var e := InputEventKey.new()
			e.keycode = k
			e.physical_keycode = k
			e.pressed = false
			Input.parse_input_event(e)
	if game.phase == P.BREAK and game.phase_t > 0.5:
		print("FIRST INNINGS: ", game.game.innings[0].batting.short, " ", game.game.innings[0].score_text(), " (", game.game.innings[0].overs_text(), ")")
		key(KEY_ENTER)
		return false
	if game.phase == P.MATCH_OVER:
		var s2 = game.game.innings[1]
		print("SECOND INNINGS: ", s2.batting.short, " ", s2.score_text(), " (", s2.overs_text(), ")")
		print("RESULT: ", game.game.result_text)
		print("bowling card lines: ", s2.bowling_card_lines().size())
		for l in s2.batting_card_lines():
			print("   ", l)
		return true
	if game.mode == game.Mode.BAT:
		if game.phase == P.FLIGHT and not pressed_this_ball:
			var foot := BallResolver.auto_foot(game.d, game.flight["landing"])
			var at := BallSim.state_at_z(game.flight["samples"], BallResolver.contact_z(foot))
			if not at.is_empty() and game.t >= float(at["t"]) - ShotSystem.SWING_TIME - 0.008:
				pressed_this_ball = true
				var dk: int = dirs[ball_no % dirs.size()]
				if dk != 0:
					key(dk)
				key({"ground": KEY_S, "loft": KEY_D, "defend": KEY_A}[shots[ball_no % shots.size()]])
				ball_no += 1
		if game.phase == P.IN_FIELD and not called_run and game.run != null and game.field_t > 0.3:
			called_run = true
			if ball_no % 4 == 0:
				key(KEY_E)
	elif game.mode == game.Mode.BOWL:
		if game.phase == P.READY and game.phase_t > 0.9:
			game.kind_idx = ball_no % 6
			key(KEY_SPACE)
		elif game.phase == P.RUNUP and game.meter_locked < 0.0 and game.meter_value >= 0.85:
			key(KEY_SPACE)
			ball_no += 1
		elif game.phase == P.REVIEW_WINDOW:
			key(KEY_R)
	if frames > 60 * 1500:
		print("TIMEOUT in phase ", game.phase)
		return true
	return false
