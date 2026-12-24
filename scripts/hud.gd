class_name Hud
extends CanvasLayer
## In-run HUD: score, distance and coins top right, pause top left, power-up meter,
## turn hint, screen flash, pause card and game-over card.

signal pause_pressed
signal resume_pressed
signal restart_pressed
signal menu_pressed
signal revive_pressed
signal head_start_pressed

const POWER_COLORS := {"MAGNET": Color(0.92, 0.25, 0.2), "BOOST": Color(1.0, 0.68, 0.1),
	"SHIELD": Color(0.3, 0.75, 1.0), "SAVED": Color(0.95, 0.95, 0.95)}

var _score_lbl: Label
var _mult_lbl: Label
var _gem_box: Control
var _gem_lbl: Label
var _banner: PanelContainer
var _banner_lbl: Label
var _over_missions: VBoxContainer
var _over_level: Label
var _coin_lbl: Label
var _dist_lbl: Label
var _power_box: Control
var _power_lbl: Label
var _power_fill: ColorRect
var _power_back: Control
var _hint_lbl: Label
var _cause_lbl: Label
var _tut: Control                       # first-run coaching card
var _tut_lbl: Label
var _tut_sub: Label
var _tut_arrows: Array = []             # [TextureRect, dir: Vector2]
var _toast: Label
var _flash: ColorRect
var _pause_btn: Button
var _head_btn: Button
var _speed_lines: Control
var _popup_root: Control
var _popup_n := 0
var _pause_panel: Control
var _over_panel: Control
var _over_card: Control
var _over_cause: Label
var _over_score: Label
var _over_dist: Label
var _over_coins: Label
var _over_best: Label
var _revive_btn: Button
var _hint_t := 0.0
var _shown_coins := 0
var _coin_pulse := 0.0


func _init() -> void:
	layer = 5


func _ready() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_flash = ColorRect.new()
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.color = Color(1, 1, 1, 0)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_flash)
	_speed_lines = SpeedLines.new()
	_speed_lines.set_anchors_preset(Control.PRESET_FULL_RECT)
	_speed_lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_speed_lines.visible = false
	root.add_child(_speed_lines)
	_popup_root = root
	_build_top(root)
	_build_power(root)
	_build_head_start(root)
	_build_hint(root)
	_build_tutorial(root)
	_cause_lbl = Ui.label("", 46, Color(1.0, 0.86, 0.5), "title", HORIZONTAL_ALIGNMENT_CENTER, 12)
	_cause_lbl.set_anchors_preset(Control.PRESET_CENTER)
	_cause_lbl.offset_left = -300
	_cause_lbl.offset_right = 300
	_cause_lbl.offset_top = -420
	_cause_lbl.offset_bottom = -300
	_cause_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_cause_lbl.visible = false
	root.add_child(_cause_lbl)
	_build_pause(root)
	_build_over(root)


func _process(delta: float) -> void:
	_hint_t += delta
	if _tut.visible:
		# Real time, because the game is slowed right down while coaching.
		var rt := Time.get_ticks_msec() / 1000.0
		var k := fmod(rt * 1.4, 1.0)
		for pair in _tut_arrows:
			var tr: TextureRect = pair[0]
			var dir: Vector2 = pair[1]
			tr.position = tr.get_meta("home") + dir * (k * 70.0)
			tr.modulate.a = sin(k * PI)
	if _hint_lbl.visible:
		_hint_lbl.modulate.a = 0.7 + 0.3 * sin(_hint_t * 7.0)
		_hint_lbl.scale = Vector2.ONE * (1.0 + 0.04 * sin(_hint_t * 7.0))
	if _coin_pulse > 0.0:
		_coin_pulse = maxf(0.0, _coin_pulse - delta * 4.0)
		_coin_lbl.scale = Vector2.ONE * (1.0 + _coin_pulse * 0.25)


