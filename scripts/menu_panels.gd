class_name MenuPanels
extends Control
## Pop-up panels on the home screen: missions, daily reward, spin wheel, shop, leaderboard,
## settings and stats. Each panel is rebuilt when opened so it always shows current numbers.
## Emits `changed` whenever coins, gems or the selection may have changed.

signal changed

const DAILY := [
	{"coins": 100}, {"coins": 200}, {"gems": 1}, {"coins": 400},
	{"head_starts": 1}, {"coins": 800}, {"gems": 3},
]
const SPIN := [
	{"coins": 50, "w": 22.0}, {"coins": 250, "w": 12.0}, {"gems": 1, "w": 5.0}, {"coins": 100, "w": 20.0},
	{"head_starts": 1, "w": 8.0}, {"coins": 500, "w": 6.0}, {"coins": 150, "w": 24.0}, {"gems": 2, "w": 3.0},
]
const UPGRADES := [
	["magnet", "Magnet", "Pulls in coins for longer", [300, 800, 1800, 4000, 9000]],
	["boost", "Speed Boost", "Dash ahead for longer", [300, 800, 1800, 4000, 9000]],
	["shield", "Shield", "Protects you for longer", [300, 800, 1800, 4000, 9000]],
	["coin_value", "Coin Value", "Chance each coin counts double", [500, 1500, 3500, 8000, 15000]],
]
const HEAD_START_COST := 750
const GEM_COST := 1500

var _open: Control = null


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func close() -> void:
	if _open != null and is_instance_valid(_open):
		_open.queue_free()
	_open = null


func is_open() -> bool:
	return _open != null and is_instance_valid(_open) and _open.visible


func _new(title: String, width: float = 640.0) -> VBoxContainer:
	close()
	var m := Ui.modal(self, title, width)
	_open = m[0]
	Ui.show_modal(_open)
	return m[1]


func _close_button(vb: VBoxContainer, text: String = "CLOSE") -> Button:
	var b := Ui.button(text, Ui.STONE, 36, Vector2(360, 96), "")
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(close)
	vb.add_child(b)
	return b


static func reward_text(r: Dictionary) -> String:
	if r.has("coins"):
		return "%s coins" % MenuScreen._fmt(int(r.coins))
	if r.has("gems"):
		return "%d gem%s" % [int(r.gems), "" if int(r.gems) == 1 else "s"]
	if r.has("head_starts"):
		return "Head Start"
	return ""


static func give(r: Dictionary) -> void:
	Profile.coins += int(r.get("coins", 0))
	Profile.gems += int(r.get("gems", 0))
	Profile.head_starts += int(r.get("head_starts", 0))
	Profile.save()


# ---------------------------------------------------------------- missions

