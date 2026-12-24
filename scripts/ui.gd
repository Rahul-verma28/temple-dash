class_name Ui
extends RefCounted
## Shared look for every screen: fonts, colours, panels, buttons with icons, coin badge.
## Fonts: Cinzel / Cinzel Decorative (titles) and Rubik (text), both SIL Open Font Licence.
## Icons: Kenney Game Icons (CC0).

const GOLD := Color(1.0, 0.80, 0.28)
const GOLD_DARK := Color(0.62, 0.40, 0.08)
const CREAM := Color(1.0, 0.95, 0.84)
const INK := Color(0.07, 0.05, 0.03)
const PANEL := Color(0.07, 0.08, 0.11, 0.80)
const PLAY := Color(1.0, 0.64, 0.12)
const TEAL := Color(0.10, 0.52, 0.60)
const STONE := Color(0.30, 0.27, 0.24)
const RED := Color(0.78, 0.20, 0.14)

static var _fonts: Dictionary = {}
static var _icons: Dictionary = {}


static func font(kind: String) -> Font:
	if _fonts.has(kind):
		return _fonts[kind]
	var f: Font
	match kind:
		"logo":
			f = load("res://assets/fonts/CinzelDecorative-Black.ttf")
		"title":
			var v := FontVariation.new()
			v.base_font = load("res://assets/fonts/Cinzel[wght].ttf")
			v.variation_opentype = {_wght(): 900}
			f = v
		"bold":
			var v2 := FontVariation.new()
			v2.base_font = load("res://assets/fonts/Rubik[wght].ttf")
			v2.variation_opentype = {_wght(): 750}
			f = v2
		_:
			var v3 := FontVariation.new()
			v3.base_font = load("res://assets/fonts/Rubik[wght].ttf")
			v3.variation_opentype = {_wght(): 500}
			f = v3
	_fonts[kind] = f
	return f


static func _wght() -> int:
	return TextServerManager.get_primary_interface().name_to_tag("wght")


static func icon(name: String) -> Texture2D:
	if not _icons.has(name):
		_icons[name] = load("res://assets/icons/%s.png" % name)
	return _icons[name]


static func label(text: String, size: int, color: Color = CREAM, kind: String = "bold",
		align: int = HORIZONTAL_ALIGNMENT_LEFT, outline: int = 0) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align as HorizontalAlignment
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", font(kind))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if outline > 0:
		l.add_theme_color_override("font_outline_color", INK)
		l.add_theme_constant_override("outline_size", outline)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.45))
	l.add_theme_constant_override("shadow_offset_x", 0)
	l.add_theme_constant_override("shadow_offset_y", 3)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


static func panel_box(color: Color = PANEL, radius: int = 26, border: Color = Color(1.0, 0.80, 0.28, 0.55),
		border_w: int = 3) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(radius)
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_content_margin_all(18)
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 10
	sb.shadow_offset = Vector2(0, 5)
	sb.anti_aliasing = true
	return sb


static func panel(color: Color = PANEL, radius: int = 26) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", panel_box(color, radius))
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	return p


