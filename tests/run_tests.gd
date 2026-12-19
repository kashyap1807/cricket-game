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
	test_formats()
	test_running()
	test_cards_and_match()
	test_super_over()
	test_conditions()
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
	var ms := MatchState.new(MatchFormat.t20(3))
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
	outswing.swing = -4.0      # middle of the outswinger range, so the check does not depend on the random draw
	outswing.seam = 0.0
	outswing.solve_release()
	var s1: Vector3 = BallSim.state_at_z(BallSim.simulate_delivery(straight)["samples"], 0.0)["pos"]
	var s2: Vector3 = BallSim.state_at_z(BallSim.simulate_delivery(outswing)["samples"], 0.0)["pos"]
	check(s1.x - s2.x > 0.08, "outswinger finishes further to the off side than a straight one (%.2f m)" % (s1.x - s2.x))
	var offb := Delivery.make("spin", "Off-break", Vector3(-0.3, 0.0, 4.5), 86.0, rng)
	var s3: Vector3 = BallSim.state_at_z(BallSim.simulate_delivery(offb)["samples"], 0.0)["pos"]
	check(s3.x > -0.2, "off-break turns back in towards the stumps (x at stumps %.2f)" % s3.x)


func test_fielding_restrictions() -> void:
	print("Fielding restrictions (clause 28.7)")
	for style in ["pace", "spin"]:
		var pp := Fielding.field_for(style, 2)
		var later := Fielding.field_for(style, 5)
		var middle := Fielding.field_for(style, 4)
		check(Fielding.count_outside_circle(middle) <= 4, "%s ODI middle overs: at most 4 outside" % style)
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
	var ms := MatchState.new(MatchFormat.t20(2))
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
	var ms2 := MatchState.new(MatchFormat.t20(2))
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
			var fr := Fielding.resolve(r["pos"], r["exit_vel"], Fielding.field_for(style, 5), rng)
			if fr["kind"] == "caught":
				outs["caught"] = outs.get("caught", 0) + 1
			elif fr["kind"] == "fielded":
				var run := Running.simulate(fr, 0.55, rng)
				runs += run.runs
				if not run.run_out.is_empty():
					outs["run out"] = outs.get("run out", 0) + 1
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


func test_formats() -> void:
	print("Formats (ICC T20I / ODI playing conditions)")
	var odi := MatchFormat.odi()
	check(odi.max_outside(1) == 2 and odi.max_outside(10) == 2, "ODI overs 1-10: 2 outside the circle")
	check(odi.max_outside(11) == 4 and odi.max_outside(40) == 4, "ODI overs 11-40: 4 outside")
	check(odi.max_outside(41) == 5 and odi.max_outside(50) == 5, "ODI overs 41-50: 5 outside")
	check(odi.max_bowler_overs == 10 and odi.fast_short_per_over == 2, "ODI: 10 overs a bowler, 2 bouncers an over")
	var t20 := MatchFormat.t20()
	check(t20.is_powerplay(6) and not t20.is_powerplay(7), "T20I powerplay is overs 1-6")
	check(t20.max_outside(7) == 5 and t20.max_bowler_overs == 4 and t20.fast_short_per_over == 1, "T20I: 5 outside later, 4 overs a bowler, 1 bouncer")


func test_running() -> void:
	print("Running between the wickets")
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var deep := {"kind": "fielded", "t": 4.0, "point": Vector3(30.0, 0, 55.0)}
	var r := Running.simulate(deep, 0.5, rng)
	check(r.runs >= 2 and r.run_out.is_empty(), "ball fielded deep after 4 s: two or more, safely (%d)" % r.runs)
	var quick := {"kind": "fielded", "t": 0.7, "point": Vector3(-6.0, 0, 9.0)}
	r = Running.simulate(quick, 0.3, rng)
	check(r.runs == 0 and r.run_out.is_empty(), "cautious batters do not run when it is fielded at once")
	var outs := 0
	var n := 300
	for i in n:
		var risky := {"kind": "fielded", "t": rng.randf_range(1.2, 2.2), "point": Vector3(rng.randf_range(-25, 25), 0, rng.randf_range(5, 25))}
		var rr := Running.new()
		rr.start(risky, 0.5, rng)
		rr.user_call = true      # you keep calling "yes"
		while not rr.finished:
			rr.step(1.0 / 60.0, rng)
		if not rr.run_out.is_empty():
			outs += 1
	check(outs > n * 0.1, "pushing for extra runs gets batters run out (%d of %d)" % [outs, n])
	var ms := MatchState.new(MatchFormat.t20(2))
	var ns: String = ms.batters[ms.non_striker]["name"]
	ms.record({"runs": 1, "wicket": "Run out", "out_batter": "non_striker"})
	check(ms.wickets == 1 and ms.batters[1]["out"] == "Run out" and ms.batters[0]["out"] == "", "run out at the non-striker's end dismisses %s" % ns)
	check(ms.runs == 1, "the completed run counts before the run out")