func open_missions() -> void:
	var vb := _new("MISSIONS")
	var lvl := Ui.label("Level %d   ·   Score x%d" % [Profile.mission_level, Missions.multiplier()], 32, Ui.CREAM,
		"bold", HORIZONTAL_ALIGNMENT_CENTER)
	vb.add_child(lvl)
	var sub := Ui.label("Finish all three to raise your score multiplier", 24, Color(1, 1, 1, 0.65), "normal",
		HORIZONTAL_ALIGNMENT_CENTER)
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(sub)
	# Daily challenge (M9): one per day, the same for everyone.
	var dc := Progress.daily()
	var dcard := Ui.panel(Color(0.2, 0.15, 0.05, 1.0), 20)
	vb.add_child(dcard)
	var dcol := VBoxContainer.new()
	dcard.add_child(dcol)
	dcol.add_child(Ui.label("DAILY CHALLENGE", 24, Ui.GOLD, "title"))
	var dt := Ui.label(str(dc.text), 28, Ui.CREAM, "bold")
	dt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dcol.add_child(dt)
	dcol.add_child(Ui.label("DONE - come back tomorrow" if Progress.daily_done() else
		"Reward: %d gems + %d coins" % [Progress.DAILY_GEMS, Progress.DAILY_COINS], 22, Color(1, 1, 1, 0.7), "normal"))
	for m in Profile.missions:
		var card := Ui.panel(Color(0.13, 0.13, 0.17, 1.0), 20)
		vb.add_child(card)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)
		card.add_child(row)
		var ic := TextureRect.new()
		ic.texture = Ui.icon("checkmark" if bool(m.done) else "target")
		ic.custom_minimum_size = Vector2(48, 48)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.modulate = Color(0.55, 1.0, 0.55) if bool(m.done) else Ui.GOLD
		row.add_child(ic)
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(col)
		var t := Ui.label(Missions.text(m), 28, Ui.CREAM, "bold")
		t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		col.add_child(t)
		var bar := ProgressBar.new()
		bar.max_value = float(m.target)
		bar.value = float(m.progress)
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0, 16)
		var bg := StyleBoxFlat.new()
		bg.bg_color = Color(0, 0, 0, 0.5)
		bg.set_corner_radius_all(8)
		var fg := StyleBoxFlat.new()
		fg.bg_color = Color(0.45, 0.9, 0.45) if bool(m.done) else Ui.GOLD
		fg.set_corner_radius_all(8)
		bar.add_theme_stylebox_override("background", bg)
		bar.add_theme_stylebox_override("fill", fg)
		col.add_child(bar)
		var pr := Ui.label("DONE" if bool(m.done) else "%s / %s" % [MenuScreen._fmt(int(m.progress)),
			MenuScreen._fmt(int(m.target))], 22, Color(1, 1, 1, 0.7), "normal")
		col.add_child(pr)
	_close_button(vb)


# ---------------------------------------------------------------- daily reward

func daily_available() -> bool:
	return Profile.daily_last != Profile.today()


func open_daily() -> void:
	var vb := _new("DAILY REWARD", 680)
	var today := Profile.today()
	var claimable := daily_available()
	# Streak continues only if yesterday was claimed.
	var day_idx := 0
	if Profile.daily_last == today:
		day_idx = posmod(Profile.daily_streak - 1, 7)
	elif Profile.daily_last == today - 1:
		day_idx = Profile.daily_streak % 7
	var sub := Ui.label("Come back every day for bigger rewards", 24, Color(1, 1, 1, 0.7), "normal",
		HORIZONTAL_ALIGNMENT_CENTER)
	vb.add_child(sub)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vb.add_child(grid)
	for i in 7:
		var past := i < day_idx or (i == day_idx and not claimable)
		var now := i == day_idx and claimable
		var col := Color(0.13, 0.13, 0.17, 1.0)
		if now:
			col = Color(0.35, 0.26, 0.06, 1.0)
		var tile := PanelContainer.new()
		var sb := Ui.panel_box(col, 18, Ui.GOLD if now else Color(1, 1, 1, 0.12), 3 if now else 2)
		sb.shadow_size = 0
		tile.add_theme_stylebox_override("panel", sb)
		tile.custom_minimum_size = Vector2(140, 150)
		grid.add_child(tile)
		var tv := VBoxContainer.new()
		tv.alignment = BoxContainer.ALIGNMENT_CENTER
		tile.add_child(tv)
		tv.add_child(Ui.label("DAY %d" % (i + 1), 22, Ui.GOLD if now else Ui.CREAM, "title", HORIZONTAL_ALIGNMENT_CENTER))
		var r: Dictionary = DAILY[i]
		var ic: Control = Ui.gem_icon(46) if r.has("gems") else Ui.coin_icon(46)
		if r.has("head_starts"):
			var hs := TextureRect.new()
			hs.texture = Ui.icon("fastForward") if ResourceLoader.exists("res://assets/icons/fastForward.png") else Ui.icon("right")
			hs.custom_minimum_size = Vector2(46, 46)
			hs.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			hs.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			hs.modulate = Color(1.0, 0.7, 0.2)
			ic = hs
		ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		tv.add_child(ic)
		var amt := Ui.label(reward_text(r), 20, Ui.CREAM, "bold", HORIZONTAL_ALIGNMENT_CENTER)
		tv.add_child(amt)
		if past:
			tile.modulate = Color(1, 1, 1, 0.45)
			var ck := Ui.label("CLAIMED", 16, Color(0.55, 1.0, 0.55), "bold", HORIZONTAL_ALIGNMENT_CENTER)
			tv.add_child(ck)
	if claimable:
		var claim := Ui.button("CLAIM  %s" % reward_text(DAILY[day_idx]), Ui.PLAY, 38, Vector2(520, 116), "")
		claim.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		claim.pressed.connect(func():
			Profile.daily_streak = (day_idx + 1)
			Profile.daily_last = today
			give(DAILY[day_idx])
			Sfx.play("purchase")
			changed.emit()
			open_daily())
		vb.add_child(claim)
	else:
		vb.add_child(Ui.label("Next reward tomorrow", 28, Ui.CREAM, "bold", HORIZONTAL_ALIGNMENT_CENTER))
	_close_button(vb)


