class_name Hud
extends CanvasLayer
## On-screen scoreboard, messages, menu, scorecard, bowling controls and the DRS ball-tracking panel.

const GREEN := Color(0.35, 0.85, 0.4)
const RED := Color(0.95, 0.3, 0.28)
const AMBER := Color(1.0, 0.72, 0.2)
const WHITE := Color(1, 1, 1)

var score_title: Label
var score_big: Label
var score_info: Label             # bowler's figures (score bar)
var striker_label: Label
var non_striker_label: Label
var tags_label: Label
var team_chip: PanelContainer
const BAR_H := 68
var chase: Label
var over_label: Label
var message: Label
var sub_message: Label
var commentary: Label
var prompt: Label
var replay_tag: PanelContainer
var help: Label
var help_panel: PanelContainer
var score_panel: PanelContainer
var over_panel: PanelContainer
var bowl_panel: PanelContainer
var bowl_text: Label
var meter: BowlMeter
var kind_chips: Array[PanelContainer] = []
var target_label: Label

# The bowling run-up meter, in meter units (it fills 0 -> METER_MAX over the run-up). main.gd judges the release
# with the same numbers, so what you see is what is scored.
const METER_MAX := 1.15
const METER_IDEAL := 0.85     # dead centre of the green zone
const METER_GOOD := 0.07      # +- this is the green zone: no extra error
const METER_OK := 0.2         # +- this is amber: some error
const METER_NO_BALL := 1.0    # past this the front foot is over the line


## The bowling meter: grey, amber, green, amber, then red for a no ball, with a needle that sweeps across.
class BowlMeter extends Control:
	var value := 0.0
	var font: Font

	func _x(v: float) -> float:
		return clampf(v / Hud.METER_MAX, 0.0, 1.0) * size.x

	func _draw() -> void:
		var y := 14.0
		var h := size.y - y - 2.0
		draw_rect(Rect2(0, y, size.x, h), Color(0.25, 0.27, 0.32))
		var ok0 := _x(Hud.METER_IDEAL - Hud.METER_OK)
		draw_rect(Rect2(ok0, y, _x(Hud.METER_NO_BALL) - ok0, h), Color(0.95, 0.62, 0.15))
		var g0 := _x(Hud.METER_IDEAL - Hud.METER_GOOD)
		draw_rect(Rect2(g0, y, _x(Hud.METER_IDEAL + Hud.METER_GOOD) - g0, h), Color(0.25, 0.85, 0.35))
		draw_rect(Rect2(_x(Hud.METER_NO_BALL), y, size.x - _x(Hud.METER_NO_BALL), h), Color(0.85, 0.2, 0.18))
		draw_rect(Rect2(0, y, size.x, h), Color(0, 0, 0, 0.8), false, 2.0)
		var x := _x(value)
		draw_line(Vector2(x, y - 4), Vector2(x, y + h + 2), Color.WHITE, 4.0)
		if font != null:
			draw_string(font, Vector2(_x(Hud.METER_NO_BALL) + 3, y - 2), "NO BALL", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1, 0.6, 0.55))
			draw_string(font, Vector2(g0, y - 2), "RELEASE", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.6, 1.0, 0.65))
var drs_panel: PanelContainer
var drs_rows: Array[Label] = []
var drs_title: Label
var drs_decision: Label
var menu_panel: PanelContainer
var menu_title: Label
var menu_body: Label
var card_panel: PanelContainer
var card_text: Label
var mono: SystemFont
var _msg_time := 0.0


