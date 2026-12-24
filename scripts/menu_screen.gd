class_name MenuScreen
extends Node3D
## Home screen: the live temple world as a backdrop with the chosen runner standing on the
## path, logo, coins and best score, character picker and a big PLAY button.

signal play_requested

var _idx := 0
var _catalog: Array = []
var _model: Node3D
var _model_root: Node3D
var _cam: Camera3D
var _t := 0.0
var _turn := 0.0

var _name_lbl: Label
var _info_lbl: Label
var _coins_lbl: Label
var _best_lbl: Label
var _play_btn: Button
var _unlock_btn: Button
var _logo: Control
var _bottom: Control
var _gems_lbl: Label
var _ability_lbl: Label
var _panels: MenuPanels
var _scenery: Scenery
var _mult_badge: Label
var _spin_dot: Control
var _daily_dot: Control


func _ready() -> void:
	_catalog = Characters.all()
	_idx = Characters.index_of(Profile.selected)
	for arg in OS.get_cmdline_user_args():
		if String(arg).begins_with("--menu-char="):
			_idx = Characters.index_of(String(arg).substr(12))
	_build_world()
	_build_ui()
	_show_character()
	Sfx.music("menu")
	for arg in OS.get_cmdline_user_args():
		if String(arg).begins_with("--menu-panel="):
			var which := String(arg).substr(13)
			get_tree().create_timer(0.4).timeout.connect(func(): _panels.call("open_" + which))
	if _panels.daily_available() and not ("--autoplay" in OS.get_cmdline_user_args()) and not _shot_mode():
		get_tree().create_timer(0.7).timeout.connect(func():
			if is_inside_tree() and not _panels.is_open():
				_panels.open_daily())


func _process(delta: float) -> void:
	_t += delta
	# Slow drifting camera so the scene feels alive.
	var sway := sin(_t * 0.25) * 0.6
	_cam.position = Vector3(sway, 1.55 + sin(_t * 0.4) * 0.05, -1.2)
	_cam.look_at(Vector3(sway * 0.3, 1.25, -6.5), Vector3.UP)
	if _model_root != null:
		_turn = lerpf(_turn, 0.0, 1.0 - exp(-3.0 * delta))
		_model_root.rotation.y = PI + sin(_t * 0.5) * 0.12 + _turn


