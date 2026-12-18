class_name Hud
extends CanvasLayer
## On-screen scoreboard, messages, bowling controls and the DRS ball-tracking panel.

const GREEN := Color(0.35, 0.85, 0.4)
const RED := Color(0.95, 0.3, 0.28)
const AMBER := Color(1.0, 0.72, 0.2)
const WHITE := Color(1, 1, 1)

var score_title: Label
var score_big: Label
var score_info: Label
var over_label: Label
var message: Label
var sub_message: Label
var commentary: Label
var prompt: Label
var help: Label
var bowl_panel: PanelContainer
var bowl_text: Label
var meter: ProgressBar
var drs_panel: PanelContainer
var drs_rows: Array[Label] = []
var drs_title: Label
var drs_decision: Label
var _msg_time := 0.0


func _ready() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	var sp := _panel(root, Vector2(16, 16), Vector2(420, 0))
	var v := VBoxContainer.new()
	sp.add_child(v)
	score_title = _label(v, 17, Color(0.8, 0.85, 1.0))
	score_big = _label(v, 38, WHITE)
	score_info = _label(v, 17, WHITE)

	var op := _panel(root, Vector2.ZERO, Vector2(330, 0))
	_anchor(op, Control.PRESET_TOP_RIGHT, -346, 16, -16, 16)
	op.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	over_label = _label(op, 20, WHITE)

	message = _label(root, 46, WHITE)
	_anchor(message, Control.PRESET_CENTER_TOP, -600, 110, 600, 170)
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub_message = _label(root, 24, Color(1.0, 0.95, 0.75))
	_anchor(sub_message, Control.PRESET_CENTER_TOP, -600, 172, 600, 206)
	sub_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	prompt = _label(root, 28, AMBER)
	_anchor(prompt, Control.PRESET_CENTER, -600, 60, 600, 100)
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	commentary = _label(root, 20, Color(0.92, 0.92, 0.92))
	_anchor(commentary, Control.PRESET_CENTER_BOTTOM, -600, -46, 600, -16)
	commentary.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	var hp := _panel(root, Vector2.ZERO, Vector2.ZERO)
	_anchor(hp, Control.PRESET_BOTTOM_LEFT, 16, -60, 16, -60)
	hp.grow_vertical = Control.GROW_DIRECTION_BEGIN
	help = _label(hp, 15, Color(0.9, 0.92, 1.0))

	bowl_panel = _panel(root, Vector2.ZERO, Vector2(360, 0))
	_anchor(bowl_panel, Control.PRESET_BOTTOM_RIGHT, -16, -60, -16, -60)
	bowl_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	bowl_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var bv := VBoxContainer.new()
	bowl_panel.add_child(bv)
	bowl_text = _label(bv, 17, WHITE)
	meter = ProgressBar.new()
	meter.custom_minimum_size = Vector2(320, 22)
	meter.max_value = 1.15
	meter.show_percentage = false
	bv.add_child(meter)
	var legend := _label(bv, 13, Color(0.8, 0.8, 0.8))
	legend.text = "SPACE again when the bar is about 3/4 full = accurate.
Past ~87% = overstepped: front-foot no ball."

	drs_panel = _panel(root, Vector2.ZERO, Vector2(400, 0))
	_anchor(drs_panel, Control.PRESET_CENTER_RIGHT, -20, -150, -20, -150)
	drs_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	var dv := VBoxContainer.new()
	drs_panel.add_child(dv)
	drs_title = _label(dv, 20, AMBER)
	for i in 3:
		drs_rows.append(_label(dv, 22, WHITE))
	drs_decision = _label(dv, 32, WHITE)
	drs_panel.visible = false


func _anchor(c: Control, preset: int, left: float, top: float, right: float, bottom: float) -> void:
	c.set_anchors_preset(preset)
	c.offset_left = left
	c.offset_top = top
	c.offset_right = right
	c.offset_bottom = bottom


func _panel(parent: Control, pos: Vector2, min_size: Vector2) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.03, 0.06, 0.14, 0.78)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	p.add_theme_stylebox_override("panel", sb)
	p.position = pos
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


func set_score(ms: MatchState, mode_name: String) -> void:
	score_title.text = "%s v %s  -  T20I rules, %d overs   [%s]" % [ms.batting_team, ms.bowling_team, ms.overs_limit, mode_name]
	score_big.text = "%s  (%s ov)" % [ms.score_text(), ms.overs_text()]
	var tags: Array[String] = []
	if ms.is_powerplay():
		tags.append("POWERPLAY")
	if ms.free_hit_now:
		tags.append("FREE HIT")
	tags.append("Reviews  bat %d | field %d" % [ms.reviews["batting"], ms.reviews["fielding"]])
	score_info.text = "%s\n%s\nBowling: %s\nRun rate %.2f   Extras %d\n%s" % [
		ms.batter_line(ms.striker), ms.batter_line(ms.non_striker), ms.bowler_line(), ms.run_rate(), ms.extras, "   ".join(tags)]
	var chips := "  ".join(ms.this_over) if not ms.this_over.is_empty() else "-"
	var last := "  ".join(ms.last_over) if not ms.last_over.is_empty() else "-"
	over_label.text = "This over:  %s\nLast over:  %s" % [chips, last]


func set_bowling(visible_: bool, style: String, kinds: Array, idx: int, target: Vector3, meter_value: float, last_speed: String) -> void:
	bowl_panel.visible = visible_
	if not visible_:
		return
	var lines: Array[String] = ["YOU ARE BOWLING  -  %s  (T to switch)" % ("Fast bowler" if style == "pace" else "Off-spinner")]
	for i in kinds.size():
		lines.append("%s %d  %s" % [">" if i == idx else " ", i + 1, kinds[i]])
	lines.append("Target: %s, %s" % [Delivery.length_name(style, target.z), Delivery.line_name(target.x)])
	if last_speed != "":
		lines.append("Last ball: " + last_speed)
	bowl_text.text = "\n".join(lines)
	meter.value = meter_value


func set_help(mode_name: String) -> void:
	if mode_name == "BOWL":
		help.text = "BOWLING\nArrow keys  move the target on the pitch\n1-6  choose the variation   T  pace / spin\nSPACE  start the run-up, SPACE again to release\nR  review an LBW not-out (DRS)\n\nTAB  switch to batting   ENTER  new innings   H  hide help"
	elif mode_name == "AUTO":
		help.text = "AUTOPLAY (computer v computer)\nTAB  play yourself   H  hide help"
	else:
		help.text = "BATTING  (hold a direction, then press a stroke key as the ball arrives)\nArrows  direction: Left = off side, Right = leg side, Up = straight, Down = fine\n  none = play with the line of the ball\nA  defend    S  ground shot    D  lofted shot    F  sweep\nhold SHIFT  back foot     C (before the ball pitches)  charge down the track\nDo nothing to leave the ball.   R  review when given out LBW\n\nTAB  switch to bowling   ENTER  new innings   SPACE  next ball   H  hide help"


func toggle_help() -> void:
	help.get_parent().visible = not help.get_parent().visible


func set_prompt(text: String) -> void:
	prompt.text = text


func set_commentary(text: String) -> void:
	commentary.text = text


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