# ---------------------------------------------------------------- spin wheel

func spin_available() -> bool:
	return Profile.spin_last != Profile.today()


func open_spin() -> void:
	var vb := _new("LUCKY SPIN", 660)
	var wheel_box := Control.new()
	wheel_box.custom_minimum_size = Vector2(560, 560)
	wheel_box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vb.add_child(wheel_box)
	var wheel := Wheel.new()
	wheel.slices = SPIN
	wheel.size = Vector2(520, 520)
	wheel.position = Vector2(20, 30)
	wheel.pivot_offset = Vector2(260, 260)
	wheel_box.add_child(wheel)
	var pointer := Pointer.new()
	pointer.size = Vector2(60, 60)
	pointer.position = Vector2(250, 0)
	wheel_box.add_child(pointer)
	var result := Ui.label("One free spin every day", 30, Ui.CREAM, "bold", HORIZONTAL_ALIGNMENT_CENTER)
	vb.add_child(result)
	var spin := Ui.button("SPIN!" if spin_available() else "COME BACK TOMORROW", Ui.PLAY if spin_available() else Ui.STONE,
		40, Vector2(520, 116), "")
	spin.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	spin.disabled = not spin_available()
	vb.add_child(spin)
	var close_b := _close_button(vb)
	spin.pressed.connect(func():
		if not spin_available():
			return
		spin.disabled = true
		close_b.disabled = true
		Profile.spin_last = Profile.today()
		Profile.save()
		var idx := _pick_spin()
		# Land the chosen slice under the pointer at the top after several full turns.
		var slice := TAU / SPIN.size()
		var target := -(float(idx) + 0.5) * slice + randf_range(-0.3, 0.3) * slice
		var final_rot := TAU * 6.0 + target
		wheel.rotation = 0.0
		var tw := wheel.create_tween()
		tw.tween_property(wheel, "rotation", final_rot, 4.2).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
		var ticks := wheel.create_tween()
		for i in 18:
			ticks.tween_callback(func(): Sfx.play("click", randf_range(0.95, 1.1)))
			ticks.tween_interval(0.06 + 0.012 * i * i * 0.5 / 4.0)
		tw.tween_callback(func():
			give(SPIN[idx])
			Sfx.play("newbest")
			Profile.vibrate(80)
			result.text = "You won  %s!" % reward_text(SPIN[idx])
			result.add_theme_color_override("font_color", Ui.GOLD)
			spin.text = "COME BACK TOMORROW"
			close_b.disabled = false
			changed.emit()))


func _pick_spin() -> int:
	var total := 0.0
	for s in SPIN:
		total += float(s.w)
	var r := randf() * total
	for i in SPIN.size():
		r -= float(SPIN[i].w)
		if r <= 0.0:
			return i
	return 0


