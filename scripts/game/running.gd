class_name Running
extends RefCounted
## Running between the wickets and run-outs, stepped in real time (the tests step the same model).
## Batter "a" is the striker when the ball was bowled, "b" the non-striker.
## Runs need the batter to ground past the popping crease at each end (z 1.22 and 18.9).
## Calls: the batting side decides each run (AI judgement, or your E / Q keys when you bat).

const CREASE_S := 1.22
const CREASE_N := 18.9
const TOP_SPEED := 6.9
const ACCEL := 7.0
const TURN_TIME := 0.45
const REACT := 0.3
const THROW_SPEED := 27.0

var t := 0.0
var pos := {"a": CREASE_S, "b": CREASE_N}
var heading := 0                 # +1: a runs towards N (b towards S); -1 the reverse; 0 standing
var speed := 0.0
var turn_left := 0.0
var runs := 0
var running := false
var finished := false
var aggression := 0.5
var user_call = null             # true: go for the next run, false: stop / send back, null: let the AI judge
var returning := false           # turned back mid-run

var fielded: Dictionary = {}     # Fielding.resolve() output (kind fielded)
var fielder_pos := Vector3.ZERO
var throw_release := INF
var throw_end := ""              # "S" (keeper's end) or "N" (bowler's end)
var t_arrive := INF
var t_break := INF
var direct_hit := false
var run_out: Dictionary = {}     # {batter: "a"|"b", end, margin}
var events: Array[String] = []


## Start of a ball that went into the field. fielded = Fielding.resolve() result.
func start(fielded_: Dictionary, aggression_: float, rng: RandomNumberGenerator) -> void:
	fielded = fielded_
	aggression = aggression_
	fielder_pos = fielded.get("point", Vector3.ZERO)
	var gather := 0.45 if fielded.get("kind") == "fielded" else 0.3
	throw_release = float(fielded.get("t", 0.0)) + gather
	# First call, made as the ball is struck: is a run there?
	if fielded.get("kind") != "fielded":
		finished = true    # caught or boundary: nobody runs it out
		return
	if _safe_to_run(REACT + _run_time(true), CREASE_N, "N"):
		_go(1)


## Seconds to complete a run from standing (or after turning).
static func _run_time(from_standing: bool) -> float:
	var d := CREASE_N - CREASE_S
	var t_acc := TOP_SPEED / ACCEL
	var d_acc := 0.5 * ACCEL * t_acc * t_acc
	return (t_acc + (d - d_acc) / TOP_SPEED) if from_standing else (d / (TOP_SPEED * 0.92))


## When would the ball reach the stumps at that end?
func _ball_eta(end: String) -> float:
	var stumps := Vector3(0, 0, 0.0) if end == "S" else Vector3(0, 0, Dims.PITCH_LENGTH)
	if t_arrive < INF and throw_end == end:
		return t_break
	var from := fielder_pos
	var release := maxf(throw_release, t)
	return release + Vector2(from.x - stumps.x, from.z - stumps.z).length() / THROW_SPEED + 0.3


func _safe_to_run(time_needed: float, _crease: float, end: String) -> bool:
	var margin := lerpf(0.9, 0.05, clampf(aggression, 0.0, 1.0))
	return t + time_needed + margin < _ball_eta(end)


func _go(dir: int) -> void:
	heading = dir
	running = true
	if dir != 0:
		events.append("run %d" % (runs + 1))


func step(dt: float, rng: RandomNumberGenerator) -> void:
	if finished:
		return
	t += dt

	# A "yes" call from standing starts a run (towards whichever end the batters are not at).
	if not running and user_call == true and t < t_break - 0.1:
		heading = 1 if float(pos["a"]) <= CREASE_S + 0.01 else -1
		running = true
		speed = 0.0
		events.append("run %d" % (runs + 1))

	# Batters
	if running:
		if turn_left > 0.0:
			turn_left -= dt
		else:
			speed = minf(TOP_SPEED, speed + ACCEL * dt)
			pos["a"] += heading * speed * dt
			pos["b"] -= heading * speed * dt
			var a_home: bool = pos["a"] >= CREASE_N if heading > 0 else pos["a"] <= CREASE_S
			if a_home:
				_complete_run()

	# Ball: pick-up, throw, arrival, breaking the wicket
	if t >= throw_release and throw_end == "":
		throw_end = _choose_end()
		var stumps_z := 0.0 if throw_end == "S" else Dims.PITCH_LENGTH
		var dist := Vector2(fielder_pos.x, fielder_pos.z - stumps_z).length()
		t_arrive = t + dist / THROW_SPEED
		direct_hit = rng.randf() < clampf(0.5 - dist / 70.0, 0.08, 0.45) and running
		t_break = t_arrive + (0.0 if direct_hit else 0.3)
		events.append("throw to %s end%s" % ["keeper's" if throw_end == "S" else "bowler's", " - direct hit attempt" if direct_hit else ""])
	if t >= t_break:
		_check_run_out()
		if running and run_out.is_empty():
			# Ball is back in the keeper's or bowler's hands: batters stop once they make ground.
			user_call = false
		if not running:
			finished = true
	if t > 25.0:
		finished = true


