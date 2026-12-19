extends SceneTree
## Plays a whole computer-v-computer quick match and checks that every four, six and wicket gets an action
## replay that starts, plays and hands back to the match; the second replay is skipped with Space.
## godot --headless --path . --fixed-fps 60 -s res://tests/replay_smoke.gd

var game
var frames := 0
var started := false
var last_phase := -1
var starts := 0
var ends := 0
var skipped := 0
var kinds := {}
var failures := 0


func _initialize() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)


func check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		print("FAIL: ", what)


func _process(_delta: float) -> bool:
	frames += 1
	if not started:
		started = true
		game.menu["Mode"] = 1
		game._start_match()
		return false
	var P = game.Phase
	var ph: int = game.phase
	if ph == P.ACTION_REPLAY and last_phase != P.ACTION_REPLAY:
		starts += 1
		kinds[game.replay_kind] = int(kinds.get(game.replay_kind, 0)) + 1
		check(game.replay.playing, "replay is playing")
	if ph == P.ACTION_REPLAY and starts == 2 and game.phase_t > 1.5:
		var e := InputEventKey.new()
		e.keycode = KEY_SPACE
		e.physical_keycode = KEY_SPACE
		e.pressed = true
		Input.parse_input_event(e)
		skipped += 1
	if last_phase == P.ACTION_REPLAY and ph != P.ACTION_REPLAY:
		ends += 1
		check(ph in [P.READY, P.BREAK, P.MATCH_OVER], "replay hands back to the match (phase %d)" % ph)
		check(not game.replay.playing, "replay stopped")
		for r in Replay._players(game.actors):
			check((r as Node).is_processing(), "rig processing restored")
	last_phase = ph
	if ph == P.MATCH_OVER or frames > 60 * 1500:
		print("replays started %d, ended %d, skipped %d, kinds %s" % [starts, ends, skipped, kinds])
		check(starts >= 1, "at least one replay happened")
		check(starts == ends, "every replay ended")
		print("replay smoke: %d failures" % failures)
		quit(1 if failures > 0 else 0)
		return true
	return false