func test_cards_and_match() -> void:
	print("Cards, bowling changes and results")
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var fmt := MatchFormat.t20(20)
	var st := MatchState.new(fmt, Team.make("Coastal Kings"), Team.make("Highland Tigers"))
	var consecutive := false
	var prev := ""
	for over in 20:
		var b := Match.pick_bowler(st, rng)
		if b == prev:
			consecutive = true
		prev = b
		st.set_bowler(b)
		for ball in 6:
			st.record({"runs": 1})
	check(not consecutive, "no bowler bowls two overs in a row")
	var most := 0
	for n in st.bowler_cards:
		most = maxi(most, st.overs_bowled(n))
	check(most <= 4, "no T20 bowler bowls more than 4 overs (max %d)" % most)
	check(st.batting_card_lines().size() == 2 and st.bowling_card_lines().size() >= 5, "scorecard lists batters and bowlers")
	var m := Match.new(MatchFormat.t20(2), Team.make("Coastal Kings"), Team.make("Metro Strikers"))
	m.start(0, 0, "bat")
	m.current().runs = 30
	check(m.next_innings() and m.current().target == 31, "second innings chases first-innings score + 1")
	m.current().runs = 31
	m.current().wickets = 3
	m.current().legal_balls = 9
	check(not m.next_innings() and m.result_text.begins_with("Metro Strikers won by 7 wickets"), "chase result: %s" % m.result_text)
	var m2 := Match.new(MatchFormat.t20(2), Team.make("Coastal Kings"), Team.make("Metro Strikers"))
	m2.start(1, 1, "bat")
	m2.current().runs = 25
	m2.next_innings()
	m2.current().runs = 20
	m2.next_innings()
	check(m2.result_text == "Metro Strikers won by 5 runs", "defended total: %s" % m2.result_text)


func test_super_over() -> void:
	print("Super Over (Appendix F)")
	var m := Match.new(MatchFormat.t20(2), Team.make("Coastal Kings"), Team.make("Metro Strikers"))
	m.start(0, 0, "bat")
	m.current().runs = 30
	m.next_innings()
	m.current().runs = 30
	m.current().legal_balls = 12
	check(m.next_innings(), "a tied match goes to a Super Over")
	var so1: MatchState = m.current()
	check(so1.super_over and so1.batting.name == "Metro Strikers", "the side that batted second bats first in the Super Over")
	check(so1.format.overs == 1 and so1.max_wickets == 2 and so1.batters.size() == 3, "one over, two wickets, three batters")
	check(so1.reviews["batting"] == 1 and so1.max_outside() == 5, "one review each, last-over fielding restrictions")
	so1.set_bowler("Ishaan Rao")
	so1.record({"runs": 0, "wicket": "Bowled"})
	var out_name: String = so1.batters[0]["name"]
	so1.runs = 10
	so1.legal_balls = 6
	check(m.next_innings() and m.current().target == 11, "the other side chases the Super Over score + 1")
	var so2: MatchState = m.current()
	so2.set_bowler("Vikram Joshi")
	so2.runs = 10
	so2.legal_balls = 6
	check(m.next_innings(), "a tied Super Over means another one")
	var so3: MatchState = m.current()
	check(so3.batting.name == "Coastal Kings", "the side batting second in the last Super Over bats first in the next")
	var names: Array = so3.batters.map(func(b): return b["name"])
	check(not names.has(out_name) or so3.batting.name != so1.batting.name, "batters out in a Super Over cannot bat again")
	check("Vikram Joshi" in so3.banned_bowlers, "the previous Super Over's bowler cannot bowl the next one")
	so3.runs = 5
	so3.legal_balls = 6
	m.next_innings()
	var so4: MatchState = m.current()
	var names4: Array = so4.batters.map(func(b): return b["name"])
	check(not names4.has(out_name), "%s, out in the first Super Over, is not picked again" % out_name)
	so4.runs = 6
	check(not m.next_innings() and m.result_text == "Metro Strikers won the Super Over (after 2 Super Overs)", "result: %s" % m.result_text)


func test_conditions() -> void:
	print("Pitch conditions")
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	var turn := {}
	for pitch in ["Balanced", "Dusty turner", "Green seamer"]:
		Delivery.pitch = pitch
		var t_sum := 0.0
		var s_sum := 0.0
		for i in 200:
			t_sum += absf(Delivery.make("spin", "Off-break", Vector3(-0.2, 0, 4.5), 86.0, rng).turn)
			s_sum += absf(Delivery.make("pace", "Off-cutter", Vector3(-0.1, 0, 6.0), 135.0, rng).seam)
		turn[pitch] = [t_sum / 200.0, s_sum / 200.0]
	Delivery.pitch = "Balanced"
	check(turn["Dusty turner"][0] > turn["Balanced"][0] * 1.4, "a dusty pitch turns more (%.2f v %.2f m/s)" % [turn["Dusty turner"][0], turn["Balanced"][0]])
	check(turn["Green seamer"][1] > turn["Balanced"][1] * 1.5, "a green pitch seams more (%.2f v %.2f m/s)" % [turn["Green seamer"][1], turn["Balanced"][1]])
