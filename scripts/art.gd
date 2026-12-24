class_name Art
extends RefCounted
## Procedural textures and material helpers. Nothing here needs image files.

static var _cache: Dictionary = {}


static func stone(key: String, base: Color, mortar: Color, seed_value: int) -> ImageTexture:
	if _cache.has(key):
		return _cache[key]
	var size := 256
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = 0.035
	var fine := FastNoiseLite.new()
	fine.seed = seed_value + 7
	fine.frequency = 0.25
	for y in size:
		var row := int(y / 32)
		var offset := 0 if row % 2 == 0 else 32
		for x in size:
			var n := noise.get_noise_2d(x, y) * 0.5 + 0.5
			var f := fine.get_noise_2d(x, y) * 0.5 + 0.5
			var c := base * (0.78 + 0.28 * n + 0.08 * f)
			var col := (x + offset) % 64
			if y % 32 < 3 or col < 3:
				c = mortar
			img.set_pixel(x, y, c)
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex


## Two-colour noise texture (rock, bark, foliage, clouds). Tiles seamlessly.
static func noise_tex(key: String, dark: Color, light: Color, freq: float, seed_value: int,
		size: int = 256, crisp: float = 1.0) -> ImageTexture:
	if _cache.has(key):
		return _cache[key]
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = freq
	noise.fractal_octaves = 5
	var src := noise.get_seamless_image(size, size, false, false, 0.15, true)
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	for y in size:
		for x in size:
			var t := clampf((src.get_pixel(x, y).r - 0.5) * crisp + 0.5, 0.0, 1.0)
			img.set_pixel(x, y, dark.lerp(light, t))
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex


## Big flagstone texture for the walkway: irregular slabs with dark joints and moss.
static func flagstone(key: String, base: Color, joint: Color, seed_value: int) -> ImageTexture:
	if _cache.has(key):
		return _cache[key]
	var size := 256
	var cell := FastNoiseLite.new()
	cell.noise_type = FastNoiseLite.TYPE_CELLULAR
	cell.seed = seed_value
	cell.frequency = 0.02
	cell.fractal_type = FastNoiseLite.FRACTAL_NONE
	cell.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	var edges := cell.get_seamless_image(size, size, false, false, 0.1, true)
	cell.cellular_return_type = FastNoiseLite.RETURN_CELL_VALUE
	var tints := cell.get_seamless_image(size, size, false, false, 0.1, true)
	var noise := FastNoiseLite.new()
	noise.seed = seed_value + 5
	noise.frequency = 0.02
	noise.fractal_octaves = 5
	var grime := noise.get_seamless_image(size, size, false, false, 0.15, true)
	var moss := Color(0.30, 0.38, 0.20)
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	for y in size:
		for x in size:
			var e := edges.get_pixel(x, y).r
			var cv := tints.get_pixel(x, y).r
			var n := grime.get_pixel(x, y).r
			var c := base * (0.62 + 0.55 * cv) * (0.82 + 0.36 * n)
			c = c.lerp(moss, clampf((n - 0.66) * 2.5, 0.0, 0.5))
			if e < 0.045:
				c = joint
			elif e < 0.09:
				c = c.lerp(joint, 0.4)
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex


static func label(text: String, size: int, color: Color = Color.WHITE, align: int = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align as HorizontalAlignment
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0.05, 0.03, 0.02))
	l.add_theme_constant_override("outline_size", 8)
	return l


static func button(text: String, color: Color, size: int = 40, min_w: float = 420.0, min_h: float = 120.0) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(min_w, min_h)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_color_override("font_color", Color.WHITE)
	b.add_theme_color_override("font_disabled_color", Color(0.75, 0.75, 0.75))
	b.add_theme_stylebox_override("normal", _box(color))
	b.add_theme_stylebox_override("hover", _box(color.lightened(0.08)))
	b.add_theme_stylebox_override("pressed", _box(color.darkened(0.25)))
	b.add_theme_stylebox_override("focus", _box(color))
	b.add_theme_stylebox_override("disabled", _box(Color(0.33, 0.31, 0.30)))
	return b


static func _box(c: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = c
	sb.set_corner_radius_all(22)
	sb.set_content_margin_all(10)
	sb.border_width_bottom = 8
	sb.border_color = c.darkened(0.35)
	return sb


static func mat(tex: Texture2D, color: Color, rough: float = 0.9, emit: Color = Color(0, 0, 0),
		emit_mult: float = 1.0, metal: float = 0.0, unshaded: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	if tex != null:
		m.albedo_texture = tex
	m.roughness = rough
	m.metallic = metal
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if emit.r + emit.g + emit.b > 0.0:
		m.emission_enabled = true
		m.emission = emit
		m.emission_energy_multiplier = emit_mult
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m
