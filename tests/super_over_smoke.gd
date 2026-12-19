extends SceneTree
## Forces a tied match in the real game and lets the computer play the Super Over(s) to a result.
## godot --headless --path . --fixed-fps 60 -s res://tests/super_over_smoke.gd

var game
var frames := 0
var tied := false


func _initialize() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)


func _process(_delta: float) -> bool:
	frames += 1
	if frames == 2:
		game.menu["Mode"] = 1
		game._start_match()
		return false
	if not tied and frames > 5 and game.phase == game.Phase.READY:
		# Fast-forward: first innings 40, chasing side level on 40 with the last ball bowled.
		tied = true
		var first = game.game.innings[0]
		first.runs = 40
		first.legal_balls = first.format.overs * 6
		game.game.next_innings()
		game._start_innings()
		var second = game.game.current()
		second.runs = 40
		second.legal_balls = second.format.overs * 6
		game._after_result()
		print("after the tie: phase=", game.phase, " next innings super over=", game.game.current().super_over,
			" batting=", game.game.current().batting.name)
		return false
	if game.phase == game.Phase.MATCH_OVER:
		for s in game.game.innings.slice(2):
			print("  ", "SUPER OVER" if s.super_over else "", " ", s.batting.short, " ", s.score_text(), " (", s.overs_text(), ")")
		print("RESULT: ", game.game.result_text)
		return true
	if frames > 60 * 900:
		print("TIMEOUT phase ", game.phase)
		return true
	return false