func _ready() -> void:
	mono = SystemFont.new()
	mono.font_names = PackedStringArray(["Consolas", "Cascadia Mono", "Courier New", "monospace"])
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# Broadcast-style score bar along the bottom edge: the field stays clear.
	score_panel = _panel(root, Vector2.ZERO, Color(0.02, 0.04, 0.1, 0.9), 0)
	_anchor(score_panel, Control.PRESET_BOTTOM_WIDE, 0, -BAR_H, 0, 0)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 22)
	score_panel.add_child(bar)
	team_chip = _panel(bar, Vector2(190, 0), Color(0.2, 0.3, 0.7), 4)
	score_big = _label(team_chip, 28, WHITE)
	score_big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var bats := VBoxContainer.new()
	bats.add_theme_constant_override("separation", -2)
	bar.add_child(bats)
	striker_label = _label(bats, 18, WHITE)
	non_striker_label = _label(bats, 15, Color(0.78, 0.8, 0.86))
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(gap)
	var bowl := VBoxContainer.new()
	bowl.add_theme_constant_override("separation", -2)
	bar.add_child(bowl)
	score_info = _label(bowl, 18, WHITE)
	over_label = _label(bowl, 15, Color(0.78, 0.8, 0.86))
	over_label.label_settings.font = mono
	chase = _label(bar, 18, AMBER)
	chase.custom_minimum_size = Vector2(260, 0)
	chase.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	# Small match line, top left.
	over_panel = _panel(root, Vector2.ZERO, Color(0.02, 0.04, 0.1, 0.6), 6)
	_anchor(over_panel, Control.PRESET_TOP_LEFT, 14, 12, 14, 12)
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 0)
	over_panel.add_child(tv)
	score_title = _label(tv, 14, Color(0.85, 0.88, 1.0))
	tags_label = _label(tv, 13, AMBER)

	message = _label(root, 44, WHITE)
	_anchor(message, Control.PRESET_CENTER_BOTTOM, -600, -BAR_H - 170, 600, -BAR_H - 112)
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub_message = _label(root, 22, Color(1.0, 0.95, 0.75))
	_anchor(sub_message, Control.PRESET_CENTER_BOTTOM, -600, -BAR_H - 112, 600, -BAR_H - 82)
	sub_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	replay_tag = _panel(root, Vector2(0, 0), Color(0.75, 0.08, 0.08, 0.92))
	_anchor(replay_tag, Control.PRESET_CENTER_TOP, -90, 16, 90, 16)
	replay_tag.grow_horizontal = Control.GROW_DIRECTION_BOTH
	var rv := VBoxContainer.new()
	replay_tag.add_child(rv)
	var rl := _label(rv, 26, WHITE)
	rl.text = "REPLAY  0.5x"
	rl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var rs := _label(rv, 14, Color(1.0, 0.85, 0.85))
	rs.text = "SPACE to skip"
	rs.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	replay_tag.visible = false

	prompt = _label(root, 26, AMBER)
	_anchor(prompt, Control.PRESET_CENTER, -600, 70, 600, 110)
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	timing_bar = TimingBar.new()
	timing_bar.font = ThemeDB.fallback_font
	timing_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_anchor(timing_bar, Control.PRESET_CENTER_BOTTOM, -180, -BAR_H - 78, 180, -BAR_H - 40)
	root.add_child(timing_bar)
	timing_bar.visible = false

	commentary = _label(root, 18, Color(0.95, 0.95, 0.95))
	_anchor(commentary, Control.PRESET_CENTER_BOTTOM, -640, -BAR_H - 34, 640, -BAR_H - 6)
	commentary.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	commentary.label_settings.outline_size = 5

	help_panel = _panel(root, Vector2.ZERO, Color(0.02, 0.04, 0.1, 0.6), 6)
	_anchor(help_panel, Control.PRESET_TOP_RIGHT, -14, 12, -14, 12)
	help_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	help = _label(help_panel, 13, Color(0.9, 0.92, 1.0))

	bowl_panel = _panel(root, Vector2(360, 0))
	_anchor(bowl_panel, Control.PRESET_BOTTOM_RIGHT, -16, -BAR_H - 44, -16, -BAR_H - 44)
	bowl_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	bowl_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var bv := VBoxContainer.new()
	bv.add_theme_constant_override("separation", 6)
	bowl_panel.add_child(bv)
	bowl_text = _label(bv, 16, WHITE)
	var chips_box := GridContainer.new()
	chips_box.columns = 3
	chips_box.add_theme_constant_override("h_separation", 6)
	chips_box.add_theme_constant_override("v_separation", 6)
	bv.add_child(chips_box)
	for i in 6:
		var chip := _panel(chips_box, Vector2(118, 0), Color(0.12, 0.16, 0.26), 4)
		var cl := _label(chip, 14, WHITE)
		cl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		kind_chips.append(chip)
	target_label = _label(bv, 15, Color(0.6, 0.95, 1.0))
	meter = BowlMeter.new()
	meter.custom_minimum_size = Vector2(372, 40)
	meter.font = ThemeDB.fallback_font
	meter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bv.add_child(meter)
	var legend := _label(bv, 13, Color(0.8, 0.8, 0.8))
	legend.text = "SPACE run in, SPACE again with the needle in the green.\nArrows move the target   Q / E or 1-6 change delivery"

	drs_panel = _panel(root, Vector2(400, 0))
	_anchor(drs_panel, Control.PRESET_CENTER_RIGHT, -20, -150, -20, -150)
	drs_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	var dv := VBoxContainer.new()
	drs_panel.add_child(dv)
	drs_title = _label(dv, 20, AMBER)
	for i in 3:
		drs_rows.append(_label(dv, 22, WHITE))
	drs_decision = _label(dv, 32, WHITE)
	drs_panel.visible = false

	menu_panel = _panel(root, Vector2(720, 0), Color(0.02, 0.05, 0.12, 0.92))
	_anchor(menu_panel, Control.PRESET_CENTER, -360, -230, 360, -230)
	var mv := VBoxContainer.new()
	menu_panel.add_child(mv)
	menu_title = _label(mv, 44, AMBER)
	menu_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	menu_body = _label(mv, 24, WHITE)
	menu_body.label_settings.font = mono
	menu_panel.visible = false

	card_panel = _panel(root, Vector2(1000, 0), Color(0.02, 0.05, 0.12, 0.94))
	_anchor(card_panel, Control.PRESET_CENTER, -500, -330, 500, -330)
	card_text = _label(card_panel, 16, WHITE)
	card_text.label_settings.font = mono
	card_panel.visible = false