func _build_top(root: Control) -> void:
	var m := MarginContainer.new()
	m.set_anchors_preset(Control.PRESET_TOP_WIDE)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_theme_constant_override("margin_left", 26)
	m.add_theme_constant_override("margin_right", 26)
	m.add_theme_constant_override("margin_top", 46)
	root.add_child(m)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(row)
	_pause_btn = Ui.icon_button("pause", Color(0.12, 0.12, 0.15, 0.85), 92)
	_pause_btn.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_pause_btn.pressed.connect(func(): pause_pressed.emit())
	row.add_child(_pause_btn)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(sp)
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 6)
	row.add_child(col)
	var srow := HBoxContainer.new()
	srow.alignment = BoxContainer.ALIGNMENT_END
	srow.add_theme_constant_override("separation", 10)
	srow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(srow)
	_mult_lbl = Ui.label("x1", 34, Ui.INK, "bold", HORIZONTAL_ALIGNMENT_CENTER)
	var mp := PanelContainer.new()
	var msb := Ui.panel_box(Ui.GOLD, 18, Ui.GOLD_DARK, 2)
	msb.content_margin_left = 12
	msb.content_margin_right = 12
	msb.content_margin_top = 2
	msb.content_margin_bottom = 2
	msb.shadow_size = 0
	mp.add_theme_stylebox_override("panel", msb)
	mp.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mp.add_child(_mult_lbl)
	srow.add_child(mp)
	_score_lbl = Ui.label("0", 64, Color.WHITE, "bold", HORIZONTAL_ALIGNMENT_RIGHT, 12)
	srow.add_child(_score_lbl)
	_dist_lbl = Ui.label("0 m", 30, Ui.CREAM, "bold", HORIZONTAL_ALIGNMENT_RIGHT, 8)
	col.add_child(_dist_lbl)
	var cb := Ui.coin_badge(36)
	(cb[0] as Control).size_flags_horizontal = Control.SIZE_SHRINK_END
	col.add_child(cb[0])
	_coin_lbl = cb[1]
	_coin_lbl.resized.connect(func(): _coin_lbl.pivot_offset = _coin_lbl.size * 0.5)
	var gb := Ui.gem_badge(32)
	_gem_box = gb[0]
	_gem_box.size_flags_horizontal = Control.SIZE_SHRINK_END
	_gem_box.visible = false
	col.add_child(_gem_box)
	_gem_lbl = gb[1]
	# Banner that slides down from the top for mission completions.
	_banner = Ui.panel(Color(0.06, 0.07, 0.09, 0.94), 24)
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.custom_minimum_size = Vector2(620, 0)
	_banner.position = Vector2(50, -200)
	var bv := VBoxContainer.new()
	bv.add_theme_constant_override("separation", 2)
	_banner.add_child(bv)
	bv.add_child(Ui.label("MISSION COMPLETE", 30, Ui.GOLD, "title", HORIZONTAL_ALIGNMENT_CENTER))
	_banner_lbl = Ui.label("", 28, Ui.CREAM, "bold", HORIZONTAL_ALIGNMENT_CENTER)
	_banner_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_banner_lbl.custom_minimum_size = Vector2(570, 0)
	bv.add_child(_banner_lbl)
	root.add_child(_banner)
	_banner.visible = false


func _build_power(root: Control) -> void:
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	box.offset_left = -190
	box.offset_right = 190
	box.offset_top = -170
	box.offset_bottom = -110
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 6)
	root.add_child(box)
	_power_lbl = Ui.label("", 30, Color.WHITE, "bold", HORIZONTAL_ALIGNMENT_CENTER, 8)
	box.add_child(_power_lbl)
	var back := Panel.new()
	back.custom_minimum_size = Vector2(380, 22)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0.55)
	sb.set_corner_radius_all(11)
	sb.border_color = Color(1, 1, 1, 0.5)
	sb.set_border_width_all(2)
	back.add_theme_stylebox_override("panel", sb)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	back.clip_contents = true
	box.add_child(back)
	_power_back = back
	_power_fill = ColorRect.new()
	_power_fill.position = Vector2(3, 3)
	_power_fill.size = Vector2(374, 16)
	_power_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	back.add_child(_power_fill)
	_power_box = box
	box.visible = false


func _build_head_start(root: Control) -> void:
	_head_btn = Ui.button("  HEAD START", Ui.GOLD, 34, Vector2(330, 96))
	_head_btn.icon = Ui.icon("fastForward")
	_head_btn.expand_icon = false
	_head_btn.add_theme_constant_override("icon_max_width", 44)
	_head_btn.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_head_btn.offset_left = -165
	_head_btn.offset_right = 165
	_head_btn.offset_top = -330
	_head_btn.offset_bottom = -234
	_head_btn.pressed.connect(func(): head_start_pressed.emit())
	root.add_child(_head_btn)
	_head_btn.visible = false


