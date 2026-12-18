extends SceneTree
## Drives the real game with key presses: bats 2 overs (timed strokes), then bowls 2 overs with the meter.
## godot --headless --path . --fixed-fps 60 -s res://tests/play_smoke.gd

var game
var frames := 0
var pressed_this_ball := false
var bowl_started := false
var shots := ["ground", "loft", "defend", "ground"]
var dirs := [KEY_LEFT, KEY_RIGHT, KEY_UP, 0]
var ball_no := 0
var bat_summary := ""


func _initialize() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)


func key(code: int, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = down
	Input.parse_input_event(e)


func _process(_delta: float) -> bool:
	frames += 1
	var P = game.Phase
	if game.phase == P.READY:
		pressed_this_ball = false
		for k in [KEY_LEFT, KEY_RIGHT, KEY_UP]:
			key(k, false)
	if game.mode == game.Mode.BAT:
		if game.phase == P.FLIGHT and not pressed_this_ball:
			var foot := BallResolver.auto_foot(game.d, game.flight["landing"])
			var at := BallSim.state_at_z(game.flight["samples"], BallResolver.contact_z(foot))
			if not at.is_empty() and game.t >= float(at["t"]) - ShotSystem.SWING_TIME - 0.008:
				pressed_this_ball = true
				var dk: int = dirs[ball_no % dirs.size()]
				if dk != 0:
					key(dk, true)
				var sk: int = {"ground": KEY_S, "loft": KEY_D, "defend": KEY_A}[shots[ball_no % shots.size()]]
				key(sk, true)
				key(sk, false)
				ball_no += 1
		if game.ms.legal_balls >= 12 or game.phase == P.INNINGS_OVER:
			bat_summary = "BATTING: %s in %s overs, %d balls faced" % [game.ms.score_text(), game.ms.overs_text(), ball_no]
			print(bat_summary)
			key(KEY_TAB, true)
			key(KEY_TAB, false)
	elif game.mode == game.Mode.BOWL:
		if game.phase == P.READY and game.phase_t > 0.9:
			game.kind_idx = ball_no % 6
			key(KEY_SPACE, true)
			key(KEY_SPACE, false)
		elif game.phase == P.RUNUP and game.meter_locked < 0.0 and game.meter_value >= 0.85:
			key(KEY_SPACE, true)
			key(KEY_SPACE, false)
			ball_no += 1
		elif game.phase == P.REVIEW_WINDOW:
			key(KEY_R, true)
			key(KEY_R, false)
		if game.ms.legal_balls >= 12 or game.phase == P.INNINGS_OVER:
			print("BOWLING: they made %s in %s overs, reviews left (field) %d" % [game.ms.score_text(), game.ms.overs_text(), game.ms.reviews["fielding"]])
			return true
	if frames > 60 * 400:
		print("TIMEOUT in phase ", game.phase)
		return true
	return false