class Wheel extends Control:
	var slices: Array = []

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.5
		var n := slices.size()
		var cols := [Color(0.78, 0.2, 0.14), Color(0.95, 0.68, 0.15), Color(0.1, 0.5, 0.58), Color(0.32, 0.6, 0.22)]
		draw_circle(c, r, Color(0.35, 0.22, 0.05))
		for i in n:
			# Slice i spans clockwise from straight up.
			var a0 := -PI * 0.5 + TAU * i / n
			var a1 := -PI * 0.5 + TAU * (i + 1) / n
			var pts := PackedVector2Array([c])
			for k in 17:
				var a := lerpf(a0, a1, k / 16.0)
				pts.append(c + Vector2(cos(a), sin(a)) * (r - 12.0))
			draw_colored_polygon(pts, cols[i % cols.size()])
			draw_line(c, c + Vector2(cos(a0), sin(a0)) * (r - 12.0), Color(0.2, 0.12, 0.03), 4.0, true)
			var mid := (a0 + a1) * 0.5
			var p := c + Vector2(cos(mid), sin(mid)) * r * 0.62
			var txt := MenuPanels.reward_text(slices[i])
			var f := Ui.font("bold")
			# Keep the text upright: slices in the lower half are read the other way round.
			var rot := mid + PI * 0.5 if sin(mid) <= 0.05 else mid - PI * 0.5
			draw_set_transform(p, rot, Vector2.ONE)
			var fs := 26 if txt.length() <= 8 else 22
			var w := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			draw_string_outline(f, Vector2(-w * 0.5, 9), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 6, Color(0, 0, 0, 0.7))
			draw_string(f, Vector2(-w * 0.5, 9), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		draw_arc(c, r - 6.0, 0, TAU, 96, Ui.GOLD, 12.0, true)
		for i in 24:
			var a := TAU * i / 24.0
			draw_circle(c + Vector2(cos(a), sin(a)) * (r - 6.0), 5.0, Color(1, 0.95, 0.75))
		draw_circle(c, r * 0.14, Ui.GOLD)
		draw_circle(c, r * 0.09, Color(0.55, 0.33, 0.04))


class Pointer extends Control:
	func _draw() -> void:
		var w := size.x
		draw_colored_polygon(PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w * 0.5, size.y)]), Color.WHITE)
		draw_polyline(PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w * 0.5, size.y), Vector2(0, 0)]),
			Color(0.2, 0.12, 0.03), 4.0, true)


# ---------------------------------------------------------------- shop

func open_shop() -> void:
	var vb := _new("SHOP", 680)
	var bal := HBoxContainer.new()
	bal.alignment = BoxContainer.ALIGNMENT_CENTER
	bal.add_theme_constant_override("separation", 16)
	vb.add_child(bal)
	var cb := Ui.coin_badge(32)
	(cb[1] as Label).text = MenuScreen._fmt(Profile.coins)
	bal.add_child(cb[0])
	var gb := Ui.gem_badge(32)
	(gb[1] as Label).text = str(Profile.gems)
	bal.add_child(gb[0])
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 760)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 12)
	scroll.add_child(list)
	list.add_child(Ui.label("UPGRADES", 30, Ui.GOLD, "title"))
	for u in UPGRADES:
		var key: String = u[0]
		var lvl := int(Profile.upgrades.get(key, 0))
		var costs: Array = u[3]
		var detail: String = u[2]
		if key == "coin_value":
			detail += "  (%d%%)" % (lvl * 10)
		elif key != "":
			detail += "  (%d s)" % int(Profile.power_time(key))
		var cost: int = costs[lvl] if lvl < costs.size() else -1
		list.add_child(_shop_row(str(u[1]), detail, lvl, costs.size(), cost, func():
			if cost > 0 and Profile.spend_coins(cost):
				Profile.upgrades[key] = lvl + 1
				Profile.save()
				Sfx.play("purchase")
				changed.emit()
				open_shop()
			else:
				Sfx.play("denied")))
	list.add_child(Ui.label("ITEMS", 30, Ui.GOLD, "title"))
	list.add_child(_shop_row("Head Start", "Tap at the start of a run to dash ahead (owned: %d)" % Profile.head_starts,
		-1, 0, HEAD_START_COST, func():
			if Profile.spend_coins(HEAD_START_COST):
				Profile.head_starts += 1
				Profile.save()
				Sfx.play("purchase")
				changed.emit()
				open_shop()
			else:
				Sfx.play("denied")))
	list.add_child(_shop_row("Gem", "Gems pay for Save Me (owned: %d)" % Profile.gems, -1, 0, GEM_COST, func():
		if Profile.spend_coins(GEM_COST):
			Profile.gems += 1
			Profile.save()
			Sfx.play("purchase")
			changed.emit()
			open_shop()
		else:
			Sfx.play("denied")))
	_close_button(vb)


