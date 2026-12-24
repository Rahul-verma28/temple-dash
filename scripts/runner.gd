class_name Runner
extends Node3D
## The player. Lives on one Seg at a time: a = metres along it, x = metres to the right,
## y = height above the walkway. Turning at a corner moves it onto the next Seg.

var seg: Seg
var a := 0.0
var x := 0.0
var lane := 0
var tilt := 0.0                 # -1..1 from phone tilt: slides the runner a little within the lane
var y := 0.0
var vy := 0.0
var grounded := true
var height := Cfg.PLAYER_HEIGHT
var dead := false
var falling := false
var travelled := 0.0
var queued_turn := 0

var model: Node3D
var shadow: MeshInstance3D
var yaw := 0.0                       # smoothed facing, radians
var _slide_t := 0.0
var _anim: AnimationPlayer = null
var _anim_map: Dictionary = {}
var _parts: Dictionary = {}
var _current_key := ""
var _phase := 0.0
var _lean := 0.0
var _xv := 0.0            # sideways velocity of the lane spring
var _turn_in := 0.0       # small yaw toward the sidestep
var _puffs: Array[CPUParticles3D] = []   # pooled one-shot dust bursts (footfalls, landings)
var _puff_i := 0
var _slide_dust: CPUParticles3D
var _light: OmniLight3D
var _trail: CPUParticles3D           # the outfit's signature trail (Characters "trail")
var _step_half := 0
var _jump_buf := 0.0                 # a jump swiped just before landing fires on landing
var _stumble_t := 0.0                # stumble animation time left (plays over the run)
var hang_y := -1.0                    # >= 0 while hanging from a zip-line (feet height)
var cart: Node3D = null               # mine cart the runner rides in (set piece)
var death_key := "death"             # "death" knocked back, "trip" pitched forward

signal landed
signal jumped
signal slid


func setup(char_id: String) -> void:
	if model != null:
		model.queue_free()
	model = Characters.build(char_id)
	add_child(model)
	_parts = model.get_meta("parts", {})
	_anim = Characters.find_anim_player(model)
	_anim_map = Characters.anim_map(_anim) if _anim != null else {}
	_current_key = ""
	_make_trail(str(Characters.get_def(char_id).get("trail", "")))
	if shadow == null:
		# Soft contact shadow under the feet (the sun casts the real shadow).
		var disc := PlaneMesh.new()
		disc.size = Vector2(1.4, 1.4)
		var grad := Gradient.new()
		grad.set_color(0, Color(0, 0, 0, 0.55))
		grad.set_color(1, Color(0, 0, 0, 0.0))
		var gt := GradientTexture2D.new()
		gt.gradient = grad
		gt.fill = GradientTexture2D.FILL_RADIAL
		gt.fill_from = Vector2(0.5, 0.5)
		gt.fill_to = Vector2(1.0, 0.5)
		gt.width = 64
		gt.height = 64
		var m := StandardMaterial3D.new()
		m.albedo_texture = gt
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		disc.material = m
		shadow = MeshInstance3D.new()
		shadow.mesh = disc
		shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(shadow)
		# Warm fill light so the runner reads well against the dark scenery.
		_light = OmniLight3D.new()
		_light.light_color = Color(1.0, 0.85, 0.65)
		_light.light_energy = 0.7
		_light.omni_range = 4.0
		_light.position = Vector3(0, 2.4, 1.6)
		add_child(_light)
		_make_dust()


## Sideways speed of the lane spring (m/s), for camera roll.
func side_velocity() -> float:
	return _xv


func set_seg(s: Seg, start_a: float, start_x: float) -> void:
	seg = s
	a = start_a
	x = start_x
	_xv = 0.0
	yaw = _target_yaw()