func _anchor(c: Control, preset: int, left: float, top: float, right: float, bottom: float) -> void:
	c.set_anchors_preset(preset)
	c.offset_left = left
	c.offset_top = top
	c.offset_right = right
	c.offset_bottom = bottom


func _panel(parent: Control, min_size: Vector2, bg: Color = Color(0.03, 0.06, 0.14, 0.78), radius: int = 8) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 6 if radius < 8 else 10
	sb.content_margin_bottom = 6 if radius < 8 else 10
	p.add_theme_stylebox_override("panel", sb)
	p.custom_minimum_size = min_size
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(p)
	return p


func _label(parent: Control, size: int, color: Color) -> Label:
	var l := Label.new()
	var ls := LabelSettings.new()
	ls.font_size = size
	ls.font_color = color
	ls.outline_size = 4 if size >= 22 else 0
	ls.outline_color = Color(0, 0, 0, 0.85)
	l.label_settings = ls
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


func _process(delta: float) -> void:
	if _timing_time > 0.0:
		_timing_time -= delta
		if _timing_time <= 0.0:
			timing_bar.visible = false
	if _msg_time > 0.0:
		_msg_time -= delta
		if _msg_time <= 0.0:
			message.text = ""
			sub_message.text = ""


func show_message(text: String, color: Color = WHITE, sub: String = "", seconds: float = 2.6) -> void:
	message.text = text
	message.label_settings.font_color = color
	sub_message.text = sub
	_msg_time = seconds


## After each of your shots: how early or late you were, on a bar with the timing zones of ShotSystem.timing_label.
class TimingBar extends Control:
	const RANGE := 0.12            # seconds shown either side of perfect
	var err := 0.0
	var font: Font

	func _draw() -> void:
		var w := size.x
		var h := 14.0
		var y := size.y - h - 2.0
		var zones := [[RANGE, Color(0.85, 0.25, 0.2)], [0.1, Color(0.95, 0.6, 0.15)], [0.04, Color(0.95, 0.85, 0.25)],
			[0.015, Color(0.3, 0.9, 0.35)]]
		for z in zones:
			var half: float = float(z[0]) / RANGE * w * 0.5
			draw_rect(Rect2(w * 0.5 - half, y, half * 2.0, h), z[1])
		draw_rect(Rect2(0, y, w, h), Color(0, 0, 0, 0.8), false, 2.0)
		var x := w * 0.5 + clampf(err / RANGE, -1.0, 1.0) * w * 0.5
		draw_colored_polygon(PackedVector2Array([Vector2(x - 9, y - 12), Vector2(x + 9, y - 12), Vector2(x, y + 2)]), Color.WHITE)
		draw_line(Vector2(x, y), Vector2(x, y + h), Color.WHITE, 3.0)
		if font != null:
			draw_string(font, Vector2(0, y - 3), "EARLY", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 1, 1, 0.85))
			draw_string(font, Vector2(w - 34, y - 3), "LATE", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 1, 1, 0.85))


var timing_bar: TimingBar
var _timing_time := 0.0


## Shows the timing of your last shot for a moment (e: seconds, negative = early).
func show_timing(e: float) -> void:
	timing_bar.err = e
	timing_bar.visible = true
	timing_bar.queue_redraw()
	_timing_time = 2.2


## The red "REPLAY" tag shown during action replays.
func show_replay_tag(on: bool) -> void:
	replay_tag.visible = on


func set_in_play(visible_: bool) -> void:
	score_panel.visible = visible_
	over_panel.visible = visible_
	help_panel.visible = visible_ and help_panel.get_meta("wanted", true)
	commentary.visible = visible_
	if not visible_:
		bowl_panel.visible = false


