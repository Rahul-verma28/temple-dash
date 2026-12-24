class_name Chaser
extends Node3D
## The beast that chases the runner. It follows the runner's own trail, `gap` metres behind,
## so it takes the corners exactly where the runner did. Built from primitives.

var gap := Cfg.CHASE_NEAR
var target_gap := Cfg.CHASE_NEAR

var _trail: Array = []          # [{d, pos, yaw}], newest last
var _phase := 0.0
var _arm_l: Node3D
var _arm_r: Node3D
var _leg_l: Node3D
var _leg_r: Node3D
var _body: Node3D
var _head: Node3D


const BEAST_GLB := "res://assets/characters/beast.glb"

var _anim: AnimationPlayer = null
var _anims: Dictionary = {}
var _attacking := false


func _ready() -> void:
	_body = Node3D.new()
	_body.scale = Vector3.ONE * 0.56
	_body.position.x = 0.8
	add_child(_body)
	if ResourceLoader.exists(BEAST_GLB):
		# A real model (rigged, with a run animation) replaces the shadow demon.
		var inst: Node3D = (load(BEAST_GLB) as PackedScene).instantiate()
		inst.rotation.y = PI * 0.5
		inst.scale = Vector3.ONE * 3.6
		_body.add_child(inst)
		_matte(inst)
		var eyes := OmniLight3D.new()
		eyes.light_color = Color(1.0, 0.22, 0.08)
		eyes.light_energy = 1.2
		eyes.omni_range = 1.6
		eyes.position = Vector3(0, 2.7, -0.9)
		_body.add_child(eyes)
		_anim = Characters.find_anim_player(inst)
		if _anim != null:
			_anims = Characters.anim_map(_anim)
			if _anims.has("run"):
				_anim.play(_anims["run"])
		_head = Node3D.new()
		_arm_l = Node3D.new()
		_arm_r = Node3D.new()
		_leg_l = Node3D.new()
		_leg_r = Node3D.new()
		return
	# Shadow demon: near-black body with a cold rim light, glowing eyes and a smoke trail.
	var fur := StandardMaterial3D.new()
	fur.albedo_color = Color(0.025, 0.022, 0.035)
	fur.roughness = 1.0
	fur.rim_enabled = true
	fur.rim = 0.45
	fur.rim_tint = 0.0
	var skin := fur.duplicate() as StandardMaterial3D
	skin.albedo_color = Color(0.06, 0.04, 0.05)
	var eye := Art.mat(null, Color(1.0, 0.25, 0.08), 0.4, Color(1.0, 0.2, 0.04), 7.0, 0.0, true)
	var horn := Art.mat(null, Color(0.20, 0.17, 0.15), 0.5)
	_part(_body, _sphere(1.0), fur, Vector3(0, 2.1, 0), Vector3(1.3, 1.15, 1.0))       # chest
	_part(_body, _sphere(0.8), fur, Vector3(0, 1.35, 0.25), Vector3(1.0, 0.9, 0.85))     # belly
	_part(_body, _sphere(0.7), fur, Vector3(0, 2.75, 0.1), Vector3(1.6, 0.6, 0.9))       # shoulders
	_head = Node3D.new()
	_head.position = Vector3(0, 3.0, -0.6)
	_body.add_child(_head)
	_part(_head, _sphere(0.55), fur, Vector3.ZERO, Vector3(1.0, 0.85, 1.05))
	_part(_head, _sphere(0.36), skin, Vector3(0, -0.2, -0.38), Vector3(1.15, 0.75, 0.9))  # muzzle
	for sx in [-1.0, 1.0]:
		_part(_head, _sphere(0.075), eye, Vector3(sx * 0.2, 0.06, -0.48), Vector3(1.4, 0.7, 1.0))
		var h := _part(_head, _cone(0.11, 0.7), horn, Vector3(sx * 0.36, 0.38, 0.0), Vector3.ONE)
		h.rotation = Vector3(-0.9, 0, -sx * 0.5)
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.25, 0.1)
	glow.light_energy = 1.5
	glow.omni_range = 2.2
	glow.position = Vector3(0, 0.1, -0.9)
	_head.add_child(glow)
	_arm_l = _limb(Vector3(-1.25, 2.6, 0), fur, skin, 1.8, 0.36)
	_arm_r = _limb(Vector3(1.25, 2.6, 0), fur, skin, 1.8, 0.36)
	_leg_l = _limb(Vector3(-0.55, 1.2, 0.2), fur, skin, 1.1, 0.38)
	_leg_r = _limb(Vector3(0.55, 1.2, 0.2), fur, skin, 1.1, 0.38)
	_body.add_child(_smoke())


func _smoke() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = 26
	p.lifetime = 1.1
	p.local_coords = false
	p.position = Vector3(0, 2.0, 0.4)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 1.1
	p.direction = Vector3(0, 1, 0.3)
	p.spread = 40.0
	p.initial_velocity_min = 0.3
	p.initial_velocity_max = 1.0
	p.gravity = Vector3(0, 0.8, 0)
	p.scale_amount_min = 0.8
	p.scale_amount_max = 1.6
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.6))
	curve.add_point(Vector2(1, 1.8))
	p.scale_amount_curve = curve
	var cr := Gradient.new()
	cr.set_color(0, Color(0.04, 0.03, 0.06, 0.55))
	cr.set_color(1, Color(0.04, 0.03, 0.06, 0.0))
	p.color_ramp = cr
	var q := QuadMesh.new()
	q.size = Vector2(1.0, 1.0)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var grad := Gradient.new()
	grad.set_color(0, Color(1, 1, 1, 1))
	grad.set_color(1, Color(1, 1, 1, 0))
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 48
	gt.height = 48
	m.albedo_texture = gt
	q.material = m
	p.mesh = q
	return p