func step(dt: float, speed: float) -> void:
	if dead:
		_update_death(dt)
		return
	a += speed * dt
	travelled += speed * dt
	var target_x := clampf(float(lane) * Cfg.LANE_WIDTH + tilt * 1.2, -Cfg.PATH_HALF_WIDTH + 0.4, Cfg.PATH_HALF_WIDTH - 0.4)
	# Critically damped spring: the body accelerates into the sidestep and settles without the
	# instant jerk of a plain lerp. Lean and a small yaw follow the sideways velocity.
	var w := Cfg.LANE_LERP
	var n := int(ceilf(dt / 0.012))
	var h := dt / float(n)
	for i in n:
		_xv += (w * w * (target_x - x) - 2.0 * w * _xv) * h
		x += _xv * h
	_lean = lerpf(_lean, clampf(-_xv * 0.032, -0.3, 0.3), 1.0 - exp(-14.0 * dt))
	_turn_in = lerpf(_turn_in, clampf(-_xv * 0.03, -0.28, 0.28), 1.0 - exp(-12.0 * dt))
	if hang_y >= 0.0:
		y = lerpf(y, hang_y, 1.0 - exp(-10.0 * dt))
		vy = 0.0
		grounded = false
	elif not grounded:
		vy -= Cfg.GRAVITY * dt
		y += vy * dt
		if y <= 0.0 and vy <= 0.0:
			y = 0.0
			vy = 0.0
			grounded = true
			landed.emit()
			Sfx.play("land")
			_puff(12, 1.6)
			if _jump_buf > 0.0:
				_jump_buf = 0.0
				jump()
	if _slide_t > 0.0:
		_slide_t -= dt
		if _slide_t <= 0.0:
			height = Cfg.PLAYER_HEIGHT
	_jump_buf = maxf(0.0, _jump_buf - dt)
	_phase += dt * speed
	yaw = lerp_angle(yaw, _target_yaw(), 1.0 - exp(-14.0 * dt))
	_update_visuals(dt, speed)


func jump() -> void:
	if dead or hang_y >= 0.0:
		return
	if not grounded:
		_jump_buf = 0.2
		return
	vy = Cfg.JUMP_VELOCITY
	grounded = false
	_cancel_slide()
	_current_key = ""
	Sfx.play("jump")
	jumped.emit()


func slide() -> void:
	if dead or hang_y >= 0.0:
		return
	if grounded:
		_slide_t = Cfg.SLIDE_TIME
		height = Cfg.SLIDE_HEIGHT
		_current_key = ""
		Sfx.play("slide")
		slid.emit()
	else:
		vy = -Cfg.JUMP_VELOCITY * 1.8
		_slide_t = Cfg.SLIDE_TIME
		height = Cfg.SLIDE_HEIGHT


func is_sliding() -> bool:
	return _slide_t > 0.0


func change_lane(dir: int) -> bool:
	if dead:
		return false
	var nl := clampi(lane + dir, -1, 1)
	if nl == lane:
		return false
	lane = nl
	return true


## Move onto the next segment at a corner. The position is carried over, so a late or early
## turn lands a little to one side and slides into the nearest lane.
func turn_onto(next: Seg, turn: int) -> void:
	var rel := a - seg.length
	var na: float
	var nx: float
	if turn > 0:
		na = x
		nx = -rel
	else:
		na = -x
		nx = rel
	seg = next
	a = na
	x = clampf(nx, -Cfg.PATH_HALF_WIDTH + 0.3, Cfg.PATH_HALF_WIDTH - 0.3)
	_xv = 0.0
	lane = clampi(int(roundf(x / Cfg.LANE_WIDTH)), -1, 1)
	queued_turn = 0


func place() -> void:
	var pos := seg.point(a, x, y)
	transform = Transform3D(Basis(Vector3.UP, yaw), pos)
	shadow.position = Vector3(0, -y + 0.03, 0)
	var s := clampf(1.0 - y * 0.25, 0.4, 1.0)
	shadow.scale = Vector3(s, 1.0, s)
	shadow.visible = not falling


