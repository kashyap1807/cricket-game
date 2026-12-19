class_name Commentary
extends RefCounted
## Ball-by-ball text commentary. {b} batter, {w} bowler, {s} shot, {f} fielder, {r} runs.

const LINES := {
	"six": ["{s} - and that's gone all the way! SIX!", "Launched! {b} sends it into the crowd with a {s}.",
		"Massive hit! {b} clears the rope with ease.", "That's out of here - {s}, maximum!"],
	"four": ["{s}, and it races away to the boundary. FOUR!", "Beautifully timed by {b} - no stopping that one.",
		"Pierced the gap! {s} for four.", "{b} finds the rope - classy {s}."],
	"caught": ["Up in the air... and taken! {b} has to go, caught at {f}.", "{s} - straight to {f}! {w} gets the breakthrough.",
		"Gone! {b} picks out {f}. That's a big wicket for {w}."],
	"caught_behind": ["Nicked and gone! {b} feathers it through to the keeper.", "Edged... and taken behind! {w} is pumped."],
	"bowled": ["Bowled him! {w} knocks back the stumps of {b}.", "Timber! {b} is beaten all ends up.",
		"Through the gate - {b} is bowled by {w}!"],
	"played_on": ["Dragged on! {b} inside-edges it onto the stumps.", "Played on - {b} can't believe his luck."],
	"lbw": ["Plumb! {b} is trapped in front by {w}.", "Given out LBW - {w} gets his man."],
	"run_out": ["Run out! {b} is short of his ground - a mix-up costs them.", "Brilliant from {f}! {b} is run out."],
	"stumped": ["Stumped! {b} charged, missed, and the keeper whipped off the bails."],
	"dot": ["Solid defence from {b}.", "Pushed to {f} - no run.", "{w} keeps it tight. Dot ball.", "Straight to the fielder."],
	"single": ["Worked away for a single.", "{b} rotates the strike.", "Quick single, well run.", "Pushed to {f} for one."],
	"twos": ["They come back for {r}. Good running.", "Pushed into the gap - {r} runs.", "Hard running gets them {r}."],
	"beaten": ["Beaten! {w} beats the bat.", "Play and a miss - lovely delivery from {w}.", "Just past the edge!"],
	"leave": ["Left alone outside off.", "{b} shoulders arms.", "Good judgement - let it go."],
	"wide": ["Too wide - the umpire signals a wide.", "Strays down the leg side. Wide."],
	"dropped": ["Dropped! {f} puts down a chance.", "Should have been taken - {f} spills it!"],
	"not_out": ["Huge appeal... not out!", "The umpire is unmoved."],
}


static func line(kind: String, ctx: Dictionary, rng: RandomNumberGenerator) -> String:
	var options: Array = LINES.get(kind, [""])
	var text: String = options[rng.randi_range(0, options.size() - 1)]
	for k in ["b", "w", "s", "f", "r"]:
		text = text.replace("{%s}" % k, str(ctx.get(k, "")))
	return text


## Milestones and the state of a chase, checked after each ball.
static func extra(st: MatchState, before_runs: int, striker_name: String) -> String:
	for b in st.batters:
		if b["name"] != striker_name:
			continue
		var r: int = b["runs"]
		for m in [50, 100, 150]:
			if before_runs < m and r >= m:
				return "%s brings up his %s off %d balls!" % [striker_name, "FIFTY" if m == 50 else ("HUNDRED" if m == 100 else "150"), b["balls"]]
	if st.target > 0 and not st.is_over() and st.legal_balls % 6 == 0 and st.this_over.is_empty():
		return "%s need %d from %d balls." % [st.batting.short, st.runs_needed(), st.balls_left()]
	return ""
