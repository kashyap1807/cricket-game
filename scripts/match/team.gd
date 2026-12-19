class_name Team
extends RefCounted
## A fictional side: eleven players in batting order with batting and bowling ratings (0..1).
## style: "pace" or "spin" for bowlers; pace: typical speed in km/h.

const ALL: Array[String] = ["Coastal Kings", "Highland Tigers", "Desert Falcons", "Metro Strikers"]

var name := ""
var short := ""
var color := Color.WHITE
var players: Array = []


static func make(n: String) -> Team:
	var t := Team.new()
	t.name = n
	match n:
		"Coastal Kings":
			t.short = "CK"
			t.color = Color(0.12, 0.3, 0.72)
			t.players = [
				_p("Arjun Mehra", 0.84, 0.0), _p("Leo Hartley", 0.8, 0.0), _p("Kabir Sethi", 0.86, 0.3, "spin"),
				_p("Owen Brandt", 0.8, 0.0), _p("Dev Malhotra", 0.74, 0.6, "pace", 132),
				_p("Finn Carver", 0.72, 0.0), _p("Ishaan Rao", 0.6, 0.78, "spin"),
				_p("Tom Ellery", 0.5, 0.8, "pace", 141), _p("Nikhil Bose", 0.42, 0.74, "spin"),
				_p("Sam Kerridge", 0.3, 0.85, "pace", 146), _p("Ravi Anand", 0.22, 0.82, "pace", 139)]
			t._lefties(["Leo Hartley", "Finn Carver", "Nikhil Bose"])
		"Highland Tigers":
			t.short = "HT"
			t.color = Color(0.85, 0.45, 0.08)
			t.players = [
				_p("Callum Reid", 0.82, 0.0), _p("Yusuf Khan", 0.83, 0.0), _p("Ewan Fraser", 0.85, 0.0),
				_p("Marco de Villa", 0.78, 0.45, "pace", 128), _p("Rohan Iyer", 0.77, 0.0),
				_p("Jamie Doyle", 0.7, 0.72, "spin"), _p("Hamish Gray", 0.62, 0.68, "pace", 135),
				_p("Marcus Dale", 0.48, 0.82, "pace", 143), _p("Aziz Noor", 0.4, 0.8, "spin"),
				_p("Liam Burke", 0.3, 0.84, "pace", 147), _p("Sean Walsh", 0.2, 0.78, "pace", 138)]
			t._lefties(["Yusuf Khan", "Rohan Iyer"])
		"Desert Falcons":
			t.short = "DF"
			t.color = Color(0.15, 0.55, 0.3)
			t.players = [
				_p("Omar Siddiq", 0.83, 0.0), _p("Zane Petersen", 0.79, 0.0), _p("Faisal Rahim", 0.84, 0.35, "spin"),
				_p("Neil Botha", 0.81, 0.0), _p("Tariq Aziz", 0.73, 0.65, "pace", 134),
				_p("Ruan Venter", 0.7, 0.0), _p("Samir Haddad", 0.58, 0.79, "spin"),
				_p("Kyle Jacobs", 0.5, 0.81, "pace", 144), _p("Imran Qadir", 0.42, 0.77, "spin"),
				_p("Dean Muller", 0.28, 0.84, "pace", 148), _p("Bilal Saeed", 0.2, 0.8, "pace", 137)]
			t._lefties(["Omar Siddiq", "Neil Botha", "Imran Qadir"])
		_:
			t.name = "Metro Strikers"
			t.short = "MS"
			t.color = Color(0.75, 0.12, 0.18)
			t.players = [
				_p("Jake Morrow", 0.85, 0.0), _p("Vikram Joshi", 0.82, 0.0), _p("Ollie Grant", 0.83, 0.0),
				_p("Pranav Kulkarni", 0.79, 0.4, "spin"), _p("Ben Whitlock", 0.76, 0.6, "pace", 133),
				_p("Aiden Cole", 0.72, 0.0), _p("Harsh Vora", 0.6, 0.77, "spin"),
				_p("Ryan Tucker", 0.5, 0.8, "pace", 142), _p("Karan Gill", 0.4, 0.78, "spin"),
				_p("Nathan Price", 0.3, 0.86, "pace", 149), _p("Dylan Hughes", 0.2, 0.8, "pace", 138)]
			t._lefties(["Vikram Joshi", "Aiden Cole"])
	return t


static func _p(n: String, bat: float, bowl: float, style: String = "", pace: int = 0) -> Dictionary:
	return {"name": n, "bat": bat, "bowl": bowl, "style": style, "pace": pace, "hand": "R"}


func _lefties(names: Array) -> void:
	for p in players:
		if p["name"] in names:
			p["hand"] = "L"


func bowlers() -> Array:
	var out: Array = []
	for p in players:
		if float(p["bowl"]) >= 0.3:
			out.append(p)
	return out


func player(n: String) -> Dictionary:
	for p in players:
		if p["name"] == n:
			return p
	return {}