func _build_world() -> void:
	var scenery := Scenery.new()
	add_child(scenery)
	_scenery = scenery
	var track := Track.new()
	add_child(track)
	_cam = Camera3D.new()
	_cam.fov = 50.0
	_cam.near = 0.1
	_cam.far = 800.0
	add_child(_cam)
	_cam.current = true
	_cam.position = Vector3(0, 1.55, -1.2)
	scenery.follow(_cam.global_position)
	_model_root = Node3D.new()
	_model_root.position = Vector3(0, 0, -6.5)
	add_child(_model_root)
	# Soft contact shadow and a warm key light on the hero.
	var key := SpotLight3D.new()
	key.position = Vector3(1.5, 3.5, -2.5)
	key.light_color = Color(1.0, 0.9, 0.78)
	key.light_energy = 5.0
	key.spot_range = 9.0
	key.spot_angle = 35.0
	add_child(key)
	key.look_at(Vector3(0, 1.0, -6.5), Vector3.UP)
	var fill := OmniLight3D.new()
	fill.position = Vector3(-1.2, 1.6, -4.6)
	fill.light_color = Color(0.75, 0.85, 1.0)
	fill.light_energy = 1.2
	fill.omni_range = 4.0
	add_child(fill)


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)

	# Darken top and bottom so text reads over the bright sky.
	for top in [true, false]:
		var g := TextureRect.new()
		var grad := Gradient.new()
		grad.set_color(0, Color(0, 0, 0, 0.55 if top else 0.0))
		grad.set_color(1, Color(0, 0, 0, 0.0 if top else 0.65))
		var gt := GradientTexture2D.new()
		gt.gradient = grad
		gt.fill_from = Vector2(0, 0)
		gt.fill_to = Vector2(0, 1)
		gt.width = 4
		gt.height = 128
		g.texture = gt
		g.stretch_mode = TextureRect.STRETCH_SCALE
		g.mouse_filter = Control.MOUSE_FILTER_IGNORE
		g.set_anchors_preset(Control.PRESET_TOP_WIDE if top else Control.PRESET_BOTTOM_WIDE)
		g.custom_minimum_size = Vector2(0, 420 if top else 560)
		if not top:
			g.offset_top = -560
		root.add_child(g)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 34)
	margin.add_theme_constant_override("margin_top", 56)
	margin.add_theme_constant_override("margin_bottom", 64)
	root.add_child(margin)
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 10)
	margin.add_child(col)

	# Top bar: sound toggle, best score, coins.
	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 14)
	top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(top_bar)
	var gear := Ui.icon_button("gear", Ui.STONE, 92)
	gear.pressed.connect(func(): _panels.open_settings())
	top_bar.add_child(gear)
	var trophy := Ui.icon_button("trophy", Ui.STONE, 92)
	trophy.pressed.connect(func(): _panels.open_leaderboard())
	top_bar.add_child(trophy)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar.add_child(spacer)
	var money := VBoxContainer.new()
	money.add_theme_constant_override("separation", 8)
	money.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar.add_child(money)
	var cb := Ui.coin_badge(36)
	(cb[0] as Control).size_flags_horizontal = Control.SIZE_SHRINK_END
	money.add_child(cb[0])
	_coins_lbl = cb[1]
	var gb := Ui.gem_badge(32)
	(gb[0] as Control).size_flags_horizontal = Control.SIZE_SHRINK_END
	money.add_child(gb[0])
	_gems_lbl = gb[1]

	# Logo.
	var logo := VBoxContainer.new()
	logo.add_theme_constant_override("separation", -8)
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(logo)
	var t1 := Ui.label("TEMPLE", 108, Ui.GOLD, "logo", HORIZONTAL_ALIGNMENT_CENTER, 16)
	logo.add_child(t1)
	var t2 := Ui.label("DASH", 132, Color(1.0, 0.70, 0.18), "logo", HORIZONTAL_ALIGNMENT_CENTER, 18)
	logo.add_child(t2)
	_best_lbl = Ui.label("", 30, Ui.CREAM, "title", HORIZONTAL_ALIGNMENT_CENTER, 8)
	logo.add_child(_best_lbl)
	_logo = logo

	var fill := Control.new()
	fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(fill)

	# Character picker: arrows either side of the hero, name plate below.
	var pick := HBoxContainer.new()
	pick.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(pick)
	var prev := Ui.icon_button("left", Ui.STONE, 96)
	prev.pressed.connect(func(): _step(-1))
	pick.add_child(prev)
	var plate := VBoxContainer.new()
	plate.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	plate.alignment = BoxContainer.ALIGNMENT_CENTER
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.add_theme_constant_override("separation", 0)
	pick.add_child(plate)
	_name_lbl = Ui.label("", 58, Color.WHITE, "title", HORIZONTAL_ALIGNMENT_CENTER, 10)
	plate.add_child(_name_lbl)
	_info_lbl = Ui.label("", 28, Ui.CREAM, "bold", HORIZONTAL_ALIGNMENT_CENTER, 6)
	plate.add_child(_info_lbl)
	_ability_lbl = Ui.label("", 24, Ui.GOLD, "bold", HORIZONTAL_ALIGNMENT_CENTER, 6)
	plate.add_child(_ability_lbl)
	var next := Ui.icon_button("right", Ui.STONE, 96)
	next.pressed.connect(func(): _step(1))
	pick.add_child(next)

	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 18)
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(gap)

	# Feature tiles: missions, shop, lucky spin, daily reward.
	var tiles := HBoxContainer.new()
	tiles.alignment = BoxContainer.ALIGNMENT_CENTER
	tiles.add_theme_constant_override("separation", 22)
	tiles.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(tiles)
	var mt := _tile(tiles, "target", "MISSIONS", func(): _panels.open_missions())
	_mult_badge = Ui.label("x1", 26, Ui.INK, "bold", HORIZONTAL_ALIGNMENT_CENTER)
	_badge(mt, _mult_badge, Ui.GOLD)
	_tile(tiles, "shoppingCart", "SHOP", func(): _panels.open_shop())
	var st := _tile(tiles, "star", "SPIN", func(): _panels.open_spin())
	_spin_dot = _dot(st)
	var dt := _tile(tiles, "medal1", "DAILY", func(): _panels.open_daily())
	_daily_dot = _dot(dt)
	var gap2 := Control.new()
	gap2.custom_minimum_size = Vector2(0, 8)
	gap2.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(gap2)

	var bottom := VBoxContainer.new()
	bottom.alignment = BoxContainer.ALIGNMENT_CENTER
	bottom.add_theme_constant_override("separation", 16)
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(bottom)
	_bottom = bottom
	_play_btn = Ui.button("PLAY", Ui.PLAY, 76, Vector2(560, 156), "", 40)
	_play_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_play_btn.pressed.connect(func(): play_requested.emit())
	bottom.add_child(_play_btn)
	# Start world (M9): any world already reached can be the starting world.
	if Profile.stat("max_world") > 0:
		var wb := Ui.button("START: " + str(Worlds.get_world(Progress.start_world()).name).to_upper(),
			Ui.STONE, 28, Vector2(560, 84), "", 28)
		wb.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		wb.pressed.connect(func():
			var n := (Progress.start_world() + 1) % (Profile.stat("max_world") + 1)
			Progress.set_start_world(n)
			wb.text = "START: " + str(Worlds.get_world(n).name).to_upper()
			Sfx.play("click"))
		bottom.add_child(wb)
	_unlock_btn = Ui.button("UNLOCK", Ui.TEAL, 44, Vector2(560, 130), "unlocked", 36)
	_unlock_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_unlock_btn.pressed.connect(_unlock)
	bottom.add_child(_unlock_btn)
	_panels = MenuPanels.new()
	root.add_child(_panels)
	_panels.changed.connect(_refresh)
	Ui.pop_in(_logo, 0.05)
	Ui.pop_in(_play_btn, 0.25)
	# Breathing PLAY button.
	var tw := _play_btn.create_tween().set_loops()
	tw.tween_interval(0.6)
	tw.tween_property(_play_btn, "scale", Vector2(1.04, 1.04), 0.6).set_trans(Tween.TRANS_SINE)
	tw.tween_property(_play_btn, "scale", Vector2.ONE, 0.6).set_trans(Tween.TRANS_SINE)
	_play_btn.resized.connect(func(): _play_btn.pivot_offset = _play_btn.size * 0.5)