func _shop_row(title: String, detail: String, lvl: int, max_lvl: int, cost: int, buy: Callable) -> Control:
	var card := Ui.panel(Color(0.13, 0.13, 0.17, 1.0), 20)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	card.add_child(row)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(col)
	col.add_child(Ui.label(title, 30, Ui.CREAM, "bold"))
	var d := Ui.label(detail, 22, Color(1, 1, 1, 0.65), "normal")
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(d)
	if max_lvl > 0:
		var pips := HBoxContainer.new()
		pips.add_theme_constant_override("separation", 6)
		for i in max_lvl:
			var pip := ColorRect.new()
			pip.custom_minimum_size = Vector2(44, 12)
			pip.color = Ui.GOLD if i < lvl else Color(1, 1, 1, 0.15)
			pips.add_child(pip)
		col.add_child(pips)
	var b: Button
	if cost < 0:
		b = Ui.button("MAX", Ui.STONE, 28, Vector2(170, 90), "")
		b.disabled = true
	else:
		b = Ui.button(MenuScreen._fmt(cost), Ui.TEAL, 28, Vector2(170, 90), "")
		b.disabled = Profile.coins < cost
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(buy)
	row.add_child(b)
	return card


# ---------------------------------------------------------------- leaderboard

func open_leaderboard() -> void:
	var vb := _new("TOP RUNS")
	if Profile.leaderboard.is_empty():
		vb.add_child(Ui.label("No runs yet. Go set a record!", 28, Ui.CREAM, "bold", HORIZONTAL_ALIGNMENT_CENTER))
	var today := Profile.today()
	for i in Profile.leaderboard.size():
		var e: Dictionary = Profile.leaderboard[i]
		var card := Ui.panel(Color(0.18, 0.15, 0.06, 1.0) if i == 0 else Color(0.13, 0.13, 0.17, 1.0), 18)
		vb.add_child(card)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)
		card.add_child(row)
		var medal_cols := [Ui.GOLD, Color(0.82, 0.84, 0.9), Color(0.85, 0.55, 0.3)]
		var rank := Ui.label("#%d" % (i + 1), 34, medal_cols[i] if i < 3 else Ui.CREAM, "title")
		rank.custom_minimum_size = Vector2(80, 0)
		row.add_child(rank)
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(col)
		col.add_child(Ui.label(MenuScreen._fmt(int(e.score)), 34, Color.WHITE, "bold"))
		var days := today - int(e.get("day", today))
		var when := "Today" if days <= 0 else ("Yesterday" if days == 1 else "%d days ago" % days)
		var wname := "" if not e.has("world") else "  ·  " + str(Worlds.get_world(int(e.world)).name)
		col.add_child(Ui.label("%s m  ·  %s coins  ·  %s%s" % [MenuScreen._fmt(int(e.distance)),
			MenuScreen._fmt(int(e.coins)), when, wname], 22, Color(1, 1, 1, 0.65), "normal"))
	_close_button(vb)


# ---------------------------------------------------------------- settings and stats