## Floating "+50 NEAR MISS!" text that rises from the runner and fades.
func popup(text: String, color: Color = Color(1.0, 0.86, 0.35)) -> void:
	var l := Ui.label(text, 40, color, "title", HORIZONTAL_ALIGNMENT_CENTER, 10)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_popup_root.add_child(l)
	var vp := get_viewport().get_visible_rect().size
	l.size = Vector2(520, 60)
	_popup_n = (_popup_n + 1) % 3
	l.position = Vector2((vp.x - 520.0) * 0.5, vp.y * 0.52 - _popup_n * 50.0)
	l.pivot_offset = Vector2(260, 30)
	l.scale = Vector2(0.5, 0.5)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(l, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "position:y", l.position.y - 150.0, 1.0).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "modulate:a", 0.0, 0.4).set_delay(0.6)
	tw.chain().tween_callback(l.queue_free)


func set_speed_lines(on: bool) -> void:
	_speed_lines.visible = on


## Streaks rushing out from the centre of the screen while boosting.
class SpeedLines extends Control:
	var _t := 0.0

	func _process(delta: float) -> void:
		if visible:
			_t += delta
			queue_redraw()

	func _draw() -> void:
		var c := size * Vector2(0.5, 0.42)
		var diag := size.length()
		for i in 34:
			var seed_v := float(i) * 12.9898
			var ang := fmod(seed_v * 7.31, TAU)
			var ph := fmod(_t * (1.6 + fmod(seed_v, 0.9)) + fmod(seed_v * 0.37, 1.0), 1.0)
			var r0 := diag * (0.22 + ph * 0.5)
			var r1 := r0 + diag * (0.06 + 0.1 * ph)
			var d := Vector2(cos(ang), sin(ang))
			draw_line(c + d * r0, c + d * r1, Color(1, 1, 1, 0.6 * sin(ph * PI)), 4.0 + ph * 6.0, true)


func show_head_start(count: int) -> void:
	_head_btn.text = "  HEAD START  x%d" % count
	_head_btn.visible = true
	_head_btn.pivot_offset = _head_btn.size * 0.5
	var tw := create_tween().set_loops(4)
	tw.tween_property(_head_btn, "scale", Vector2(1.06, 1.06), 0.35)
	tw.tween_property(_head_btn, "scale", Vector2.ONE, 0.35)


func hide_head_start() -> void:
	_head_btn.visible = false


func _build_hint(root: Control) -> void:
	_hint_lbl = Ui.label("", 52, Color.WHITE, "title", HORIZONTAL_ALIGNMENT_CENTER, 12)
	_hint_lbl.set_anchors_preset(Control.PRESET_CENTER)
	_hint_lbl.offset_left = -340
	_hint_lbl.offset_right = 340
	_hint_lbl.offset_top = -300
	_hint_lbl.offset_bottom = -220
	_hint_lbl.resized.connect(func(): _hint_lbl.pivot_offset = _hint_lbl.size * 0.5)
	root.add_child(_hint_lbl)
	_hint_lbl.visible = false


func _dim(root: Control) -> Control:
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.02, 0.04, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(dim)
	dim.visible = false
	return dim


func _card(parent: Control, width: float) -> VBoxContainer:
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(center)
	var p := Ui.panel(Color(0.08, 0.08, 0.11, 0.94), 34)
	p.custom_minimum_size = Vector2(width, 0)
	center.add_child(p)
	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 20)
	p.add_child(vb)
	return vb


func _build_pause(root: Control) -> void:
	_pause_panel = _dim(root)
	var vb := _card(_pause_panel, 560)
	vb.add_child(Ui.label("PAUSED", 72, Ui.GOLD, "title", HORIZONTAL_ALIGNMENT_CENTER, 10))
	var resume := Ui.button("RESUME", Ui.PLAY, 48, Vector2(460, 128), "right")
	resume.pressed.connect(func(): resume_pressed.emit())
	vb.add_child(resume)
	var restart := Ui.button("RESTART", Ui.TEAL, 40, Vector2(460, 112), "return")
	restart.pressed.connect(func(): restart_pressed.emit())
	vb.add_child(restart)
	var home := Ui.button("HOME", Ui.STONE, 40, Vector2(460, 112), "home")
	home.pressed.connect(func(): menu_pressed.emit())
	vb.add_child(home)


