class_name Scenery
extends Node3D
## Daytime sky from a real sky photo (HDR panorama), sunlight that matches it,
## aerial haze, a sea of clouds below the path and far mountains poking through it.
## Call follow(camera position) every frame; the far scenery moves with the camera.

const SKY_SHADER := """
shader_type sky;
uniform sampler2D pano : filter_linear, repeat_enable;
uniform sampler2D pano_b : filter_linear, repeat_enable;
uniform float pano_mix = 0.0;
uniform float exposure = 1.0;
uniform vec3 tint = vec3(1.0);
uniform vec3 haze_col : source_color = vec3(0.80, 0.86, 0.95);
uniform vec3 low_col : source_color = vec3(0.86, 0.90, 0.97);

void sky() {
	vec3 d = normalize(EYEDIR);
	vec2 uv = vec2(atan(d.x, -d.z) / 6.2831853 + 0.5, acos(clamp(d.y, -1.0, 1.0)) / 3.14159265);
	vec3 c = texture(pano, uv).rgb;
	if (pano_mix > 0.001) {
		c = mix(c, texture(pano_b, uv).rgb, pano_mix);
	}
	c = min(c * exposure, vec3(24.0)) * tint;
	// The photo's lower half is a mirror image; replace it with a soft haze that the
	// cloud sea fades into.
	float below = smoothstep(0.02, -0.06, d.y);
	vec3 lower = mix(haze_col, low_col, smoothstep(0.0, -0.4, d.y));
	c = mix(c, lower, below);
	COLOR = c;
}
"""

