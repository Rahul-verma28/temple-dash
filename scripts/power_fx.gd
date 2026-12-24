class_name PowerFx
extends Node3D
## Visual auras around the runner while a power-up is active, plus the burst when one is taken.
##   magnet: two spinning field rings in magnet red and a swirl of sparks pulled in toward the body
##   shield: a glowing honeycomb bubble that ripples when it saves you
##   boost:  a fiery aero-shell in front, streaks trailing behind, warm glow on the runner
## Each aura flickers during its last 1.5 seconds so the player knows it is running out.
## Child of the Runner node (which faces -Z, feet at y = 0).

const MAGNET_COL := Color(1.0, 0.25, 0.18)
const SHIELD_COL := Color(0.3, 0.78, 1.0)
const BOOST_COL := Color(1.0, 0.6, 0.12)
const WARN_TIME := 1.5

const BUBBLE_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, cull_back, depth_draw_never, shadows_disabled;
uniform vec4 col : source_color = vec4(0.3, 0.78, 1.0, 1.0);
uniform float strength = 1.0;
uniform float hit = 0.0;
uniform float cells = 1.0;
void fragment() {
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float rim = pow(1.0 - facing, 2.2);
	// Honeycomb-like cells drifting slowly up the bubble.
	vec2 uv = UV * vec2(26.0, 13.0) + vec2(0.0, -TIME * 0.25);
	uv.x += step(1.0, mod(floor(uv.y), 2.0)) * 0.5;
	vec2 g = abs(fract(uv) - 0.5);
	float edge = smoothstep(0.40, 0.5, max(g.x * 1.15, g.y));
	float sweep = smoothstep(0.92, 1.0, sin(UV.y * 6.2832 - TIME * 2.4)) * 0.35;
	float a = rim * 0.95 + edge * cells * (0.10 + rim * 0.5) + sweep * rim + 0.03;
	a = a * strength + hit * (0.35 + rim);
	ALBEDO = col.rgb * a;
}
"""

static var _shader: Shader = null    # compiled once, shared by every bubble and burst
var _t := 0.0
var _magnet: Node3D
var _mag_rings: Array[MeshInstance3D] = []
var _mag_sparks: CPUParticles3D
var _shield: MeshInstance3D
var _shield_mat: ShaderMaterial
var _shield_hit := 0.0
var _boost: Node3D
var _boost_mat: ShaderMaterial
var _boost_streaks: CPUParticles3D
var _boost_light: OmniLight3D
var _glow_light: OmniLight3D


func _ready() -> void:
	_build_magnet()
	_build_shield()
	_build_boost()
	_glow_light = OmniLight3D.new()
	_glow_light.position = Vector3(0, 1.0, 0)
	_glow_light.omni_range = 3.2
	_glow_light.light_energy = 0.0
	add_child(_glow_light)


static func _add_mat(c: Color, energy: float = 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(c.r * energy, c.g * energy, c.b * energy, 1.0)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.no_depth_test = false
	m.disable_receive_shadows = true
	return m


static func _sparks(c: Color, size: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var m := _add_mat(c, 1.4)
	m.albedo_texture = Runner._soft_dot()
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	q.material = m
	p.mesh = q
	p.gravity = Vector3.ZERO
	var fade := Curve.new()
	fade.add_point(Vector2(0, 0.2))
	fade.add_point(Vector2(0.3, 1.0))
	fade.add_point(Vector2(1, 0))
	p.scale_amount_curve = fade
	return p


func _bubble_mat(c: Color, cells: float) -> ShaderMaterial:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = BUBBLE_SHADER
	var m := ShaderMaterial.new()
	m.shader = _shader
	m.set_shader_parameter("col", c)
	m.set_shader_parameter("cells", cells)
	return m


func _build_magnet() -> void:
	_magnet = Node3D.new()
	_magnet.position = Vector3(0, 0.95, 0)
	_magnet.visible = false
	add_child(_magnet)
	for i in 2:
		var tor := TorusMesh.new()
		tor.inner_radius = 0.9 - i * 0.12
		tor.outer_radius = 1.0 - i * 0.12
		tor.rings = 40
		tor.ring_segments = 6
		tor.material = _add_mat(MAGNET_COL if i == 0 else Color(0.45, 0.6, 1.0), 1.2)
		var r := MeshInstance3D.new()
		r.mesh = tor
		r.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_magnet.add_child(r)
		_mag_rings.append(r)
	# Sparks born on a wide sphere and pulled into the body: the field drawing things in.
	_mag_sparks = _sparks(MAGNET_COL, 0.09)
	_mag_sparks.amount = 44
	_mag_sparks.lifetime = 0.55
	_mag_sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE_SURFACE
	_mag_sparks.emission_sphere_radius = 2.0
	_mag_sparks.radial_accel_min = -14.0
	_mag_sparks.radial_accel_max = -10.0
	_mag_sparks.tangential_accel_min = 3.0
	_mag_sparks.tangential_accel_max = 5.0
	_mag_sparks.emitting = false
	_magnet.add_child(_mag_sparks)


func _build_shield() -> void:
	_shield_mat = _bubble_mat(SHIELD_COL, 1.0)
	var sp := SphereMesh.new()
	sp.radius = 1.0
	sp.height = 2.0
	sp.radial_segments = 32
	sp.rings = 16
	sp.material = _shield_mat
	_shield = MeshInstance3D.new()
	_shield.mesh = sp
	_shield.scale = Vector3(0.95, 1.18, 0.95)
	_shield.position = Vector3(0, 0.95, 0)
	_shield.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shield.visible = false
	add_child(_shield)


func _build_boost() -> void:
	_boost = Node3D.new()
	_boost.visible = false
	add_child(_boost)
	# Aero-shell: a stretched glowing hull pushed ahead of the runner, like re-entry heat.
	_boost_mat = _bubble_mat(BOOST_COL, 0.0)
	var sp := SphereMesh.new()
	sp.radius = 1.0
	sp.height = 2.0
	sp.radial_segments = 24
	sp.rings = 12
	sp.material = _boost_mat
	var shell := MeshInstance3D.new()
	shell.mesh = sp
	shell.position = Vector3(0, 0.95, -0.35)
	shell.scale = Vector3(0.85, 1.1, 1.45)
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_boost.add_child(shell)
	# Streaks left behind in the world as the runner tears forward.
	_boost_streaks = _sparks(BOOST_COL, 0.12)
	_boost_streaks.amount = 40
	_boost_streaks.lifetime = 0.35
	_boost_streaks.local_coords = false
	_boost_streaks.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_boost_streaks.emission_box_extents = Vector3(0.5, 0.8, 0.3)
	_boost_streaks.position = Vector3(0, 0.95, 0.3)
	_boost_streaks.direction = Vector3(0, 0.3, 1)
	_boost_streaks.spread = 15.0
	_boost_streaks.initial_velocity_min = 1.0
	_boost_streaks.initial_velocity_max = 3.0
	_boost_streaks.emitting = false
	_boost.add_child(_boost_streaks)


## Called every frame with the seconds left on each power (0 = off).
func set_levels(magnet_t: float, shield_t: float, boost_t: float, dt: float) -> void:
	_t += dt
	_shield_hit = maxf(0.0, _shield_hit - dt * 2.5)
	var warm := Color(0, 0, 0)
	var energy := 0.0
	# Magnet
	var mag_on := magnet_t > 0.0
	_magnet.visible = mag_on
	_mag_sparks.emitting = mag_on
	if mag_on:
		var k := _blink(magnet_t)
		_mag_rings[0].rotation = Vector3(0.5 + sin(_t * 1.3) * 0.25, _t * 3.2, 0.3)
		_mag_rings[1].rotation = Vector3(-0.6 + cos(_t * 1.1) * 0.25, -_t * 4.1, -0.2)
		var pulse := 1.0 + sin(_t * 9.0) * 0.05
		_magnet.scale = Vector3.ONE * pulse * lerpf(0.6, 1.0, k)
		for r in _mag_rings:
			r.transparency = 1.0 - k
		warm += MAGNET_COL
		energy += 0.9 * k
	# Shield
	var sh_on := shield_t > 0.0 or _shield_hit > 0.0
	_shield.visible = sh_on
	if sh_on:
		var k2 := _blink(shield_t) if shield_t > 0.0 else _shield_hit
		_shield_mat.set_shader_parameter("strength", k2)
		_shield_mat.set_shader_parameter("hit", _shield_hit)
		var wob := 1.0 + sin(_t * 6.0) * 0.015 + _shield_hit * 0.12
		_shield.scale = Vector3(0.95 * wob, 1.18 / wob * (1.0 + _shield_hit * 0.1), 0.95 * wob)
		_shield.rotation.y = _t * 0.4
		warm += SHIELD_COL
		energy += 0.8 * k2
	# Boost
	var b_on := boost_t > 0.0
	_boost.visible = b_on
	_boost_streaks.emitting = b_on
	if b_on:
		var k3 := _blink(boost_t)
		_boost_mat.set_shader_parameter("strength", (0.75 + sin(_t * 25.0) * 0.12) * k3)
		warm += BOOST_COL
		energy += 1.2 * k3
	_glow_light.visible = energy > 0.01
	if energy > 0.01:
		_glow_light.light_color = warm.clamp(Color(0, 0, 0), Color(1, 1, 1))
		_glow_light.light_energy = energy


## 1 while plenty of time is left; flickers faster and faster in the last WARN_TIME seconds.
func _blink(left: float) -> float:
	if left > WARN_TIME:
		return 1.0
	var rate := lerpf(16.0, 7.0, left / WARN_TIME)
	return 0.25 + 0.75 * (0.5 + 0.5 * signf(sin(_t * rate)))


## Keep everything drawing but nearly invisible (pre-warm at run start).
func dim() -> void:
	_shield_mat.set_shader_parameter("strength", 0.01)
	_boost_mat.set_shader_parameter("strength", 0.01)
	for r in _mag_rings:
		r.transparency = 0.99
	_glow_light.light_energy = 0.0
	_mag_sparks.emitting = false
	_boost_streaks.emitting = false


## The shield took a hit for the runner.
func shield_hit() -> void:
	_shield_hit = 1.0


## Burst when a power-up (or gem, or mystery box) is taken: a ground shock ring, a rising column
## of light and a spray of sparks in the pickup's colour.
func burst(kind: String) -> void:
	var c: Color = {"magnet": MAGNET_COL, "shield": SHIELD_COL, "boost": BOOST_COL,
		"gem": Color(0.2, 0.95, 0.85), "box": Color(1.0, 0.82, 0.3)}.get(kind, Color.WHITE)
	var ring := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 0.9
	tor.outer_radius = 1.0
	tor.rings = 40
	tor.ring_segments = 4
	var rm := _add_mat(c, 1.6)
	tor.material = rm
	ring.mesh = tor
	ring.position = Vector3(0, 0.08, 0)
	ring.scale = Vector3(0.3, 1.0, 0.3)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)
	var col := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.55
	cyl.bottom_radius = 0.75
	cyl.height = 3.2
	cyl.radial_segments = 16
	cyl.cap_top = false
	cyl.cap_bottom = false
	var cm := _bubble_mat(c, 0.0)
	cyl.material = cm
	col.mesh = cyl
	col.position = Vector3(0, 1.6, 0)
	col.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(col)
	var sp := _sparks(c, 0.14)
	sp.one_shot = true
	sp.explosiveness = 0.9
	sp.amount = 36
	sp.lifetime = 0.7
	sp.position = Vector3(0, 1.0, 0)
	sp.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	sp.emission_sphere_radius = 0.4
	sp.direction = Vector3.UP
	sp.spread = 180.0
	sp.initial_velocity_min = 3.0
	sp.initial_velocity_max = 6.0
	sp.gravity = Vector3(0, -6, 0)
	add_child(sp)
	sp.emitting = true
	var tw := create_tween().set_parallel(true)
	tw.tween_property(ring, "scale", Vector3(3.2, 1.0, 3.2), 0.45).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(rm, "albedo_color", Color(0, 0, 0, 1), 0.45)
	tw.tween_method(func(v: float): cm.set_shader_parameter("strength", v), 1.4, 0.0, 0.55)
	tw.tween_property(col, "scale", Vector3(0.4, 1.4, 0.4), 0.55)
	tw.chain().tween_callback(func():
		ring.queue_free()
		col.queue_free())
	get_tree().create_timer(1.0).timeout.connect(sp.queue_free)