func _sphere(r: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 12
	s.rings = 6
	return s


func _cone(r: float, h: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = 0.0
	c.bottom_radius = r
	c.height = h
	c.radial_segments = 6
	return c


func _part(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3, scl: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.scale = scl
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _limb(pivot: Vector3, fur: Material, skin: Material, length: float, r: float) -> Node3D:
	var p := Node3D.new()
	p.position = pivot
	_body.add_child(p)
	var cap := CapsuleMesh.new()
	cap.radius = r
	cap.height = length
	cap.radial_segments = 10
	cap.rings = 2
	_part(p, cap, fur, Vector3(0, -length * 0.5, 0), Vector3.ONE)
	_part(p, _sphere(r * 1.05), skin, Vector3(0, -length, -0.05), Vector3(1.0, 0.8, 1.3))
	return p


## Record where the runner is. d = total metres the runner has travelled.
func record(d: float, pos: Vector3, yaw_value: float) -> void:
	if _trail.is_empty() or d - float(_trail.back().d) > 0.25:
		_trail.append({"d": d, "pos": pos, "yaw": yaw_value})
	while _trail.size() > 400:
		_trail.pop_front()


func reset_trail() -> void:
	_trail.clear()


func update(dt: float, runner_d: float, speed: float) -> void:
	gap = lerpf(gap, target_gap, 1.0 - exp(-1.2 * dt))
	_phase += dt * maxf(speed, 4.0) * 0.55
	var want := runner_d - gap
	var p: Dictionary = {}
	for i in range(_trail.size() - 1, -1, -1):
		var e: Dictionary = _trail[i]
		if float(e.d) <= want:
			p = e
			if i + 1 < _trail.size():
				var nx: Dictionary = _trail[i + 1]
				var t := clampf((want - float(e.d)) / maxf(float(nx.d) - float(e.d), 0.001), 0.0, 1.0)
				p = {"pos": (e.pos as Vector3).lerp(nx.pos, t), "yaw": lerp_angle(float(e.yaw), float(nx.yaw), t)}
			break
	if p.is_empty() and not _trail.is_empty():
		var first: Dictionary = _trail[0]
		var back := Basis(Vector3.UP, float(first.yaw)) * Vector3(0, 0, 1)
		p = {"pos": (first.pos as Vector3) + back * (float(first.d) - want), "yaw": first.yaw}
	if p.is_empty():
		return
	var pos: Vector3 = p.pos
	pos.y = maxf(pos.y, 0.0)
	transform = Transform3D(Basis(Vector3.UP, float(p.yaw)), pos)
	visible = gap < Cfg.CHASE_FAR - 2.0
	if _anim != null:
		_anim.speed_scale = 1.0 if _attacking else clampf(speed / 11.0, 0.8, 1.8)
		return
	# Lumbering gallop.
	var c := sin(_phase)
	_arm_l.rotation.x = c * 1.0 - 0.3
	_arm_r.rotation.x = -c * 1.0 - 0.3
	_leg_l.rotation.x = -c * 0.7
	_leg_r.rotation.x = c * 0.7
	_body.position.y = absf(c) * 0.14
	_body.rotation.x = -0.25 + absf(c) * 0.06
	_head.rotation.y = sin(_phase * 0.37) * 0.25


## Scanned PBR skin reads as wet plastic under our sky light: make it matte, dark and warm-rimmed.
func _matte(n: Node) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		if mi.mesh != null:
			for i in mi.mesh.get_surface_count():
				var src := mi.get_active_material(i)
				if src is StandardMaterial3D:
					var m := (src as StandardMaterial3D).duplicate() as StandardMaterial3D
					m.metallic = 0.0
					m.metallic_texture = null
					m.roughness = 1.0
					m.albedo_color = Color(0.72, 0.62, 0.66)
					m.rim_enabled = true
					m.rim = 0.3
					m.rim_tint = 0.2
					mi.set_surface_override_material(i, m)
	for c in n.get_children():
		_matte(c)


## Lunge at the runner (on death).
func pounce(dt: float) -> void:
	target_gap = 1.4
	gap = move_toward(gap, target_gap, 20.0 * dt)     # sprint in from wherever it was
	if not _attacking and gap < 5.0 and _anim != null and _anims.has("attack"):
		_attacking = true
		_anim.play(_anims["attack"], 0.12)
		Sfx.play("growl")
		# The slam lands about half a second in.
		get_tree().create_timer(0.5, false).timeout.connect(func():
			if _attacking:
				Sfx.play("smash"))
	if _attacking:
		# Swing in over the runner rather than beside them.
		_body.position.x = lerpf(_body.position.x, 0.3, 1.0 - exp(-5.0 * dt))
	_arm_l.rotation.x = lerpf(_arm_l.rotation.x, 2.4, 1.0 - exp(-8.0 * dt))
	_arm_r.rotation.x = lerpf(_arm_r.rotation.x, 2.4, 1.0 - exp(-8.0 * dt))


## Back to the gallop (after a revive).
func resume_run() -> void:
	_attacking = false
	_body.position.x = 0.8
	if _anim != null and _anims.has("run"):
		_anim.play(_anims["run"], 0.2)