const CLOUD_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
uniform sampler2D noise_a : filter_linear_mipmap, repeat_enable;
uniform vec3 top_col : source_color = vec3(1.0, 1.0, 1.0);
uniform vec3 shade_col : source_color = vec3(0.62, 0.70, 0.86);
uniform vec3 haze_col : source_color = vec3(0.80, 0.86, 0.95);
uniform vec2 sun_xz = vec2(0.37, -0.56);
uniform float glow = 0.0;      // lava sea (Inferno): bright, slowly churning cracks
varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = wpos.xz;
	float t = TIME;
	float n1 = texture(noise_a, p * 0.0045 + vec2(t * 0.0018, t * 0.0007)).r;
	float n2 = texture(noise_a, p * 0.013 + vec2(-t * 0.003, t * 0.002)).r;
	float n3 = texture(noise_a, p * 0.045 + vec2(t * 0.006, -t * 0.004)).r;
	float n = n1 * 0.6 + n2 * 0.3 + n3 * 0.1;
	// Fake lighting: brighter on the side facing the sun (sample offset towards it).
	float ns = texture(noise_a, (p + sun_xz * 18.0) * 0.0045 + vec2(t * 0.0018, t * 0.0007)).r;
	float lit = clamp(0.55 + (n1 - ns) * 4.0, 0.0, 1.0);
	float puff = smoothstep(0.30, 0.75, n);
	vec3 c = mix(shade_col, top_col, puff * 0.6 + lit * 0.4);
	if (glow > 0.0) {
		float crack = 1.0 - smoothstep(0.0, 0.08, abs(n2 - 0.5));
		c = mix(c, top_col * 2.4, glow * clamp(crack * 0.9 + puff * 0.25, 0.0, 1.0));
	}
	float dist = length(wpos.xz - CAMERA_POSITION_WORLD.xz);
	c = mix(c, haze_col, smoothstep(120.0, 520.0, dist));
	ALBEDO = c;
}
"""

const HAZE := Color(0.78, 0.85, 0.95)
## Sun direction (towards the sun) read off the sky photo.
const SUN_DIR := Vector3(0.378, 0.741, -0.556)

var _clouds: MeshInstance3D
var _rings: Array = []
var env: Environment
var _sky_mat: ShaderMaterial
var _cloud_mat: ShaderMaterial
var _biome_key := -1.0
var _skies := {}                 # sky photo per path, loaded once
var _ambient := {}               # ambient particle emitters by kind
var _amb_kind := ""

var sun: DirectionalLight3D


func _ready() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky_mat := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = SKY_SHADER
	sky_mat.shader = sh
	_sky_mat = sky_mat
	sky_mat.set_shader_parameter("pano", load("res://assets/sky/sky.hdr"))
	sky_mat.set_shader_parameter("exposure", Cfg.SKY_EXPOSURE)
	sky_mat.set_shader_parameter("haze_col", HAZE)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	if not ("--fastsky" in OS.get_cmdline_user_args()):
		sky.process_mode = Sky.PROCESS_MODE_QUALITY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 1.0
	env.ambient_light_energy = 1.0
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.0
	env.tonemap_white = 6.0
	env.fog_enabled = not ("--nofog" in OS.get_cmdline_user_args())
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = HAZE
	env.fog_light_energy = 1.0
	env.fog_density = 0.0042
	env.fog_aerial_perspective = 0.35
	env.fog_sky_affect = 0.0
	env.fog_height = -7.0
	env.fog_height_density = 0.06
	env.glow_enabled = not ("--noglow" in OS.get_cmdline_user_args())
	env.glow_intensity = 0.55
	env.glow_strength = 0.9
	env.glow_bloom = 0.03
	env.glow_hdr_threshold = 1.25
	env.adjustment_enabled = true
	env.adjustment_brightness = 1.0
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 1.12
	var we := WorldEnvironment.new()
	we.environment = env
	if not ("--noenv" in OS.get_cmdline_user_args()):
		add_child(we)

	sun = DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.95, 0.86)
	sun.light_energy = 1.35
	sun.light_angular_distance = 0.6
	sun.shadow_enabled = Cfg.SHADOWS and not ("--noshadow" in OS.get_cmdline_user_args())
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.2
	sun.shadow_blur = 1.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 30.0
	sun.directional_shadow_fade_start = 0.75
	sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	add_child(sun)
	sun.look_at_from_position(Vector3.ZERO, -SUN_DIR, Vector3.UP)

	_build_clouds()
	apply_quality(Profile.quality)


## Quality steps, each trading looks for frame rate:
## 0 full, 1 no sun shadows, 2 + lower resolution and no glow, 3 + lowest resolution.
## live = mid-run: shadows are left as they are, because switching them makes the GPU prepare new
## versions of every material at once (seconds of stutter). They change at the next run start.
func apply_quality(level: int, live: bool = false) -> void:
	# Applied both ways: raising quality turns shadows, glow and anti-aliasing back on.
	var vp := get_viewport()
	if sun != null and not live:
		sun.shadow_enabled = level == 0 and Cfg.SHADOWS and not ("--noshadow" in OS.get_cmdline_user_args())
	if env != null:
		env.glow_enabled = level < 2 and not ("--noglow" in OS.get_cmdline_user_args())
	if vp != null:
		vp.scaling_3d_scale = [0.85, 0.85, 0.72, 0.6][clampi(level, 0, 3)]
		if live and level >= 1 and sun != null and sun.shadow_enabled:
			vp.scaling_3d_scale = minf(vp.scaling_3d_scale, 0.72)   # shadows stay this run: render smaller instead
		vp.msaa_3d = Viewport.MSAA_2X if level < 2 else Viewport.MSAA_DISABLED
	# Lowest level: no ambient particles (snow, sand, embers...) either.
	for k in _ambient:
		(_ambient[k] as Node3D).visible = level < 3


func _build_clouds() -> void:
	var noise := FastNoiseLite.new()
	noise.seed = 91
	noise.frequency = 0.012
	noise.fractal_octaves = 5
	noise.fractal_gain = 0.55
	var img := noise.get_seamless_image(256, 256, false, false, 0.15, true)
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	var mat := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = CLOUD_SHADER
	mat.shader = sh
	mat.set_shader_parameter("noise_a", tex)
	_cloud_mat = mat
	mat.set_shader_parameter("haze_col", HAZE)
	mat.set_shader_parameter("sun_xz", Vector2(SUN_DIR.x, SUN_DIR.z).normalized())
	var plane := PlaneMesh.new()
	plane.size = Vector2(1400, 1400)
	plane.subdivide_width = 0
	plane.subdivide_depth = 0
	plane.material = mat
	_clouds = MeshInstance3D.new()
	_clouds.mesh = plane
	_clouds.position.y = -34.0
	_clouds.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_clouds)


## Ring of jagged peaks far away, coloured towards the haze so they read as distant.
func _mountain_ring(radius: float, h_min: float, h_max: float, count: int,
		base: Color, haze: float, seed_value: int) -> MeshInstance3D:
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = 0.09
	noise.fractal_octaves = 4
	noise.fractal_gain = 0.6
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tops: Array = []
	for i in count + 1:
		var ang := float(i % count) / float(count) * TAU
		var n := clampf(noise.get_noise_1d(float(i % count)) * 0.85 + 0.5, 0.0, 1.0)
		var h := lerpf(h_min, h_max, n * n)
		tops.append(Vector3(cos(ang) * radius * 0.97, h, sin(ang) * radius * 0.97))
	var far := base.lerp(HAZE, haze)
	var snow := Color(0.96, 0.97, 1.0).lerp(HAZE, haze * 0.5)
	var foot := HAZE.lerp(Color(0.92, 0.94, 0.98), 0.5)
	for i in count:
		var t0: Vector3 = tops[i]
		var t1: Vector3 = tops[i + 1]
		var b0 := Vector3(t0.x / 0.97, -40.0, t0.z / 0.97)
		var b1 := Vector3(t1.x / 0.97, -40.0, t1.z / 0.97)
		# Lit side brighter: faces whose outward direction points at the sun.
		var mid := (t0 + t1).normalized()
		var lit := clampf(0.75 + 0.35 * Vector2(mid.x, mid.z).normalized().dot(Vector2(SUN_DIR.x, SUN_DIR.z).normalized()), 0.4, 1.1)
		var c0 := far.lerp(snow, clampf(((t0.y - h_min) / (h_max - h_min) - 0.5) * 2.2, 0.0, 1.0)) * lit
		var c1 := far.lerp(snow, clampf(((t1.y - h_min) / (h_max - h_min) - 0.5) * 2.2, 0.0, 1.0)) * lit
		for v in [[b0, foot], [t1, c1], [t0, c0], [b0, foot], [b1, foot], [t1, c1]]:
			st.set_color(v[1])
			st.add_vertex(v[0])
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.disable_fog = true
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


## Blend towards the world for this run distance (Worlds: each LENGTH metres, blending in over
## BLEND metres). Returns the world's name the moment a new one starts (for a banner), else "".
func set_distance(d: float) -> String:
	var idx := int(maxf(d, 0.0) / Worlds.LENGTH)
	var t := clampf((d - idx * Worlds.LENGTH) / Worlds.BLEND, 0.0, 1.0)
	if idx == 0:
		t = 1.0
	# Only touch the sky in steps: every change re-bakes its lighting.
	var key := float(idx) + snappedf(t, 0.05)
	if key == _biome_key:
		return ""
	var started := int(_biome_key) != idx and t < 0.5 and _biome_key >= 0.0
	_biome_key = key
	var a := Worlds.get_world(Worlds.index_at(maxf(d - Worlds.LENGTH, 0.0))) if idx > 0 else Worlds.get_world(0)
	var b := Worlds.get_world(Worlds.index_at(d))
	var e := t * t * (3.0 - 2.0 * t)
	var tint: Color = (a.tint as Color).lerp(b.tint, e)
	var fog: Color = (a.fog as Color).lerp(b.fog, e)
	_sky_mat.set_shader_parameter("pano", _sky(str(a.sky)))
	_sky_mat.set_shader_parameter("pano_b", _sky(str(b.sky)))
	_sky_mat.set_shader_parameter("pano_mix", 0.0 if a.sky == b.sky else e)
	_sky_mat.set_shader_parameter("tint", Vector3(tint.r, tint.g, tint.b))
	_sky_mat.set_shader_parameter("haze_col", fog)
	_sky_mat.set_shader_parameter("low_col", fog.lerp(Color(1, 1, 1), 0.3))
	_cloud_mat.set_shader_parameter("haze_col", fog)
	_cloud_mat.set_shader_parameter("top_col", (a.top as Color).lerp(b.top, e))
	_cloud_mat.set_shader_parameter("shade_col", (a.shade as Color).lerp(b.shade, e))
	_cloud_mat.set_shader_parameter("glow", lerpf(float(a.sea_glow), float(b.sea_glow), e))
	sun.light_color = (a.sun as Color).lerp(b.sun, e)
	sun.light_energy = lerpf(float(a.sun_e), float(b.sun_e), e)
	env.fog_light_color = fog
	env.fog_density = lerpf(float(a.fog_d), float(b.fog_d), e)
	env.ambient_light_energy = lerpf(float(a.amb), float(b.amb), e)
	env.adjustment_saturation = lerpf(float(a.sat), float(b.sat), e)
	for r in _rings:
		var m := (r as MeshInstance3D).material_override as StandardMaterial3D
		if m != null:
			m.albedo_color = Color(1, 1, 1).lerp(Color(tint.r, tint.g, tint.b) * 0.5 + fog * 0.5, 0.8)
	_set_ambient(str(b.ambient) if e > 0.5 else str(a.ambient))
	if started:
		return str(b.name)
	return ""


func _sky(path: String) -> Texture2D:
	if not _skies.has(path):
		_skies[path] = load(path)
	return _skies[path]


# ---------------------------------------------------------------- ambient particles

## Kind: colour, count, size, velocity (x sideways, y up), lifetime, glow.
const AMBIENT := {
	"pollen": [Color(1.0, 0.92, 0.55), 24, 0.06, Vector2(0.2, 0.15), 5.0, 1.6],
	"snow": [Color(1.0, 1.0, 1.0), 90, 0.07, Vector2(0.6, -1.6), 4.5, 0.0],
	"sand": [Color(0.92, 0.80, 0.6), 60, 0.05, Vector2(5.0, 0.1), 2.5, 0.0],
	"embers": [Color(1.0, 0.45, 0.12), 50, 0.06, Vector2(0.4, 1.4), 3.5, 4.0],
	"bubbles": [Color(0.75, 0.95, 1.0), 45, 0.08, Vector2(0.1, 1.2), 4.0, 0.6],
}


func _set_ambient(kind: String) -> void:
	if kind == _amb_kind:
		return
	_amb_kind = kind
	for k in _ambient:
		(_ambient[k] as CPUParticles3D).emitting = false
	if not AMBIENT.has(kind) or "--noambient" in OS.get_cmdline_user_args():
		return
	if not _ambient.has(kind):
		_ambient[kind] = _make_ambient(AMBIENT[kind])
	(_ambient[kind] as CPUParticles3D).emitting = true


func _make_ambient(d: Array) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var col: Color = d[0]
	p.amount = int(d[1])
	p.lifetime = float(d[4])
	p.preprocess = float(d[4])
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(16, 7, 16)
	var v: Vector2 = d[3]
	p.direction = Vector3(v.x, v.y, 0.0).normalized()
	p.spread = 25.0
	p.initial_velocity_min = v.length() * 0.6
	p.initial_velocity_max = v.length()
	p.gravity = Vector3.ZERO
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.3
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.0))
	fade.add_point(0.2, Color(1, 1, 1, 1.0))
	fade.add_point(0.8, Color(1, 1, 1, 1.0))
	fade.set_color(fade.get_point_count() - 1, Color(1, 1, 1, 0.0))
	p.color_ramp = fade
	var q := QuadMesh.new()
	q.size = Vector2.ONE * float(d[2])
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_color = col
	m.albedo_texture = Runner._soft_dot()
	if float(d[5]) > 0.0:
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = float(d[5])
	q.material = m
	p.mesh = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.emitting = false
	add_child(p)
	return p


func follow(cam_pos: Vector3) -> void:
	for k in _ambient:
		(_ambient[k] as Node3D).position = cam_pos + Vector3(0, -1.0, 0)
	for r in _rings:
		(r as Node3D).position = Vector3(cam_pos.x, 0.0, cam_pos.z)
	_clouds.position.x = cam_pos.x
	_clouds.position.z = cam_pos.z
