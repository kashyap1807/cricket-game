class_name MatchState
extends RefCounted
## One innings: score, batting and bowling cards, and playing-condition bookkeeping.

var format: MatchFormat
var batting: Team
var bowling: Team
var target := -1
var runs := 0
var wickets := 0
var legal_balls := 0
var extras := 0
var extras_detail := {"wd": 0, "nb": 0}
var fast_short_this_over := 0
var free_hit_now := false
var reviews := {"batting": 2, "fielding": 2}
var this_over: Array[String] = []
var last_over: Array[String] = []
var batters: Array = []
var striker := 0
var non_striker := 1
var next_in := 2
var bowler := ""
var last_over_bowler := ""
var bowler_cards := {}
var fow: Array[String] = []
var max_wickets := 10            # 2 in a Super Over (Appendix F 2)
var super_over := false
var banned_bowlers: Array = []   # bowled the previous Super Over (Appendix F 23)
var _over_conceded := 0


## order: optional batting order (names) - a Super Over uses three chosen batters.
func _init(fmt: MatchFormat = null, bat_team: Team = null, bowl_team: Team = null, target_: int = -1, order: Array = []) -> void:
	format = fmt if fmt != null else MatchFormat.t20(3)
	batting = bat_team if bat_team != null else Team.make("Coastal Kings")
	bowling = bowl_team if bowl_team != null else Team.make("Highland Tigers")
	target = target_
	reviews = {"batting": format.reviews, "fielding": format.reviews}
	var names: Array = order if not order.is_empty() else batting.players.map(func(p): return p["name"])
	for n in names:
		var p := batting.player(n)
		batters.append({"name": n, "runs": 0, "balls": 0, "fours": 0, "sixes": 0, "out": "", "bat": p["bat"], "hand": p.get("hand", "R")})


var overs_limit: int:
	get:
		return format.overs


func over_number() -> int:
	return legal_balls / 6 + 1


func is_powerplay() -> bool:
	return format.is_powerplay(mini(over_number(), format.overs))


func max_outside() -> int:
	return format.max_outside(mini(over_number(), format.overs))


func fast_short_would_be_no_ball() -> bool:
	return fast_short_this_over >= format.fast_short_per_over


func is_over() -> bool:
	return wickets >= max_wickets or legal_balls >= format.overs * 6 or (target > 0 and runs >= target)


func balls_left() -> int:
	return format.overs * 6 - legal_balls


func runs_needed() -> int:
	return target - runs


func overs_text() -> String:
	return "%d.%d" % [legal_balls / 6, legal_balls % 6]


func score_text() -> String:
	return "%d/%d" % [runs, wickets]


func run_rate() -> float:
	return 0.0 if legal_balls == 0 else runs * 6.0 / legal_balls


func required_rate() -> float:
	return 0.0 if target < 0 or balls_left() <= 0 else runs_needed() * 6.0 / balls_left()


func set_bowler(n: String) -> void:
	bowler = n
	if not bowler_cards.has(n):
		var p := bowling.player(n)
		bowler_cards[n] = {"balls": 0, "runs": 0, "wickets": 0, "maidens": 0, "style": p.get("style", "pace")}


func overs_bowled(n: String) -> int:
	return int(bowler_cards[n]["balls"]) / 6 if bowler_cards.has(n) else 0


## Law 17.8: no bowler may bowl two overs in a row; the format caps each bowler's overs.
func can_bowl(n: String) -> bool:
	return n != last_over_bowler and overs_bowled(n) < format.max_bowler_overs and n not in banned_bowlers


func striker_card() -> Dictionary:
	return batters[striker]