func set_score(st: MatchState, mode_name: String, innings_no: int) -> void:
	var stage := "SUPER OVER" if st.super_over else "innings %d" % innings_no
	score_title.text = "%s v %s   %s, %s   [%s]" % [st.batting.short, st.bowling.short, st.format.name, stage, mode_name]
	score_big.text = "%s  %s  (%s)" % [st.batting.short, st.score_text(), st.overs_text()]
	(team_chip.get_theme_stylebox("panel") as StyleBoxFlat).bg_color = st.batting.color.darkened(0.15)
	if st.target > 0:
		chase.text = "Need %d off %d\nRRR %.2f" % [maxi(0, st.runs_needed()), st.balls_left(), st.required_rate()]
	else:
		chase.text = "Run rate %.2f\nExtras %d" % [st.run_rate(), st.extras]
	var tags: Array[String] = []
	if st.is_powerplay():
		tags.append("POWERPLAY")
	if st.free_hit_now:
		tags.append("FREE HIT")
	tags.append("max %d outside the circle" % st.max_outside())
	tags.append("reviews %d | %d" % [st.reviews["batting"], st.reviews["fielding"]])
	tags_label.text = "   ".join(tags)
	striker_label.text = st.batter_line(st.striker)
	non_striker_label.text = st.batter_line(st.non_striker)
	score_info.text = st.bowler_line()
	var chips := " ".join(st.this_over) if not st.this_over.is_empty() else "new over"
	over_label.text = "this over: " + chips


func set_bowling(visible_: bool, bowler_name: String, style: String, kinds: Array, idx: int, target: Vector3, meter_value: float, last_speed: String) -> void:
	bowl_panel.visible = visible_
	if not visible_:
		return
	bowl_text.text = "BOWLING  %s (%s)" % [bowler_name, "fast" if style == "pace" else "spin"]
	for i in kind_chips.size():
		var chip := kind_chips[i]
		chip.visible = i < kinds.size()
		if i >= kinds.size():
			continue
		(chip.get_child(0) as Label).text = "%d  %s" % [i + 1, kinds[i]]
		(chip.get_theme_stylebox("panel") as StyleBoxFlat).bg_color = Color(0.95, 0.7, 0.15) if i == idx else Color(0.12, 0.16, 0.26)
		(chip.get_child(0) as Label).label_settings.font_color = Color(0.05, 0.05, 0.08) if i == idx else WHITE
	target_label.text = "Target:  %s,  %s\nLast ball:  %s" % [Delivery.length_name(style, target.z).to_lower(),
		Delivery.line_name(target.x).to_lower(), last_speed if last_speed != "" else "-"]
	if not is_equal_approx(meter.value, meter_value):
		meter.value = meter_value
		meter.queue_redraw()


func set_help(mode_name: String) -> void:
	if mode_name == "BOWL":
		help.text = "BOWLING\nArrows  move the yellow target (Up = fuller)   coloured bands = lengths\nQ / E or 1-6  change delivery   B  change bowler (first ball of an over)\nSPACE  run in, SPACE again with the needle in the green\nR  review an LBW not-out (DRS)   V  camera\nK  scorecard   H  hide help   ESC  menu"
	elif mode_name == "AUTO":
		help.text = "WATCHING (computer v computer)\nK  scorecard   H  hide help   ESC  menu"
	else:
		help.text = "BATTING  hold an arrow to aim, press S as the ball arrives\nArrows  aim (the yellow arrow shows where)   none = play the line\nS  shot along the ground    SHIFT + S  lofted    A  block    F  sweep\nthe blue ring shows where the ball will pitch   nothing = leave\nC (early)  charge down the track    E  run    Q  stay / send back\nR  review an LBW   K  scorecard   V  camera   SPACE  next ball   H  hide help"


func toggle_help() -> void:
	var wanted: bool = not help_panel.get_meta("wanted", true)
	help_panel.set_meta("wanted", wanted)
	help_panel.visible = wanted


func set_prompt(text: String) -> void:
	prompt.text = text


func set_commentary(text: String) -> void:
	commentary.text = text


func show_menu(title: String, body: String) -> void:
	menu_panel.visible = true
	menu_title.text = title
	menu_body.text = body


func hide_menu() -> void:
	menu_panel.visible = false


func show_card(text: String) -> void:
	card_panel.visible = true
	card_text.text = text


func hide_card() -> void:
	card_panel.visible = false


func show_drs(title: String, rows: Array, decision: String, decision_color: Color) -> void:
	drs_panel.visible = true
	drs_title.text = title
	for i in 3:
		if i < rows.size():
			var r: Array = rows[i]
			drs_rows[i].text = "%-9s  %s" % [r[0], r[1]]
			drs_rows[i].label_settings.font_color = r[2]
		else:
			drs_rows[i].text = ""
	drs_decision.text = decision
	drs_decision.label_settings.font_color = decision_color


func hide_drs() -> void:
	drs_panel.visible = false