func _stat_row(parent: Control, icon_text: String, value_size: int) -> Label:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)
	var key_lbl := Ui.label(icon_text, 32, Color(1, 1, 1, 0.7), "bold")
	key_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(key_lbl)
	var v := Ui.label("0", value_size, Color.WHITE, "bold", HORIZONTAL_ALIGNMENT_RIGHT)
	row.add_child(v)
	return v


func _build_over(root: Control) -> void:
	_over_panel = _dim(root)
	var vb := _card(_over_panel, 600)
	_over_card = vb.get_parent()
	_over_cause = Ui.label("", 34, Color(1.0, 0.55, 0.45), "bold", HORIZONTAL_ALIGNMENT_CENTER)
	_over_cause.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_over_cause)
	vb.add_child(Ui.label("SCORE", 30, Color(1, 1, 1, 0.7), "title", HORIZONTAL_ALIGNMENT_CENTER))
	_over_score = Ui.label("0", 96, Ui.GOLD, "bold", HORIZONTAL_ALIGNMENT_CENTER, 12)
	vb.add_child(_over_score)
	_over_best = Ui.label("", 32, Ui.CREAM, "bold", HORIZONTAL_ALIGNMENT_CENTER)
	vb.add_child(_over_best)
	var stats := VBoxContainer.new()
	stats.add_theme_constant_override("separation", 6)
	vb.add_child(stats)
	_over_dist = _stat_row(stats, "Distance", 40)
	_over_coins = _stat_row(stats, "Coins", 40)
	_over_missions = VBoxContainer.new()
	_over_missions.add_theme_constant_override("separation", 4)
	vb.add_child(_over_missions)
	_over_level = Ui.label("", 34, Color(0.55, 1.0, 0.55), "title", HORIZONTAL_ALIGNMENT_CENTER, 6)
	_over_level.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_over_level)
	_revive_btn = Ui.button("SAVE ME", Ui.TEAL, 42, Vector2(500, 120), "")
	_revive_btn.pressed.connect(func(): revive_pressed.emit())
	vb.add_child(_revive_btn)
	var again := Ui.button("PLAY AGAIN", Ui.PLAY, 48, Vector2(500, 132), "return")
	again.pressed.connect(func(): restart_pressed.emit())
	vb.add_child(again)
	var home := Ui.button("HOME", Ui.STONE, 38, Vector2(500, 104), "home")
	home.pressed.connect(func(): menu_pressed.emit())
	vb.add_child(home)


func update_run(distance: int, score: int, coins: int, power_text: String, power_frac: float) -> void:
	_score_lbl.text = MenuScreen._fmt(score)
	_dist_lbl.text = "%s m" % MenuScreen._fmt(distance)
	if coins != _shown_coins:
		_shown_coins = coins
		_coin_pulse = 1.0
	_coin_lbl.text = MenuScreen._fmt(coins)
	_power_box.visible = power_text != ""
	if power_text != "":
		_power_lbl.text = power_text
		var c: Color = POWER_COLORS.get(power_text, Color.WHITE)
		_power_fill.color = c
		_power_fill.size.x = maxf(0.0, (_power_back.size.x - 6.0) * clampf(power_frac, 0.0, 1.0))


func _build_tutorial(root: Control) -> void:
	_tut = Control.new()
	_tut.set_anchors_preset(Control.PRESET_FULL_RECT)
	_tut.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_tut)
	var band := ColorRect.new()
	band.color = Color(0.02, 0.02, 0.05, 0.55)
	band.set_anchors_preset(Control.PRESET_HCENTER_WIDE)
	band.offset_top = -40
	band.offset_bottom = 300
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tut.add_child(band)
	_tut_lbl = Ui.label("", 58, Ui.GOLD, "title", HORIZONTAL_ALIGNMENT_CENTER, 12)
	_tut_lbl.set_anchors_preset(Control.PRESET_HCENTER_WIDE)
	_tut_lbl.offset_top = 150
	_tut_lbl.offset_bottom = 230
	_tut.add_child(_tut_lbl)
	_tut_sub = Ui.label("", 30, Ui.CREAM, "bold", HORIZONTAL_ALIGNMENT_CENTER, 8)
	_tut_sub.set_anchors_preset(Control.PRESET_HCENTER_WIDE)
	_tut_sub.offset_top = 225
	_tut_sub.offset_bottom = 280
	_tut.add_child(_tut_sub)
	_tut.visible = false
	_toast = Ui.label("", 56, Ui.GOLD, "title", HORIZONTAL_ALIGNMENT_CENTER, 12)
	_toast.set_anchors_preset(Control.PRESET_HCENTER_WIDE)
	_toast.offset_top = -260
	_toast.offset_bottom = -170
	_toast.visible = false
	root.add_child(_toast)