static func _btn_box(c: Color, depth: int, radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = c
	sb.set_corner_radius_all(radius)
	sb.border_width_bottom = depth
	sb.border_color = c.darkened(0.42)
	sb.border_width_top = 2
	sb.border_width_left = 2
	sb.border_width_right = 2
	sb.border_blend = false
	sb.content_margin_left = 22
	sb.content_margin_right = 22
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8 + depth
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 6
	sb.shadow_offset = Vector2(0, 4)
	sb.anti_aliasing = true
	return sb


## Chunky game button: coloured face, darker bottom lip, optional icon on the left.
## Presses down visually and plays a click.
static func button(text: String, color: Color, size: int = 40, min_size: Vector2 = Vector2(420, 112),
		icon_name: String = "", radius: int = 28) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = min_size
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", font("bold"))
	b.add_theme_font_size_override("font_size", size)
	for st in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(st, Color.WHITE)
	b.add_theme_color_override("font_disabled_color", Color(0.85, 0.85, 0.85, 0.8))
	b.add_theme_color_override("font_outline_color", color.darkened(0.6))
	b.add_theme_constant_override("outline_size", 6)
	b.add_theme_stylebox_override("normal", _btn_box(color, 9, radius))
	b.add_theme_stylebox_override("hover", _btn_box(color.lightened(0.06), 9, radius))
	var pressed := _btn_box(color.darkened(0.08), 3, radius)
	pressed.content_margin_top = 14
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("hover_pressed", pressed)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_stylebox_override("disabled", _btn_box(Color(0.36, 0.34, 0.33), 9, radius))
	if icon_name != "":
		b.icon = icon(icon_name)
		b.expand_icon = false
		b.add_theme_constant_override("icon_max_width", int(size * 1.1))
		b.add_theme_constant_override("h_separation", 14)
	b.pressed.connect(func(): Sfx.play("click"))
	return b


## Round icon-only button (pause, sound, home...).
static func icon_button(icon_name: String, color: Color, diameter: int = 104) -> Button:
	var b := button("", color, 30, Vector2(diameter, diameter), icon_name, diameter / 2)
	b.add_theme_constant_override("icon_max_width", int(diameter * 0.55))
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for st in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var sb: StyleBoxFlat = b.get_theme_stylebox(st)
		sb.content_margin_left = 0
		sb.content_margin_right = 0
	return b


## Little gold coin drawn with two circles (used in badges and the HUD).
static func coin_icon(d: float = 40.0) -> Control:
	var c := CoinDot.new()
	c.custom_minimum_size = Vector2(d, d)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


## Pill with a coin and an amount. Returns [container, label].
static func coin_badge(size: int = 38) -> Array:
	var p := PanelContainer.new()
	var sb := panel_box(Color(0.06, 0.06, 0.08, 0.72), 40, Color(1.0, 0.80, 0.28, 0.6), 3)
	sb.content_margin_left = 14
	sb.content_margin_right = 26
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	p.add_child(hb)
	hb.add_child(coin_icon(size * 1.1))
	var l := label("0", size, GOLD, "bold")
	hb.add_child(l)
	return [p, l]


## Little teal gem (second currency).
static func gem_icon(d: float = 40.0) -> Control:
	var c := GemDot.new()
	c.custom_minimum_size = Vector2(d, d)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


## Pill with a gem and an amount. Returns [container, label].
static func gem_badge(size: int = 38) -> Array:
	var p := PanelContainer.new()
	var sb := panel_box(Color(0.06, 0.06, 0.08, 0.72), 40, Color(0.35, 0.95, 0.85, 0.6), 3)
	sb.content_margin_left = 14
	sb.content_margin_right = 26
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	p.add_child(hb)
	hb.add_child(gem_icon(size * 1.1))
	var l := label("0", size, Color(0.6, 1.0, 0.92), "bold")
	hb.add_child(l)
	return [p, l]


## Full-screen dimmed modal with a centred card. Returns [dim, vbox]; dim starts hidden.
## Tapping outside the card closes it.
static func modal(root: Control, title: String, width: float = 640.0) -> Array:
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.02, 0.04, 0.72)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.add_child(center)
	var p := panel(Color(0.08, 0.08, 0.11, 0.97), 34)
	p.custom_minimum_size = Vector2(width, 0)
	center.add_child(p)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	p.add_child(vb)
	if title != "":
		vb.add_child(label(title, 56, GOLD, "title", HORIZONTAL_ALIGNMENT_CENTER, 8))
	dim.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.pressed and not p.get_global_rect().has_point(e.position):
			dim.visible = false)
	dim.visible = false
	return [dim, vb]


static func show_modal(dim: Control) -> void:
	dim.visible = true
	var card: Control = dim.get_child(0).get_child(0)
	pop_in(card)


## Gentle press-in animation for any control (call on show).
static func pop_in(c: Control, delay: float = 0.0) -> void:
	c.pivot_offset = c.size * 0.5
	c.scale = Vector2(0.85, 0.85)
	c.modulate.a = 0.0
	var tw := c.create_tween()
	tw.tween_interval(delay)
	tw.set_parallel(true)
	tw.tween_property(c, "scale", Vector2.ONE, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(c, "modulate:a", 1.0, 0.2)


class GemDot extends Control:
	func _draw() -> void:
		var w := size.x
		var h := size.y
		var top := PackedVector2Array([Vector2(w * 0.5, h * 0.06), Vector2(w * 0.94, h * 0.38), Vector2(w * 0.06, h * 0.38)])
		var body := PackedVector2Array([Vector2(w * 0.06, h * 0.38), Vector2(w * 0.94, h * 0.38), Vector2(w * 0.5, h * 0.96)])
		draw_colored_polygon(body, Color(0.05, 0.62, 0.58))
		draw_colored_polygon(top, Color(0.45, 1.0, 0.9))
		draw_colored_polygon(PackedVector2Array([Vector2(w * 0.5, h * 0.38), Vector2(w * 0.94, h * 0.38), Vector2(w * 0.5, h * 0.96)]),
			Color(0.1, 0.78, 0.72))
		draw_polyline(PackedVector2Array([Vector2(w * 0.5, h * 0.06), Vector2(w * 0.94, h * 0.38), Vector2(w * 0.5, h * 0.96),
			Vector2(w * 0.06, h * 0.38), Vector2(w * 0.5, h * 0.06)]), Color(0.02, 0.3, 0.28), maxf(1.5, w * 0.05), true)
		draw_circle(Vector2(w * 0.38, h * 0.24), w * 0.07, Color(1, 1, 1, 0.9))


class CoinDot extends Control:
	func _draw() -> void:
		var r := minf(size.x, size.y) * 0.5
		var c := size * 0.5
		draw_circle(c + Vector2(0, r * 0.08), r, Color(0.55, 0.33, 0.04))
		draw_circle(c, r, Color(1.0, 0.78, 0.22))
		draw_circle(c, r * 0.68, Color(1.0, 0.88, 0.42))
		draw_arc(c, r * 0.68, 0, TAU, 32, Color(0.85, 0.55, 0.08), maxf(1.5, r * 0.1), true)
		draw_circle(c + Vector2(-r * 0.25, -r * 0.3), r * 0.16, Color(1, 1, 0.9, 0.85))