## Records one delivery. b keys:
##   runs (int, run or hit off the bat), boundary (0, 4 or 6), wide, no_ball, fast_short (bool),
##   wicket (String: Bowled, Caught, LBW, Stumped, Run out), out_batter ("striker" | "non_striker" for run outs).
## Returns a note when the rules change the outcome (e.g. a dismissal cancelled by a free hit).
func record(b: Dictionary) -> String:
	var bat_runs: int = b.get("runs", 0)
	var wide: bool = b.get("wide", false)
	var nb: bool = b.get("no_ball", false)
	var wicket: String = b.get("wicket", "")
	var was_free_hit := free_hit_now
	var note := ""
	if bowler == "":
		set_bowler(bowling.players[10]["name"])
	var bc: Dictionary = bowler_cards[bowler]
	if b.get("fast_short", false):
		fast_short_this_over += 1
	# Clause 21.18: on a free hit (or off a no ball) the striker can only be run out.
	if wicket != "" and wicket != "Run out" and (nb or was_free_hit):
		note = "Not out: it's a %s" % ("no ball" if nb else "free hit")
		wicket = ""

	var chip := ""
	var s: Dictionary = batters[striker]
	if wide:
		runs += 1 + bat_runs
		extras += 1 + bat_runs
		extras_detail["wd"] += 1 + bat_runs
		bc["runs"] += 1 + bat_runs
		_over_conceded += 1 + bat_runs
		chip = "wd" if bat_runs == 0 else "%dwd" % (1 + bat_runs)
	else:
		runs += bat_runs
		s["runs"] += bat_runs
		s["balls"] += 1
		bc["runs"] += bat_runs
		_over_conceded += bat_runs
		if int(b.get("boundary", 0)) == 4:
			s["fours"] += 1
		elif int(b.get("boundary", 0)) == 6:
			s["sixes"] += 1
		if nb:
			runs += 1
			extras += 1
			extras_detail["nb"] += 1
			bc["runs"] += 1
			_over_conceded += 1
			chip = "nb" if bat_runs == 0 else "nb+%d" % bat_runs
		else:
			legal_balls += 1
			bc["balls"] += 1
			chip = "." if bat_runs == 0 else str(bat_runs)

	# Who is out is decided before the batters' ends change with the runs they completed.
	var out_i := striker
	if wicket == "Run out" and b.get("out_batter", "striker") == "non_striker":
		out_i = non_striker
	if bat_runs % 2 == 1:
		_swap()
	if wicket != "":
		wickets += 1
		chip = "W"
		var oc: Dictionary = batters[out_i]
		oc["out"] = wicket if wicket == "Run out" else "%s (%s)" % [wicket, bowler]
		if wicket != "Run out":
			bc["wickets"] += 1
		fow.append("%d-%d (%s, %s)" % [runs, wickets, oc["name"], overs_text()])
		if wickets < max_wickets and next_in < batters.size():
			if out_i == striker:
				striker = next_in
			else:
				non_striker = next_in
			next_in += 1

	# A free hit carries over if the free-hit delivery is itself a wide or no ball.
	free_hit_now = nb or (was_free_hit and wide)
	this_over.append(chip)
	if not wide and not nb and legal_balls % 6 == 0:
		last_over = this_over.duplicate()
		this_over.clear()
		fast_short_this_over = 0
		if _over_conceded == 0:
			bc["maidens"] += 1
		_over_conceded = 0
		last_over_bowler = bowler
		bowler = ""
		_swap()
	return note


func use_review(side: String, status: String) -> void:
	if status == LbwEngine.STATUS_UNSUCCESSFUL:
		reviews[side] = maxi(0, int(reviews[side]) - 1)


func _swap() -> void:
	var t := striker
	striker = non_striker
	non_striker = t


func batter_line(i: int) -> String:
	var b: Dictionary = batters[i]
	return "%s%s%s  %d (%d)" % [b["name"], " (LH)" if b.get("hand", "R") == "L" else "", "*" if i == striker else "", b["runs"], b["balls"]]


func bowler_line() -> String:
	var n := bowler if bowler != "" else last_over_bowler
	if n == "" or not bowler_cards.has(n):
		return "-"
	var c: Dictionary = bowler_cards[n]
	return "%s  %d.%d-%d-%d-%d" % [n, int(c["balls"]) / 6, int(c["balls"]) % 6, c["maidens"], c["runs"], c["wickets"]]


func batting_card_lines() -> Array[String]:
	var out: Array[String] = []
	for i in batters.size():
		var b: Dictionary = batters[i]
		var batted: bool = int(b["balls"]) > 0 or b["out"] != "" or i == striker or i == non_striker
		if not batted:
			continue
		var how: String = b["out"] if b["out"] != "" else "not out"
		var sr := 0.0 if int(b["balls"]) == 0 else 100.0 * int(b["runs"]) / int(b["balls"])
		out.append("%-18s %-26s %4d %4d %3d %3d %6.1f" % [b["name"], how, b["runs"], b["balls"], b["fours"], b["sixes"], sr])
	return out


func bowling_card_lines() -> Array[String]:
	var out: Array[String] = []
	for n in bowler_cards:
		var c: Dictionary = bowler_cards[n]
		var balls: int = c["balls"]
		var econ: float = 0.0 if balls == 0 else c["runs"] * 6.0 / balls
		out.append("%-18s %3d.%d %3d %4d %3d %6.2f" % [n, balls / 6, balls % 6, c["maidens"], c["runs"], c["wickets"], econ])
	return out