## Round feature button with a caption underneath. Returns the button.
func _tile(parent: Control, icon_name: String, caption: String, action: Callable) -> Button:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(v)
	var b := Ui.icon_button(icon_name, Color(0.16, 0.15, 0.18, 0.92), 112)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(action)
	v.add_child(b)
	v.add_child(Ui.label(caption, 22, Ui.CREAM, "bold", HORIZONTAL_ALIGNMENT_CENTER, 6))
	return b


func _badge(on: Control, lbl: Label, color: Color) -> void:
	var p := PanelContainer.new()
	var sb := Ui.panel_box(color, 16, color.darkened(0.4), 2)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 0
	sb.content_margin_bottom = 0
	sb.shadow_size = 0
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(lbl)
	p.position = Vector2(66, -8)
	on.add_child(p)


## Red "something new here" dot in the corner of a tile.
func _dot(on: Control) -> Control:
	var d := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.92, 0.2, 0.15)
	sb.set_corner_radius_all(14)
	sb.border_color = Color.WHITE
	sb.set_border_width_all(3)
	d.add_theme_stylebox_override("panel", sb)
	d.size = Vector2(28, 28)
	d.position = Vector2(82, 0)
	d.mouse_filter = Control.MOUSE_FILTER_IGNORE
	on.add_child(d)
	return d


func _refresh() -> void:
	_scenery.apply_quality(Profile.quality)
	_show_character()


func _show_character() -> void:
	var d: Dictionary = _catalog[_idx]
	var id := str(d.id)
	if _model != null:
		_model.queue_free()
	_model = Characters.build(id)
	_model_root.add_child(_model)
	var ap := Characters.find_anim_player(_model)
	if ap != null:
		var amap := Characters.anim_map(ap)
		var pose := str(Characters.get_def(id).get("pose", "idle"))
		if amap.has(pose):
			ap.play(amap[pose])
		elif amap.has("idle"):
			ap.play(amap["idle"])
	var unlocked := Profile.is_unlocked(id)
	_ability_lbl.text = str(d.get("desc", ""))

	_name_lbl.text = str(d.name).to_upper()
	_coins_lbl.text = _fmt(Profile.coins)
	_best_lbl.text = ("BEST  " + _fmt(Profile.best_score)) if Profile.best_score > 0 else "ENDLESS RUN"
	var cost := int(d.cost)
	var gem_cost := int(d.get("gems", 0))
	if unlocked:
		_info_lbl.text = "Selected" if Profile.selected == id else "Tap PLAY to run as %s" % str(d.name)
		if Profile.selected != id:
			Profile.set_selected(id)
			_info_lbl.text = "Selected"
		_play_btn.visible = true
		_unlock_btn.visible = false
	else:
		_info_lbl.text = "Locked"
		_play_btn.visible = false
		_unlock_btn.visible = true
		if gem_cost > 0:
			_unlock_btn.text = "UNLOCK  %d gems" % gem_cost
			_unlock_btn.disabled = Profile.gems < gem_cost
		else:
			_unlock_btn.text = "UNLOCK  %s" % _fmt(cost)
			_unlock_btn.disabled = Profile.coins < cost
	_gems_lbl.text = str(Profile.gems)
	_mult_badge.text = "x%d" % Missions.multiplier()
	_spin_dot.visible = _panels.spin_available()
	_daily_dot.visible = _panels.daily_available()


## Locked runners are shown as a dark silhouette.
func _tint_locked(n: Node) -> void:
	if n is GeometryInstance3D:
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.05, 0.05, 0.07)
		m.roughness = 1.0
		(n as GeometryInstance3D).material_override = m
	for c in n.get_children():
		_tint_locked(c)


func _step(dir: int) -> void:
	_idx = posmod(_idx + dir, _catalog.size())
	_turn = -dir * 1.2
	_show_character()


func _unlock() -> void:
	var d: Dictionary = _catalog[_idx]
	var ok := Profile.unlock_with_gems(str(d.id), int(d.gems)) if int(d.get("gems", 0)) > 0 \
		else Profile.unlock(str(d.id), int(d.cost))
	if ok:
		Profile.set_selected(str(d.id))
		Sfx.play("purchase")
	else:
		Sfx.play("denied")
	_show_character()


func _shot_mode() -> bool:
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--menu-shot="):
			return true
	return false


static func _fmt(n: int) -> String:
	var s := str(n)
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return s + out