## Show the coaching card: big instruction, why, and arrows sliding the way to swipe.
func set_multiplier(m: int) -> void:
	_mult_lbl.text = "x%d" % m


func set_gems(n: int) -> void:
	_gem_box.visible = n > 0
	_gem_lbl.text = str(n)


## Slide a "MISSION COMPLETE" banner down from the top, hold, slide back up.
## Big reward reveal in the middle of the screen (mystery box): the card pops in, the reward
## line lands a beat later, and both drift up and fade while the run carries on.
func reward_card(title: String, text: String, color: Color, icon_name: String = "star") -> void:
	var card := Ui.panel(Color(0.1, 0.08, 0.04, 0.92), 30)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(card)
	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 6)
	card.add_child(vb)
	vb.add_child(Ui.label(title, 30, Ui.GOLD, "title", HORIZONTAL_ALIGNMENT_CENTER))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	vb.add_child(row)
	var ic := TextureRect.new()
	ic.texture = Ui.icon(icon_name)
	ic.custom_minimum_size = Vector2(56, 56)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.modulate = color
	row.add_child(ic)
	var lbl := Ui.label(text, 40, color, "bold", HORIZONTAL_ALIGNMENT_CENTER)
	lbl.modulate.a = 0.0
	row.add_child(lbl)
	var vp := get_viewport().get_visible_rect().size
	card.size = card.get_combined_minimum_size()
	card.pivot_offset = card.size * 0.5
	card.position = Vector2((vp.x - card.size.x) * 0.5, vp.y * 0.3)
	card.scale = Vector2(0.2, 0.2)
	ic.pivot_offset = Vector2(28, 28)
	var tw := create_tween().set_ignore_time_scale(true)
	tw.tween_property(card, "scale", Vector2(1.12, 1.12), 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(card, "scale", Vector2.ONE, 0.1)
	tw.tween_property(ic, "rotation", TAU, 0.35).set_trans(Tween.TRANS_CUBIC)
	tw.parallel().tween_property(lbl, "modulate:a", 1.0, 0.2)
	tw.tween_interval(1.3)
	tw.tween_property(card, "position:y", vp.y * 0.22, 0.35)
	tw.parallel().tween_property(card, "modulate:a", 0.0, 0.35)
	tw.tween_callback(card.queue_free)


func mission_banner(text: String) -> void:
	_banner_lbl.text = text
	_banner.visible = true
	var vp := get_viewport().get_visible_rect().size
	_banner.size = Vector2.ZERO
	_banner.size = _banner.get_combined_minimum_size()
	var x := (vp.x - _banner.size.x) * 0.5
	_banner.position = Vector2(x, -_banner.size.y - 20)
	var tw := create_tween().set_ignore_time_scale(true)
	tw.tween_property(_banner, "position:y", 250.0, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(2.2)
	tw.tween_property(_banner, "position:y", -_banner.size.y - 20, 0.3)
	tw.tween_callback(func(): _banner.visible = false)


## Mission list on the game-over card, plus the level-up line if all three were finished.
func set_over_missions(reward: Dictionary) -> void:
	for c in _over_missions.get_children():
		c.queue_free()
	var shown: Array = reward.get("finished", Profile.missions)
	for m in shown:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var ic := TextureRect.new()
		ic.texture = Ui.icon("checkmark" if bool(m.done) else "star")
		ic.custom_minimum_size = Vector2(30, 30)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.modulate = Color(0.55, 1.0, 0.55) if bool(m.done) else Color(1, 1, 1, 0.45)
		row.add_child(ic)
		var t := Ui.label(Missions.text(m), 24, Ui.CREAM if bool(m.done) else Color(1, 1, 1, 0.7), "normal")
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_child(t)
		var pr := Ui.label("%d/%d" % [int(m.progress), int(m.target)] if not bool(m.done) else "DONE", 24,
			Ui.GOLD if bool(m.done) else Ui.CREAM, "bold", HORIZONTAL_ALIGNMENT_RIGHT)
		row.add_child(pr)
		_over_missions.add_child(row)
	if reward.has("level"):
		var extra := "  +%d gem" % int(reward.gems) if int(reward.gems) > 0 else ""
		_over_level.text = "LEVEL UP!  Now x%d   +%s coins%s" % [int(reward.level), MenuScreen._fmt(int(reward.coins)), extra]
		_over_level.visible = true
	else:
		_over_level.visible = false


func show_tutorial(text: String, sub: String, dirs: Array) -> void:
	for pair in _tut_arrows:
		(pair[0] as Node).queue_free()
	_tut_arrows.clear()
	_tut_lbl.text = text
	_tut_sub.text = sub
	var vp := get_viewport().get_visible_rect().size
	var centre := Vector2(vp.x * 0.5, vp.y * 0.5 + 70.0)
	for d in dirs:
		var dir: Vector2 = d
		var tr := TextureRect.new()
		tr.texture = Ui.icon("right")
		tr.custom_minimum_size = Vector2(110, 110)
		tr.size = Vector2(110, 110)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.pivot_offset = Vector2(55, 55)
		tr.rotation = dir.angle()
		tr.modulate = Ui.GOLD
		var home := centre - Vector2(55, 55) + dir * (60.0 if dirs.size() > 1 else 0.0) - dir * 35.0
		tr.set_meta("home", home)
		tr.position = home
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_tut.add_child(tr)
		_tut_arrows.append([tr, dir])
	_tut.visible = true
	_tut.modulate.a = 0.0
	create_tween().set_ignore_time_scale(true).tween_property(_tut, "modulate:a", 1.0, 0.15)


func hide_tutorial() -> void:
	_tut.visible = false


## Short centred message that pops in and fades out (e.g. "NICE!").
func toast(text: String) -> void:
	_toast.text = text
	_toast.visible = true
	_toast.modulate.a = 1.0
	_toast.pivot_offset = Vector2(_toast.size.x * 0.5, 45)
	_toast.scale = Vector2(0.6, 0.6)
	var tw := create_tween().set_ignore_time_scale(true)
	tw.tween_property(_toast, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(0.7)
	tw.tween_property(_toast, "modulate:a", 0.0, 0.35)
	tw.tween_callback(func(): _toast.visible = false)


func show_hint(text: String) -> void:
	_hint_lbl.visible = text != ""
	_hint_lbl.text = text


## Big text naming what killed the runner, shown the moment it happens.
func show_cause(text: String) -> void:
	_cause_lbl.text = text.to_upper() + "!"
	_cause_lbl.visible = true
	_cause_lbl.pivot_offset = _cause_lbl.size * 0.5
	_cause_lbl.scale = Vector2(1.6, 1.6)
	_cause_lbl.modulate.a = 0.0
	var tw := create_tween().set_ignore_time_scale(true)
	tw.set_parallel(true)
	tw.tween_property(_cause_lbl, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(_cause_lbl, "modulate:a", 1.0, 0.15)


func flash(c: Color) -> void:
	_flash.color = c
	var tw := create_tween()
	tw.tween_property(_flash, "color:a", 0.0, 0.35)


func show_pause(on: bool) -> void:
	_pause_panel.visible = on
	_pause_btn.visible = not on
	if on:
		Ui.pop_in(_pause_panel.get_child(0).get_child(0))


func show_over(score: int, best: int, distance: int, coins_run: int, cause: String,
		can_revive: bool, cost: int) -> void:
	_cause_lbl.visible = false
	_over_panel.visible = true
	_pause_btn.visible = false
	_power_box.visible = false
	_hint_lbl.visible = false
	_over_cause.text = cause
	_over_dist.text = "%s m" % MenuScreen._fmt(distance)
	_over_coins.text = MenuScreen._fmt(coins_run)
	if score >= best and score > 0:
		_over_best.text = "NEW BEST!"
		_over_best.add_theme_color_override("font_color", Color(0.55, 1.0, 0.55))
	else:
		_over_best.text = "Best  %s" % MenuScreen._fmt(best)
		_over_best.add_theme_color_override("font_color", Ui.CREAM)
	_revive_btn.visible = can_revive
	_revive_btn.text = "SAVE ME   %d gem%s" % [cost, "" if cost == 1 else "s"]
	Ui.pop_in(_over_card)
	# Count the score up.
	_over_score.text = "0"
	var tw := create_tween()
	tw.tween_method(func(v: float): _over_score.text = MenuScreen._fmt(int(v)), 0.0, float(score), 0.9) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func hide_over() -> void:
	_over_panel.visible = false
	_cause_lbl.visible = false
	_pause_btn.visible = true
