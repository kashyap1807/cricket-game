class_name Match
extends RefCounted
## A whole limited-overs match: toss, two innings, the chase and the result.

var format: MatchFormat
var teams: Array = []          # [your team, opponent]
var batting_first := 0
var innings: Array = []        # MatchState per innings
var toss_text := ""
var result_text := ""
var finished := false


func _init(fmt: MatchFormat, your_team: Team, opponent: Team) -> void:
	format = fmt
	teams = [your_team, opponent]


## Returns true if your call was right.
func toss(call: String, rng: RandomNumberGenerator) -> bool:
	var side := "Heads" if rng.randf() < 0.5 else "Tails"
	return side == call


func start(batting_first_index: int, toss_winner: int, chose: String) -> void:
	batting_first = batting_first_index
	toss_text = "%s won the toss and chose to %s" % [teams[toss_winner].name, chose]
	innings = [MatchState.new(format, teams[batting_first], teams[1 - batting_first])]


func current() -> MatchState:
	return innings[innings.size() - 1]


func batting_index() -> int:
	return batting_first if innings.size() == 1 else 1 - batting_first


## Call when the current innings is complete. Returns false when the match is over.
func next_innings() -> bool:
	if innings.size() == 1:
		var first: MatchState = innings[0]
		innings.append(MatchState.new(format, teams[1 - batting_first], teams[batting_first], first.runs + 1))
		return true
	finished = true
	result_text = compute_result()
	return false


func compute_result() -> String:
	var a: MatchState = innings[0]
	var b: MatchState = innings[1]
	if b.runs >= b.target:
		var wk := 10 - b.wickets
		return "%s won by %d wicket%s (%d ball%s left)" % [b.batting.name, wk, "" if wk == 1 else "s",
			b.balls_left(), "" if b.balls_left() == 1 else "s"]
	if b.runs == a.runs:
		return "Match tied"
	var margin := a.runs - b.runs
	return "%s won by %d run%s" % [a.batting.name, margin, "" if margin == 1 else "s"]


## The fielding captain's choice for the next over: best available bowler, mixing pace and spin,
## never the bowler of the previous over and never past the format's over limit.
static func pick_bowler(st: MatchState, rng: RandomNumberGenerator) -> String:
	var best := ""
	var best_score := -INF
	var last_style := ""
	if st.last_over_bowler != "":
		last_style = st.bowling.player(st.last_over_bowler).get("style", "")
	for p in st.bowling.bowlers():
		var n: String = p["name"]
		if not st.can_bowl(n):
			continue
		var score := float(p["bowl"]) + rng.randf_range(0.0, 0.12)
		if p["style"] != last_style:
			score += 0.06
		score += (st.format.max_bowler_overs - st.overs_bowled(n)) * 0.015
		if score > best_score:
			best_score = score
			best = n
	if best == "":
		# Everyone is bowled out or rested: any player except the previous bowler.
		for p in st.bowling.players:
			if p["name"] != st.last_over_bowler and st.overs_bowled(p["name"]) < st.format.max_bowler_overs:
				return p["name"]
		return st.bowling.players[10]["name"]
	return best
