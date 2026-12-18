class_name MatchState
extends RefCounted
## Score and T20I playing-condition bookkeeping for one innings (ICC Men's T20I PCs, October 2026).

const FAST_SHORT_PER_OVER := 1     # clause 41.6: one fast short delivery per over in T20Is
const REVIEWS_PER_INNINGS := 2     # Appendix D 3.6.1: unsuccessful reviews allowed per innings

const BATTING_XI: Array[String] = ["Arjun Mehra", "Leo Hartley", "Kabir Sethi", "Owen Brandt", "Dev Malhotra",
	"Finn Carver", "Ishaan Rao", "Tom Ellery", "Nikhil Bose", "Sam Kerridge", "Ravi Anand"]

var overs_limit := 3
var batting_team := "Coastal Kings"
var bowling_team := "Highland Tigers"
var runs := 0
var wickets := 0
var legal_balls := 0
var extras := 0
var fast_short_this_over := 0
var free_hit_now := false
var reviews := {"batting": REVIEWS_PER_INNINGS, "fielding": REVIEWS_PER_INNINGS}
var this_over: Array[String] = []
var last_over: Array[String] = []
var batters: Array = []
var striker := 0
var non_striker := 1
var next_in := 2
var bowler := {"name": "Marcus Dale", "balls": 0, "runs": 0, "wickets": 0}


func _init(overs: int = 3) -> void:
	overs_limit = overs
	for n in BATTING_XI:
		batters.append({"name": n, "runs": 0, "balls": 0, "out": ""})


## Powerplay overs scaled from the T20I 6-of-20 for shortened innings (simplified).
func powerplay_overs() -> int:
	return maxi(1, int(round(overs_limit * 6.0 / 20.0)))


func is_powerplay() -> bool:
	return legal_balls < powerplay_overs() * 6


func fast_short_would_be_no_ball() -> bool:
	return fast_short_this_over >= FAST_SHORT_PER_OVER


func is_over() -> bool:
	return wickets >= 10 or legal_balls >= overs_limit * 6


func overs_text() -> String:
	return "%d.%d" % [legal_balls / 6, legal_balls % 6]


func score_text() -> String:
	return "%d/%d" % [runs, wickets]


func run_rate() -> float:
	return 0.0 if legal_balls == 0 else runs * 6.0 / legal_balls


## Records one delivery. b keys: runs (int, off the bat), wide, no_ball, fast_short (bool), wicket (String).
## Returns a short description of anything the rules changed (e.g. a dismissal cancelled by a free hit).
func record(b: Dictionary) -> String:
	var bat_runs: int = b.get("runs", 0)
	var wide: bool = b.get("wide", false)
	var nb: bool = b.get("no_ball", false)
	var wicket: String = b.get("wicket", "")
	var was_free_hit := free_hit_now
	var note := ""
	if b.get("fast_short", false):
		fast_short_this_over += 1
	# Clause 21.18: on a free hit (or off a no ball) the striker can't be out bowled, caught, LBW or stumped.
	if wicket != "" and wicket != "Run out" and (nb or was_free_hit):
		note = "Not out: it's a %s" % ("no ball" if nb else "free hit")
		wicket = ""

	var chip := ""
	var s: Dictionary = batters[striker]
	if wide:
		runs += 1 + bat_runs
		extras += 1 + bat_runs
		bowler["runs"] += 1 + bat_runs
		chip = "wd" if bat_runs == 0 else "%dwd" % (1 + bat_runs)
	elif nb:
		runs += 1 + bat_runs
		extras += 1
		bowler["runs"] += 1 + bat_runs
		s["runs"] += bat_runs
		s["balls"] += 1
		chip = "nb" if bat_runs == 0 else "nb+%d" % bat_runs
	else:
		runs += bat_runs
		bowler["runs"] += bat_runs
		bowler["balls"] += 1
		s["runs"] += bat_runs
		s["balls"] += 1
		legal_balls += 1
		chip = "." if bat_runs == 0 else str(bat_runs)

	if wicket != "":
		wickets += 1
		chip = "W"
		s["out"] = wicket
		if wicket != "Run out":
			bowler["wickets"] += 1
		if wickets < 10 and next_in < batters.size():
			striker = next_in   # Law 18.11: the new batter takes strike after a catch; kept simple for all dismissals
			next_in += 1
	elif bat_runs % 2 == 1:
		_swap()

	# A free hit carries over if the free-hit delivery is itself a wide or no ball.
	free_hit_now = nb or (was_free_hit and wide)
	this_over.append(chip)
	if not wide and not nb and legal_balls % 6 == 0:
		last_over = this_over.duplicate()
		this_over.clear()
		fast_short_this_over = 0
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
	return "%s%s  %d (%d)" % [b["name"], "*" if i == striker else "", b["runs"], b["balls"]]


func bowler_line() -> String:
	var balls: int = bowler["balls"]
	return "%s  %d.%d-%d-%d" % [bowler["name"], balls / 6, balls % 6, bowler["runs"], bowler["wickets"]]
