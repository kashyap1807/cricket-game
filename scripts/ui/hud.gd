class_name Hud
extends CanvasLayer
## On-screen scoreboard, messages, menu, scorecard, bowling controls and the DRS ball-tracking panel.

const GREEN := Color(0.35, 0.85, 0.4)
const RED := Color(0.95, 0.3, 0.28)
const AMBER := Color(1.0, 0.72, 0.2)
const WHITE := Color(1, 1, 1)

var score_title: Label
var score_big: Label
var score_info: Label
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
var meter: ProgressBar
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

	score_panel = _panel(root, Vector2(420, 0))
	_anchor(score_panel, Control.PRESET_TOP_LEFT, 16, 16, 16, 16)
	var v := VBoxContainer.new()
	score_panel.add_child(v)
	score_title = _label(v, 16, Color(0.8, 0.85, 1.0))
	score_big = _label(v, 38, WHITE)
	chase = _label(v, 19, AMBER)
	score_info = _label(v, 16, WHITE)

	over_panel = _panel(root, Vector2(330, 0))
	_anchor(over_panel, Control.PRESET_TOP_RIGHT, -346, 16, -16, 16)
	over_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	over_label = _label(over_panel, 19, WHITE)

	message = _label(root, 46, WHITE)
	_anchor(message, Control.PRESET_CENTER_TOP, -600, 110, 600, 170)
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub_message = _label(root, 24, Color(1.0, 0.95, 0.75))
	_anchor(sub_message, Control.PRESET_CENTER_TOP, -600, 172, 600, 206)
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

	commentary = _label(root, 20, Color(0.92, 0.92, 0.92))
	_anchor(commentary, Control.PRESET_CENTER_BOTTOM, -600, -46, 600, -16)
	commentary.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	help_panel = _panel(root, Vector2.ZERO)
	_anchor(help_panel, Control.PRESET_BOTTOM_LEFT, 16, -60, 16, -60)
	help_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	help = _label(help_panel, 14, Color(0.9, 0.92, 1.0))

	bowl_panel = _panel(root, Vector2(360, 0))
	_anchor(bowl_panel, Control.PRESET_BOTTOM_RIGHT, -16, -60, -16, -60)
	bowl_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	bowl_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var bv := VBoxContainer.new()
	bowl_panel.add_child(bv)
	bowl_text = _label(bv, 16, WHITE)
	meter = ProgressBar.new()
	meter.custom_minimum_size = Vector2(320, 22)
	meter.max_value = 1.15
	meter.show_percentage = false
	bv.add_child(meter)
	var legend := _label(bv, 13, Color(0.8, 0.8, 0.8))
	legend.text = "SPACE again when the bar is about 3/4 full = accurate.\nPast ~87% = overstepped: front-foot no ball."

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


func _panel(parent: Control, min_size: Vector2, bg: Color = Color(0.03, 0.06, 0.14, 0.78)) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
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
	score_title.text = "%s v %s  -  %s, %s   [%s]" % [st.batting.short, st.bowling.short, st.format.name, stage, mode_name]
	score_big.text = "%s %s  (%s ov)" % [st.batting.short, st.score_text(), st.overs_text()]
	if st.target > 0:
		chase.text = "Need %d off %d balls   (RRR %.2f)" % [maxi(0, st.runs_needed()), st.balls_left(), st.required_rate()]
	else:
		chase.text = "Run rate %.2f" % st.run_rate()
	var tags: Array[String] = []
	if st.is_powerplay():
		tags.append("POWERPLAY")
	if st.free_hit_now:
		tags.append("FREE HIT")
	tags.append("Reviews %d | %d" % [st.reviews["batting"], st.reviews["fielding"]])
	score_info.text = "%s\n%s\n%s\nExtras %d    %s" % [st.batter_line(st.striker), st.batter_line(st.non_striker),
		st.bowler_line(), st.extras, "   ".join(tags)]
	var chips := "  ".join(st.this_over) if not st.this_over.is_empty() else "-"
	var last := "  ".join(st.last_over) if not st.last_over.is_empty() else "-"
	over_label.text = "This over:  %s\nLast over:  %s\nField: max %d outside the circle" % [chips, last, st.max_outside()]


func set_bowling(visible_: bool, bowler_name: String, style: String, kinds: Array, idx: int, target: Vector3, meter_value: float, last_speed: String) -> void:
	bowl_panel.visible = visible_
	if not visible_:
		return
	var lines: Array[String] = ["YOU ARE BOWLING:  %s (%s)" % [bowler_name, "fast" if style == "pace" else "spin"]]
	for i in kinds.size():
		lines.append("%s %d  %s" % [">" if i == idx else " ", i + 1, kinds[i]])
	lines.append("Target: %s, %s" % [Delivery.length_name(style, target.z), Delivery.line_name(target.x)])
	if last_speed != "":
		lines.append("Last ball: " + last_speed)
	bowl_text.text = "\n".join(lines)
	meter.value = meter_value


func set_help(mode_name: String) -> void:
	if mode_name == "BOWL":
		help.text = "BOWLING\nArrows  move the target on the pitch (Up = fuller)   V  camera\n1-6  choose the variation   B  change bowler (first ball of an over)\nSPACE  run in, SPACE again to release\nR  review an LBW not-out (DRS)\nK  scorecard   H  hide help   ESC  menu"
	elif mode_name == "AUTO":
		help.text = "WATCHING (computer v computer)\nK  scorecard   H  hide help   ESC  menu"
	else:
		help.text = "BATTING  (hold a direction, press a stroke key as the ball arrives)\nArrows  aim at that side of the screen: Up = straight, Down = fine (none = play the line)\nA  defend    S  ground shot    D  lofted    F  sweep\nhold SHIFT  back foot     C (early)  charge down the track     nothing = leave\nE  call a run / go again     Q  stop / send back     R  review an LBW\nK  scorecard   V  camera   SPACE  next ball   H  hide help   ESC  menu"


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