func die(fall: bool, key: String = "death") -> void:
	if dead:
		return
	dead = true
	falling = fall
	death_key = key if _anim_map.has(key) else "death"
	_stumble_t = 0.0
	_cancel_slide()
	_current_key = ""


## Trip-and-recover animation (clipped a boulder); the run carries on underneath.
## Put the runner in (or take them out of) a mine cart.
func set_cart(on: bool) -> void:
	if on and cart == null:
		cart = Node3D.new()
		add_child(cart)
		var wood := StandardMaterial3D.new()
		wood.albedo_color = Color(0.36, 0.24, 0.14)
		wood.roughness = 0.9
		var iron := StandardMaterial3D.new()
		iron.albedo_color = Color(0.3, 0.3, 0.32)
		iron.metallic = 0.8
		iron.roughness = 0.4
		var parts := [[Vector3(0, 0.32, 0), Vector3(1.0, 0.1, 1.5), wood],
			[Vector3(-0.5, 0.62, 0), Vector3(0.08, 0.6, 1.5), wood], [Vector3(0.5, 0.62, 0), Vector3(0.08, 0.6, 1.5), wood],
			[Vector3(0, 0.62, -0.74), Vector3(1.0, 0.6, 0.08), wood], [Vector3(0, 0.62, 0.74), Vector3(1.0, 0.6, 0.08), wood],
			[Vector3(0, 0.94, -0.74), Vector3(1.1, 0.06, 0.12), iron], [Vector3(0, 0.94, 0.74), Vector3(1.1, 0.06, 0.12), iron]]
		for pdef in parts:
			var mi := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = pdef[1]
			bm.material = pdef[2]
			mi.mesh = bm
			mi.position = pdef[0]
			cart.add_child(mi)
		for wx in [-0.45, 0.45]:
			for wz in [-0.5, 0.5]:
				var w := MeshInstance3D.new()
				var cm := CylinderMesh.new()
				cm.top_radius = 0.2
				cm.bottom_radius = 0.2
				cm.height = 0.1
				cm.material = iron
				w.mesh = cm
				w.rotation.z = PI * 0.5
				w.position = Vector3(wx, 0.2, wz)
				w.set_meta("wheel", true)
				cart.add_child(w)
		var sparks := CPUParticles3D.new()
		sparks.amount = 16
		sparks.lifetime = 0.25
		sparks.direction = Vector3(0, 1, 1)
		sparks.spread = 30.0
		sparks.initial_velocity_min = 2.0
		sparks.initial_velocity_max = 4.0
		sparks.scale_amount_min = 0.03
		sparks.scale_amount_max = 0.05
		var sm := StandardMaterial3D.new()
		sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		sm.albedo_color = Color(1.0, 0.75, 0.3)
		var sq := QuadMesh.new()
		sq.size = Vector2(1, 1)
		sq.material = sm
		sparks.mesh = sq
		sparks.position = Vector3(0, 0.05, 0.6)
		cart.add_child(sparks)
		if model != null:
			model.position.y = 0.28
	elif not on and cart != null:
		cart.queue_free()
		cart = null
		if model != null:
			model.position.y = 0.0


func stumble() -> void:
	_stumble_t = 0.7
	_current_key = ""


func revive() -> void:
	_stumble_t = 0.0
	_xv = 0.0
	dead = false
	falling = false
	grounded = true
	y = 0.0
	vy = 0.0
	_current_key = ""
	if model != null:
		model.rotation = Vector3.ZERO
		model.position = Vector3.ZERO
		model.scale = Vector3.ONE


func _target_yaw() -> float:
	# Basis(UP, yaw) faces -Z at yaw 0; heading h turns right by h quarter turns.
	return -float(seg.heading) * PI * 0.5


func _cancel_slide() -> void:
	_slide_t = 0.0
	height = Cfg.PLAYER_HEIGHT


