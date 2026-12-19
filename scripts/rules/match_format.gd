class_name MatchFormat
extends RefCounted
## Format rules from the ICC Men's playing conditions (October 2026).
## T20I: powerplay overs 1-6 with at most 2 fielders outside the circle, then 5 (clause 28.7);
##       one fast short ball per over (41.6); no bowler more than one-fifth of the overs (13.9).
## ODI:  powerplays 1-10 (2 outside), 11-40 (4), 41-50 (5) (28.7.2.2); two fast short balls per over;
##       10 overs per bowler (13.9.1).
## Both: two unsuccessful reviews per innings (Appendix D 3.6.1).

var name := "T20"
var overs := 20
var max_bowler_overs := 4
var fast_short_per_over := 1
var reviews := 2
var powerplays: Array = []    # [first_over, last_over, max_outside] with overs counted from 1


static func t20(overs_: int = 20) -> MatchFormat:
	var f := MatchFormat.new()
	f.name = "T20" if overs_ == 20 else "%d-over" % overs_
	f.overs = overs_
	f.max_bowler_overs = maxi(1, int(ceil(overs_ / 5.0)))
	f.fast_short_per_over = 1
	var pp := maxi(1, int(round(overs_ * 0.3)))
	f.powerplays = [[1, pp, 2], [pp + 1, overs_, 5]]
	return f


static func odi(overs_: int = 50) -> MatchFormat:
	var f := MatchFormat.new()
	f.name = "ODI" if overs_ == 50 else "%d-over one-day" % overs_
	f.overs = overs_
	f.max_bowler_overs = maxi(1, int(ceil(overs_ / 5.0)))
	f.fast_short_per_over = 2
	var p1 := maxi(1, int(round(overs_ * 0.2)))
	var p2 := maxi(p1 + 1, int(round(overs_ * 0.8)))
	f.powerplays = [[1, p1, 2], [p1 + 1, p2, 4], [p2 + 1, overs_, 5]]
	return f


## Appendix F: one over a side, the last over's fielding restrictions, one review per side.
func super_over() -> MatchFormat:
	var f := MatchFormat.new()
	f.name = "Super Over"
	f.overs = 1
	f.max_bowler_overs = 1
	f.fast_short_per_over = fast_short_per_over
	f.reviews = 1
	f.powerplays = [[1, 1, max_outside(overs)]]
	return f


static func by_name(n: String) -> MatchFormat:
	match n:
		"Quick 5 overs":
			return t20(5)
		"T10":
			return t20(10)
		"ODI 50":
			return odi(50)
	return t20(20)


## over_number counts from 1.
func phase_of(over_number: int) -> int:
	for i in powerplays.size():
		var p: Array = powerplays[i]
		if over_number >= int(p[0]) and over_number <= int(p[1]):
			return i
	return powerplays.size() - 1


func max_outside(over_number: int) -> int:
	return int(powerplays[phase_of(over_number)][2])


func is_powerplay(over_number: int) -> bool:
	return phase_of(over_number) == 0
