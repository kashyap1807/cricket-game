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
var super_overs := 0                 # Super Overs started so far
var so_dismissed := {}               # team name -> batters out in any Super Over (Appendix F 22)
var so_bowler := {}                  # team name -> bowler of their previous Super Over (Appendix F 23)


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
	var n := innings.size()
	if n == 1:
		var first: MatchState = innings[0]
		innings.append(MatchState.new(format, teams[1 - batting_first], teams[batting_first], first.runs + 1))
		return true
	var last: MatchState = innings[n - 1]
	if last.super_over:
		for b in last.batters:
			if b["out"] != "":
				(so_dismissed[last.batting.name] as Array).append(b["name"])
		so_bowler[last.bowling.name] = last.bowler if last.bowler != "" else last.last_over_bowler
	if n % 2 == 1:
		# Second half of a Super Over: the other side chases.
		_add_super_over_innings(last.bowling, last.batting, last.runs + 1)
		return true
	var first_half: MatchState = innings[n - 2]
	if last.runs == first_half.runs:
		# Tied (the match or a Super Over): play a Super Over. The side that batted second bats first (Appendix F 11, 19).
		super_overs += 1
		if super_overs == 1:
			so_dismissed = {teams[0].name: [], teams[1].name: []}
		_add_super_over_innings(last.batting, last.bowling, -1)
		return true
	finished = true
	result_text = compute_result()
	return false


func _add_super_over_innings(bat: Team, bowl: Team, target: int) -> void:
	var out: Array = so_dismissed.get(bat.name, [])
	var eligible: Array = bat.players.filter(func(p): return p["name"] not in out)
	eligible.sort_custom(func(a, b): return float(a["bat"]) > float(b["bat"]))
	var order: Array = eligible.slice(0, 3).map(func(p): return p["name"])
	var st := MatchState.new(format.super_over(), bat, bowl, target, order)
	st.max_wickets = mini(2, order.size() - 1)
	st.super_over = true
	if so_bowler.has(bowl.name):
		st.banned_bowlers = [so_bowler[bowl.name]]
	innings.append(st)


func compute_result() -> String:
	var n := innings.size()
	var a: MatchState = innings[n - 2]
	var b: MatchState = innings[n - 1]
	if b.super_over:
		var winner := b.batting.name if b.runs > a.runs else a.batting.name
		return "%s won the Super Over%s" % [winner, "" if super_overs == 1 else " (after %d Super Overs)" % super_overs]
	if b.runs >= b.target:
		var wk := 10 - b.wickets
		return "%s won by %d wicket%s (%d ball%s left)" % [b.batting.name, wk, "" if wk == 1 else "s",
			b.balls_left(), "" if b.balls_left() == 1 else "s"]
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