func _update_death(dt: float) -> void:
	if falling:
		vy -= Cfg.GRAVITY * 0.6 * dt
		y += vy * dt
		a += 3.0 * dt
	if _anim != null:
		if falling:
			_play_key("airfall" if _anim_map.has("airfall") else "jump", 1.0)
		else:
			_play_key(death_key, 1.0)
	elif not falling and model != null:
		model.rotation.x = lerpf(model.rotation.x, 1.35, 1.0 - exp(-7.0 * dt))


func _update_visuals(dt: float, speed: float) -> void:
	if model == null:
		return
	model.rotation.z = _lean
	model.rotation.y = _turn_in
	if _slide_dust != null:
		_slide_dust.emitting = _slide_t > 0.0 and grounded
	if _anim != null:
		var key := "run"
		var spd := clampf(speed / 11.5 * 1.3, 1.25, 1.65)
		_stumble_t = maxf(0.0, _stumble_t - dt)
		if hang_y >= 0.0:
			key = "pose_ready" if _anim_map.has("pose_ready") else "jump"
			spd = 0.6
		elif cart != null and grounded and _slide_t <= 0.0:
			key = "idle" if _anim_map.has("idle") else "run"
			spd = 1.0
		elif not grounded and _slide_t <= 0.0:
			key = "jump"
			spd = 1.0
		elif _slide_t > 0.0:
			key = "slide"
			spd = 1.0
		elif _stumble_t > 0.0 and _anim_map.has("stumble"):
			key = "stumble"
			spd = 1.0
		_play_key(key, spd)
		return
	_procedural_pose(dt)


func _play_key(key: String, spd: float) -> void:
	if _anim == null:
		return
	_anim.speed_scale = spd
	if _current_key == key:
		if key == "run" and _anim.current_animation_length > 0.0:
			# Two footfalls per run loop.
			var ph := fmod(_anim.current_animation_position / _anim.current_animation_length, 1.0)
			var half := int(ph * 2.0)
			if half != _step_half:
				_step_half = half
				Sfx.step()
				_puff(4)
		return
	_current_key = key
	if _anim_map.has(key):
		_anim.play(_anim_map[key], 0.08 if key in ["jump", "slide", "stumble", "trip"] else 0.15)


func _procedural_pose(dt: float) -> void:
	if _parts.is_empty():
		return
	var leg_l: Node3D = _parts.legL
	var leg_r: Node3D = _parts.legR
	var arm_l: Node3D = _parts.armL
	var arm_r: Node3D = _parts.armR
	var k := 1.0 - exp(-18.0 * dt)
	var squash := 0.55 if _slide_t > 0.0 else 1.0
	model.scale.y = lerpf(model.scale.y, squash, k)
	if not grounded:
		leg_l.rotation.x = lerpf(leg_l.rotation.x, -0.6, k)
		leg_r.rotation.x = lerpf(leg_r.rotation.x, 0.5, k)
		arm_l.rotation.x = lerpf(arm_l.rotation.x, -2.6, k)
		arm_r.rotation.x = lerpf(arm_r.rotation.x, -2.6, k)
		model.position.y = 0.0
		return
	var c := sin(_phase * 0.9)
	leg_l.rotation.x = c * 0.9
	leg_r.rotation.x = -c * 0.9
	arm_l.rotation.x = -c * 0.7
	arm_r.rotation.x = c * 0.7
	model.position.y = absf(c) * 0.06


# ---------------------------------------------------------------- dust

func _dust_particles(amount: int) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = 0.7
	p.local_coords = false
	p.direction = Vector3(0, 1, 0.6)
	p.spread = 70.0
	p.initial_velocity_min = 0.6
	p.initial_velocity_max = 1.6
	p.gravity = Vector3(0, 0.25, 0)
	p.damping_min = 2.0
	p.damping_max = 3.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.15
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.0
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.35))
	grow.add_point(Vector2(1, 1.0))
	p.scale_amount_curve = grow
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.5))
	fade.set_color(1, Color(1, 1, 1, 0.0))
	p.color_ramp = fade
	var q := QuadMesh.new()
	q.size = Vector2(0.55, 0.55)
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/dust.gdshader")
	q.material = m
	p.mesh = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