func open_settings() -> void:
	var vb := _new("SETTINGS")
	vb.add_child(_toggle_row("Sound effects", Profile.sound_on, func(on: bool):
		Profile.sound_on = on
		Profile.save()))
	vb.add_child(_toggle_row("Music", Profile.music_on, func(on: bool):
		Profile.music_on = on
		Profile.save()
		Sfx.apply_volume()))
	vb.add_child(_toggle_row("Vibration", Profile.haptics_on, func(on: bool):
		Profile.haptics_on = on
		Profile.save()
		Profile.vibrate(40)))
	vb.add_child(_toggle_row("Tilt to steer", Profile.tilt_on, func(on: bool):
		Profile.tilt_on = on
		Profile.save()))
	vb.add_child(Ui.label("Graphics", 30, Ui.CREAM, "bold"))
	vb.add_child(_toggle_row("Auto (adapts to your phone)", Profile.quality_auto, func(on: bool):
		Profile.quality_auto = on
		Profile.save()
		open_settings()))
	var q := HBoxContainer.new()
	q.add_theme_constant_override("separation", 8)
	vb.add_child(q)
	var names := ["HIGH", "MEDIUM", "LOW", "LOWEST"]
	for i in 4:
		var b := Ui.button(names[i], Ui.TEAL if Profile.quality == i else Ui.STONE, 24, Vector2(140, 80), "")
		var lvl := i
		b.pressed.connect(func():
			Profile.quality = lvl
			Profile.quality_auto = false    # picked by hand: keep it
			Profile.save()
			changed.emit()
			open_settings())
		q.add_child(b)
	var note := Ui.label("Lower settings run smoother on older phones. With Auto on, the game steps quality down if it stutters and back up when it runs smoothly. Picking a level turns Auto off.",
		20, Color(1, 1, 1, 0.55), "normal")
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(note)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_child(row)
	var stats_b := Ui.button("STATS", Ui.STONE, 28, Vector2(180, 90), "")
	stats_b.pressed.connect(open_stats)
	row.add_child(stats_b)
	var tut := Ui.button("TUTORIAL", Ui.STONE, 28, Vector2(200, 90), "")
	tut.pressed.connect(func():
		Profile.tutorial_done = false
		Profile.save()
		Sfx.play("power")
		tut.text = "ON NEXT RUN")
	row.add_child(tut)
	var cred := Ui.button("CREDITS", Ui.STONE, 28, Vector2(190, 90), "")
	cred.pressed.connect(open_credits)
	row.add_child(cred)
	_close_button(vb)


func _toggle_row(title: String, on: bool, apply: Callable) -> Control:
	var row := HBoxContainer.new()
	row.add_child(Ui.label(title, 32, Ui.CREAM, "bold"))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(sp)
	var b := Ui.button("ON" if on else "OFF", Ui.TEAL if on else Ui.STONE, 28, Vector2(150, 80), "")
	var state := [on]
	b.pressed.connect(func():
		state[0] = not state[0]
		apply.call(state[0])
		b.text = "ON" if state[0] else "OFF"
		for st in ["normal", "hover"]:
			var sb: StyleBoxFlat = b.get_theme_stylebox(st)
			sb.bg_color = Ui.TEAL if state[0] else Ui.STONE
			sb.border_color = sb.bg_color.darkened(0.42))
	row.add_child(b)
	return row


## A scrolling list inside a panel, for content taller than the screen.
func _scroll_list(vb: VBoxContainer, height: float = 760.0) -> VBoxContainer:
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(0, height)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(sc)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 10)
	sc.add_child(list)
	return list


func open_achievements() -> void:
	var outer := _new("ACHIEVEMENTS")
	var got := Progress.earned()
	outer.add_child(Ui.label("%d of %d earned" % [got.size(), Progress.ACHIEVEMENTS.size()], 26,
		Color(1, 1, 1, 0.7), "normal", HORIZONTAL_ALIGNMENT_CENTER))
	var vb := _scroll_list(outer)
	for a in Progress.ACHIEVEMENTS:
		var done: bool = got.has(a[0])
		var card := Ui.panel(Color(0.12, 0.2, 0.12, 1.0) if done else Color(0.13, 0.13, 0.17, 1.0), 16)
		vb.add_child(card)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		card.add_child(row)
		var ic := TextureRect.new()
		ic.texture = Ui.icon("trophy" if done else "locked")
		ic.custom_minimum_size = Vector2(44, 44)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.modulate = Ui.GOLD if done else Color(1, 1, 1, 0.4)
		row.add_child(ic)
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(col)
		col.add_child(Ui.label(str(a[1]), 26, Ui.CREAM, "bold"))
		var d := Ui.label("%s  ·  %s / %s  ·  +%d gems" % [a[2], MenuScreen._fmt(Progress.progress_of(a)),
			MenuScreen._fmt(int(a[5])), a[6]], 20, Color(1, 1, 1, 0.65), "normal")
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		col.add_child(d)
	_close_button(outer)


