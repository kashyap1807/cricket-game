extends SceneTree
## Headless tests: godot --headless --path . -s res://tests/run_tests.gd

var failures := 0
var checks := 0


func _init() -> void:
	test_lbw_rules()
	test_review_categories()
	test_delivery_accuracy()
	test_fielding_restrictions()
	test_shot_variety()
	test_match_rules()
	test_leg_side_yorkers()
	test_ai_balance()
	print("\n%d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func check(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		failures += 1
		print("  FAIL: ", what)


func track(landing, impact: Vector3, at_stumps, genuine := true) -> Dictionary:
	return {"landing": landing, "impact": impact, "at_stumps": at_stumps, "genuine_shot": genuine,
		"no_ball": false, "off_sign": -1.0}


func test_lbw_rules() -> void:
	print("LBW law (Law 36)")
	var a := LbwEngine.analyse(track(Vector3(0.0, 0.036, 6.0), Vector3(0.02, 0.4, 1.5), Vector3(0.0, 0.3, 0.0)))
	check(LbwEngine.law_out(a), "in line, hitting -> out")
	a = LbwEngine.analyse(track(Vector3(0.2, 0.036, 6.0), Vector3(0.05, 0.4, 1.5), Vector3(0.0, 0.3, 0.0)))
	check(a["landing"] == LbwEngine.OUTSIDE_LEG, "x=+0.2 is outside leg for a right-hander")
	check(not LbwEngine.law_out(a), "pitched outside leg -> not out")
	a = LbwEngine.analyse(track(Vector3(-0.3, 0.036, 6.0), Vector3(-0.3, 0.4, 1.5), Vector3(-0.05, 0.3, 0.0), false))
	check(LbwEngine.law_out(a), "no shot, struck outside off, hitting -> out")
	a = LbwEngine.analyse(track(Vector3(-0.3, 0.036, 6.0), Vector3(-0.3, 0.4, 1.5), Vector3(-0.05, 0.3, 0.0), true))
	check(not LbwEngine.law_out(a), "genuine shot, struck outside off -> not out")
	a = LbwEngine.analyse(track(null, Vector3(0.0, 0.2, 1.4), Vector3(0.0, 0.1, 0.0)))
	check(a["landing"] == LbwEngine.FULL_TOSS and LbwEngine.law_out(a), "full toss on the toe, in line, hitting -> out")
	a = LbwEngine.analyse(track(Vector3(0.0, 0.036, 6.0), Vector3(0.0, 0.4, 1.5), Vector3(0.0, 0.9, 0.0)))
	check(a["wicket"] == LbwEngine.MISSING, "over the top -> missing")


func test_review_categories() -> void:
	print("DRS protocol (Appendix D 3.4 / 3.6)")
	var a := LbwEngine.analyse(track(Vector3(0.0, 0.036, 6.0), Vector3(0.0, 0.4, 1.5), Vector3(0.0, 0.3, 0.0)))
	var r := LbwEngine.review(a, false)
	check(r["out"] and r["status"] == LbwEngine.STATUS_SUCCESSFUL, "not out overturned when clearly hitting")
	a = LbwEngine.analyse(track(Vector3(0.0, 0.036, 6.0), Vector3(-0.13, 0.4, 1.5), Vector3(0.0, 0.3, 0.0)))
	r = LbwEngine.review(a, false)
	check(not r["out"] and r["status"] == LbwEngine.STATUS_UMPIRES_CALL, "impact umpire's call keeps not out, review retained")
	a = LbwEngine.analyse(track(Vector3(0.0, 0.036, 6.0), Vector3(0.0, 0.4, 1.5), Vector3(0.14, 0.3, 0.0)))
	r = LbwEngine.review(a, true)
	check(r["out"] and r["status"] == LbwEngine.STATUS_UMPIRES_CALL, "clipping leg stump keeps out as umpire's call")
	r = LbwEngine.review(a, false)
	check(not r["out"] and r["status"] == LbwEngine.STATUS_UMPIRES_CALL, "clipping leg stump keeps not out as umpire's call")
	a = LbwEngine.analyse(track(Vector3(0.0, 0.036, 8.0), Vector3(0.0, 0.4, 3.1), Vector3(0.0, 0.3, 0.0)))
	r = LbwEngine.review(a, false)
	check(not r["out"], "impact 3.1 m from the stumps: not out stands")
	a = LbwEngine.analyse(track(Vector3(0.0, 0.036, 2.9), Vector3(0.0, 0.3, 2.6), Vector3(0.0, 0.3, 0.0)))
	r = LbwEngine.review(a, false)
	check(not r["out"], "2.6 m away and 30 cm after pitching: not out stands")
	a = LbwEngine.analyse(track(Vector3(0.25, 0.036, 2.0), Vector3(0.05, 0.3, 1.5), Vector3(0.0, 0.3, 0.0)))
	r = LbwEngine.review(a, true)
	check(not r["out"] and r["status"] == LbwEngine.STATUS_SUCCESSFUL, "out overturned: pitched outside leg")
	var ms := MatchState.new(3)
	ms.use_review("batting", LbwEngine.STATUS_UMPIRES_CALL)
	check(ms.reviews["batting"] == 2, "umpire's call does not cost a review")
	ms.use_review("batting", LbwEngine.STATUS_UNSUCCESSFUL)
	check(ms.reviews["batting"] == 1, "unsuccessful review is lost")


func test_delivery_accuracy() -> void:
	print("Ball physics and aiming")
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var worst := 0.0
	for style in ["pace", "spin"]:
		var kinds: Array[String] = Delivery.PACE_TYPES if style == "pace" else Delivery.SPIN_TYPES
		for k in kinds:
			for z in [0.8, 3.0, 6.0, 9.0]:
				var d := Delivery.make(style, k, Vector3(-0.1, 0.0, z), 139.0 if style == "pace" else 86.0, rng)
				var f := BallSim.simulate_delivery(d)
				var land: Vector3 = f["landing"]
				worst = maxf(worst, Vector2(land.x - d.target.x, land.z - d.target.z).length())
	check(worst < 0.03, "every variation pitches within 3 cm of its target (worst %.3f m)" % worst)
	var fast := Delivery.make("pace", "Seam up", Vector3(0.0, 0.0, 6.0), 140.0, rng)
	var arrive := BallSim.state_at_z(BallSim.simulate_delivery(fast)["samples"], 0.0)
	check(arrive["t"] > 0.45 and arrive["t"] < 0.6, "140 km/h reaches the batter in ~0.5 s (%.3f s)" % arrive["t"])
	var straight := Delivery.make("pace", "Seam up", Vector3(-0.05, 0.0, 6.0), 135.0, rng)
	straight.seam = 0.0
	straight.solve_release()
	var outswing := Delivery.make("pace", "Outswinger", Vector3(-0.05, 0.0, 6.0), 135.0, rng)
	var s1: Vector3 = BallSim.state_at_z(BallSim.simulate_delivery(straight)["samples"], 0.0)["pos"]
	var s2: Vector3 = BallSim.state_at_z(BallSim.simulate_delivery(outswing)["samples"], 0.0)["pos"]
	check(s1.x - s2.x > 0.08, "outswinger finishes further to the off side than a straight one (%.2f m)" % (s1.x - s2.x))
	var offb := Delivery.make("spin", "Off-break", Vector3(-0.3, 0.0, 4.5), 86.0, rng)
	var s3: Vector3 = BallSim.state_at_z(BallSim.simulate_delivery(offb)["samples"], 0.0)["pos"]
	check(s3.x > -0.2, "off-break turns back in towards the stumps (x at stumps %.2f)" % s3.x)


func test_fielding_restrictions() -> void:
	print("Fielding restrictions (clause 28.7)")
	for style in ["pace", "spin"]:
		var pp := Fielding.field_for(style, true)
		var later := Fielding.field_for(style, false)
		check(pp.size() == 11 and later.size() == 11, "%s: 11 fielders" % style)
		check(Fielding.count_outside_circle(pp) <= 2, "%s powerplay: at most 2 outside the circle (%d)" % [style, Fielding.count_outside_circle(pp)])
		check(Fielding.count_outside_circle(later) <= 5, "%s after powerplay: at most 5 outside (%d)" % [style, Fielding.count_outside_circle(later)])
		for f in later:
			check(Dims.dist_from_centre(f[1]) < Dims.BOUNDARY_RADIUS, "%s inside the boundary" % f[0])


func test_shot_variety() -> void:
	print("Shot variety")
	var names := {}
	for type in ShotSystem.TYPES:
		for foot in ["front", "back", "advance"]:
			for a in range(-180, 181, 10):
				names[ShotSystem.shot_name(type, foot, a, "pace")] = true
				names[ShotSystem.shot_name(type, foot, a, "spin")] = true
	check(names.size() >= 35, "at least 35 distinct named shots (%d)" % names.size())
	print("  ", names.size(), " shots")


func test_match_rules() -> void:
	print("Match rules (T20I)")
	var ms := MatchState.new(2)
	ms.record({"runs": 0, "no_ball": true})
	check(ms.runs == 1 and ms.legal_balls == 0 and ms.free_hit_now, "no ball: 1 run, not a legal ball, free hit next")
	var note := ms.record({"runs": 0, "wicket": "Bowled"})
	check(ms.wickets == 0 and note != "", "bowled on a free hit is not out")
	check(not ms.free_hit_now, "free hit ends after a legal ball")
	ms.record({"runs": 0, "no_ball": true})
	ms.record({"runs": 0, "wide": true})
	check(ms.free_hit_now, "free hit carries over when the free-hit ball is a wide")
	ms.record({"runs": 4})
	check(ms.runs == 7, "score adds up (got %d)" % ms.runs)
	var ms2 := MatchState.new(2)
	ms2.record({"runs": 0, "fast_short": true})
	check(ms2.fast_short_would_be_no_ball(), "second fast short ball in a T20I over would be a no ball")
	for i in 5:
		ms2.record({"runs": 1})
	check(not ms2.fast_short_would_be_no_ball(), "bouncer count resets each over")
	check(ms2.legal_balls == 6 and ms2.overs_text() == "1.0", "six legal balls make an over")


func test_leg_side_yorkers() -> void:
	print("Leg-side yorkers (the Cricket 07 complaint)")
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var n := 600
	var lbw_outside_leg := 0
	var dismissed := 0
	for i in n:
		var d := Delivery.make("pace", "Seam up", Vector3(rng.randf_range(0.18, 0.35), 0.0, rng.randf_range(0.6, 1.4)), 140.0, rng)
		var f := BallSim.simulate_delivery(d)
		var shot := AiBatter.decide(d, f, 0.78, 0.5, rng)
		var r := BallResolver.resolve_ball(d, f, shot, rng)
		if r["kind"] == "pad" and r["umpire_out"]:
			dismissed += 1
			var a: Dictionary = r["lbw"]
			if a["landing"] == LbwEngine.OUTSIDE_LEG:
				lbw_outside_leg += 1
		elif r["kind"] == "bowled":
			dismissed += 1
	check(lbw_outside_leg == 0, "never given LBW when pitching outside leg (%d)" % lbw_outside_leg)
	check(dismissed < n * 0.12, "AI batter survives leg-side yorkers most of the time (%d of %d out)" % [dismissed, n])


func test_ai_balance() -> void:
	print("AI v AI balance over 3000 balls")
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var balls := 3000
	var runs := 0
	var outs := {}
	var kinds := {}
	for i in balls:
		var style := "pace" if i % 2 == 0 else "spin"
		var plan := AiBowler.choose(style, true, rng)
		var d := Delivery.make(style, plan["kind"], plan["target"], plan["speed"], rng)
		var f := BallSim.simulate_delivery(d)
		var shot := AiBatter.decide(d, f, 0.78, 0.55, rng)
		var r := BallResolver.resolve_ball(d, f, shot, rng)
		var k: String = r["kind"]
		kinds[k] = kinds.get(k, 0) + 1
		if k == "hit" or k == "edge":
			var fr := Fielding.resolve(r["pos"], r["exit_vel"], Fielding.field_for(style, false), rng)
			if fr["kind"] == "caught":
				outs["caught"] = outs.get("caught", 0) + 1
			else:
				runs += int(fr["runs"])
		elif k == "bowled" or k == "stumped":
			outs[k] = outs.get(k, 0) + 1
		elif k == "pad" and r["umpire_out"]:
			outs["lbw"] = outs.get("lbw", 0) + 1
	var total_outs := 0
	for v in outs.values():
		total_outs += int(v)
	var rpo := runs * 6.0 / balls
	var balls_per_wicket := balls / maxf(total_outs, 1.0)
	print("  outcomes %s" % kinds)
	print("  dismissals %s" % outs)
	print("  %.2f runs per over, a wicket every %.1f balls" % [rpo, balls_per_wicket])
	check(rpo > 5.0 and rpo < 11.0, "run rate looks like T20 cricket (%.2f rpo)" % rpo)
	check(balls_per_wicket > 12.0 and balls_per_wicket < 40.0, "wickets fall at a T20-like rate (%.1f balls each)" % balls_per_wicket)
	check(outs.size() >= 3, "several ways of getting out occur (%d)" % outs.size())