## "No! Get back!": batters less than halfway through a run turn back; otherwise they finish it and stop.
func send_back() -> void:
	user_call = false
	if not running:
		return
	var a: float = pos["a"]
	var progress := (a - CREASE_S) / (CREASE_N - CREASE_S) if heading > 0 else (CREASE_N - a) / (CREASE_N - CREASE_S)
	if progress < 0.5 and not returning:
		heading = -heading
		returning = true
		speed *= 0.3
		turn_left = 0.25
		events.append("sent back")


func _complete_run() -> void:
	if returning:
		# Back where they started: no run.
		returning = false
		running = false
		heading = 0
		speed = 0.0
		if t >= t_break:
			finished = true
		return
	runs += 1
	pos["a"] = CREASE_N if heading > 0 else CREASE_S
	pos["b"] = CREASE_S if heading > 0 else CREASE_N
	var another := false
	if user_call != null:
		another = bool(user_call)
	else:
		var next_end := "S" if heading > 0 else "N"
		another = _safe_to_run(TURN_TIME + _run_time(false), 0.0, next_end)
	if another and t < t_break - 0.2 and runs < 4:
		heading = -heading
		turn_left = TURN_TIME
		speed = 1.5
		events.append("back for %d" % (runs + 1))
	else:
		running = false
		heading = 0
		speed = 0.0
		if t >= t_break:
			finished = true


## Throw at the end the running batter is further from.
func _choose_end() -> String:
	if not running:
		return "S"
	# Batter "a" heads to N when heading > 0.
	var to_n := "a" if heading > 0 else "b"
	var to_s := "b" if heading > 0 else "a"
	var left_n := CREASE_N - float(pos[to_n])
	var left_s := float(pos[to_s]) - CREASE_S
	var stumps_n := Vector2(fielder_pos.x, fielder_pos.z - Dims.PITCH_LENGTH).length()
	var stumps_s := Vector2(fielder_pos.x, fielder_pos.z).length()
	# Margin = batter's time to ground minus ball time; throw where the margin is best for the fielders.
	var m_n := left_n / TOP_SPEED - stumps_n / THROW_SPEED
	var m_s := left_s / TOP_SPEED - stumps_s / THROW_SPEED
	return "N" if m_n > m_s else "S"


func _check_run_out() -> void:
	if not running or not run_out.is_empty():
		return
	var who := ""
	var left := 0.0
	if throw_end == "N":
		who = "a" if heading > 0 else "b"
		left = CREASE_N - float(pos[who])
	else:
		who = "b" if heading > 0 else "a"
		left = float(pos[who]) - CREASE_S
	if left > 0.0 and turn_left <= 0.0:
		run_out = {"batter": who, "end": throw_end, "margin": left / maxf(speed, 1.0)}
		events.append("RUN OUT at the %s end" % ("keeper's" if throw_end == "S" else "bowler's"))
		running = false
		heading = 0
		finished = true


## Was the striker (at the time of the ball) the one run out? Maps to MatchState's out_batter.
func out_batter() -> String:
	if run_out.is_empty():
		return ""
	return "striker" if run_out["batter"] == "a" else "non_striker"


## Pure simulation for tests and quick sims: AI calls only.
static func simulate(fielded_: Dictionary, aggression_: float, rng: RandomNumberGenerator) -> Running:
	var r := Running.new()
	r.start(fielded_, aggression_, rng)
	while not r.finished:
		r.step(1.0 / 60.0, rng)
	return r