func open_stats() -> void:
	var vb := _new("STATS")
	var ach := Ui.button("ACHIEVEMENTS", Ui.TEAL, 30, Vector2(480, 90), "trophy")
	ach.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	ach.pressed.connect(func(): open_achievements())
	vb.add_child(ach)
	var rows := [
		["Runs", MenuScreen._fmt(Profile.stat("runs"))],
		["Best score", MenuScreen._fmt(Profile.best_score)],
		["Longest run", "%s m" % MenuScreen._fmt(Profile.best_distance)],
		["Total distance", "%s m" % MenuScreen._fmt(Profile.stat("distance"))],
		["Coins collected", MenuScreen._fmt(Profile.stat("coins"))],
		["Mission level", "%d (x%d)" % [Profile.mission_level, Missions.multiplier()]],
		["Farthest world", str(Worlds.get_world(Profile.stat("max_world")).name)],
		["Set pieces cleared", MenuScreen._fmt(Profile.stat("ev_temple") + Profile.stat("ev_chase") +
			Profile.stat("ev_zip") + Profile.stat("ev_cart"))],
		["Achievements", "%d / %d" % [Progress.earned().size(), Progress.ACHIEVEMENTS.size()]],
	]
	for r in rows:
		var row := HBoxContainer.new()
		row.add_child(Ui.label(str(r[0]), 28, Color(1, 1, 1, 0.7), "normal"))
		var sp := Control.new()
		sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(sp)
		row.add_child(Ui.label(str(r[1]), 30, Ui.CREAM, "bold"))
		vb.add_child(row)
	var deaths: Dictionary = Profile.stats.get("deaths", {})
	if not deaths.is_empty():
		vb.add_child(Ui.label("WHAT GOT YOU", 28, Ui.GOLD, "title"))
		var keys := deaths.keys()
		keys.sort_custom(func(x, y): return int(deaths[x]) > int(deaths[y]))
		var total := 0
		for k in keys:
			total += int(deaths[k])
		for k in keys:
			var row2 := HBoxContainer.new()
			row2.add_child(Ui.label(str(k), 24, Color(1, 1, 1, 0.75), "normal"))
			var sp2 := Control.new()
			sp2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row2.add_child(sp2)
			row2.add_child(Ui.label("%d%%" % int(round(100.0 * int(deaths[k]) / maxf(1.0, total))), 24, Ui.CREAM, "bold"))
			vb.add_child(row2)
	_close_button(vb)


func open_credits() -> void:
	var outer := _new("CREDITS")
	var vb := _scroll_list(outer)
	var lines := [
		["Music", "\"Blackmoor Ninjas\" and \"Woodland Fantasy\" by Matthew Pablo (matthewpablo.com), CC-BY 3.0"],
		["World music", "\"Icy Heights\" by Écrivain, \"Desert Theme\" by yd, \"Evil Temple Ambiance Loop\" by Brandon Morris, \"Underwater Theme\" by Cleyton Kauffman (OpenGameArt, CC0)"],
		["3D nature models", "Quaternius, CC0"],
		["Rocks, textures, skies", "Poly Haven, CC0"],
		["Sound effects, icons", "Kenney, CC0"],
		["Motion capture", "Carnegie Mellon University Motion Capture Database (mocap.cs.cmu.edu), created with funding from NSF EIA-0196217"],
		["Fonts", "Cinzel by Natanael Gama, Rubik by Hubert & Fischer (SIL Open Font Licence)"],
		["Engine", "Made with Godot Engine (godotengine.org/license), MIT licence. Copyright (c) 2014-present Godot Engine contributors; (c) 2007-2014 Juan Linietsky, Ariel Manzur. Includes FreeType, ENet, mbedTLS and other open-source components under their own licences."],
	]
	for l in lines:
		vb.add_child(Ui.label(str(l[0]), 30, Ui.GOLD, "bold"))
		var d := Ui.label(str(l[1]), 26, Ui.CREAM, "normal")
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		d.custom_minimum_size = Vector2(540, 0)
		vb.add_child(d)
	_close_button(outer)