func _make_dust() -> void:
	for i in 4:
		var p := _dust_particles(12)
		p.one_shot = true
		p.explosiveness = 1.0
		p.emitting = false
		add_child(p)
		_puffs.append(p)
	_slide_dust = _dust_particles(24)
	_slide_dust.emitting = false
	_slide_dust.lifetime = 0.8
	_slide_dust.initial_velocity_max = 2.4
	_slide_dust.emission_sphere_radius = 0.35
	_slide_dust.position = Vector3(0, 0.1, 0.4)
	add_child(_slide_dust)


## A burst of dust where the feet are (n particles, size multiplier k).
func _puff(n: int, k: float = 1.0) -> void:
	if _puffs.is_empty() or not grounded:
		return
	var p := _puffs[_puff_i]
	_puff_i = (_puff_i + 1) % _puffs.size()
	p.amount = n
	p.scale_amount_min = 0.5 * k
	p.scale_amount_max = 1.0 * k
	p.initial_velocity_max = 1.6 * k
	p.global_position = global_position - Vector3.UP * (y - 0.08) + global_basis.z * 0.25
	p.restart()


# ---------------------------------------------------------------- outfit trail

const TRAILS := {
	# colour, glow, rise (+up / -down), spin, size
	"embers": [Color(1.0, 0.55, 0.15), 3.0, 1.4, 0.0, 0.11],
	"frost": [Color(0.75, 0.92, 1.0), 2.4, -0.4, 0.0, 0.1],
	"leaves": [Color(0.45, 0.85, 0.3), 0.9, -0.6, 6.0, 0.15],
	"gold": [Color(1.0, 0.82, 0.3), 2.6, 0.5, 0.0, 0.1],
	"shadow": [Color(0.5, 0.25, 0.8), 1.5, 0.6, 0.0, 0.24],
}


## Small particle trail that sets each outfit apart (about 16 particles, unshaded, no shadows).
func _make_trail(kind: String) -> void:
	if _trail != null:
		_trail.queue_free()
		_trail = null
	if not TRAILS.has(kind):
		return
	var t: Array = TRAILS[kind]
	var col: Color = t[0]
	var p := CPUParticles3D.new()
	p.amount = 20
	p.lifetime = 0.7
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(0.28, 0.5, 0.15)
	p.position = Vector3(0, 1.0, 0.25)
	p.direction = Vector3(0, signf(float(t[2])), 0)
	p.spread = 35.0
	p.initial_velocity_min = absf(float(t[2])) * 0.5
	p.initial_velocity_max = absf(float(t[2]))
	p.gravity = Vector3.ZERO
	p.angular_velocity_min = -float(t[3]) * 60.0
	p.angular_velocity_max = float(t[3]) * 60.0
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.0
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.0))
	fade.add_point(0.15, Color(1, 1, 1, 1.0))
	fade.set_color(fade.get_point_count() - 1, Color(1, 1, 1, 0.0))
	p.color_ramp = fade
	var q := QuadMesh.new()
	q.size = Vector2.ONE * float(t[4])
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color(col.r * float(t[1]), col.g * float(t[1]), col.b * float(t[1])) if float(t[1]) <= 1.0 else col
	if float(t[1]) > 1.0:
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = float(t[1])
	m.albedo_texture = _soft_dot()
	q.material = m
	p.mesh = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	_trail = p


static var _dot_tex: GradientTexture2D
static func _soft_dot() -> GradientTexture2D:
	if _dot_tex == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		_dot_tex = GradientTexture2D.new()
		_dot_tex.gradient = g
		_dot_tex.fill = GradientTexture2D.FILL_RADIAL
		_dot_tex.fill_from = Vector2(0.5, 0.5)
		_dot_tex.fill_to = Vector2(0.5, 0.0)
		_dot_tex.width = 32
		_dot_tex.height = 32
	return _dot_tex
