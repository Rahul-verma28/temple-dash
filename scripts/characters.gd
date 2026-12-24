class_name Characters
extends RefCounted
## Character catalog and model builder.
## Model lookup: assets/characters/<id>.glb if it exists (its own look, no tint; it must use the
## shared J_Bip skeleton and our action names), else the catalog "glb" (Raven) tinted as an outfit,
## else a placeholder built from primitives.
## "pose" is the menu idle; "trail" the small particle effect that follows the runner.


## Every runner is an outfit of the Raven model (tinted) with its own small ability.
## Ability keys: magnet_mult, shield_mult, boost_mult (power-up time), power_bonus (more power-ups),
## coin_luck (extra chance a coin counts double), gem_bonus (more gems on the path).
static func all() -> Array:
	return [
		{
			"id": "rex", "name": "Raven", "cost": 0, "gems": 0, "pose": "idle", "trail": "",
			"ability": {}, "desc": "All-rounder",
			"glb": "res://assets/characters/rex.glb", "scale": 1.84, "yaw": PI * 0.5,
			"shirt": Color(0.12, 0.56, 0.60), "pants": Color(0.30, 0.22, 0.14),
			"hat": Color(0.50, 0.33, 0.16), "pack": Color(0.60, 0.45, 0.25), "skin": Color(0.86, 0.64, 0.46),
		},
		{
			"id": "ember", "name": "Ember", "cost": 1500, "gems": 0, "tint": Color(2.4, 1.05, 0.55), "pose": "pose_ready", "trail": "embers",
			"ability": {"magnet_mult": 1.35}, "desc": "Magnet lasts 35% longer",
			"glb": "res://assets/characters/rex.glb", "scale": 1.84, "yaw": PI * 0.5,
			"shirt": Color(0.12, 0.56, 0.60), "pants": Color(0.30, 0.22, 0.14),
			"hat": Color(0.50, 0.33, 0.16), "pack": Color(0.60, 0.45, 0.25), "skin": Color(0.86, 0.64, 0.46),
		},
		{
			"id": "frost", "name": "Frost", "cost": 3000, "gems": 0, "tint": Color(0.75, 1.5, 2.6), "pose": "pose_loosen", "trail": "frost",
			"ability": {"shield_mult": 1.5}, "desc": "Shield lasts 50% longer",
			"glb": "res://assets/characters/rex.glb", "scale": 1.84, "yaw": PI * 0.5,
			"shirt": Color(0.12, 0.56, 0.60), "pants": Color(0.30, 0.22, 0.14),
			"hat": Color(0.50, 0.33, 0.16), "pack": Color(0.60, 0.45, 0.25), "skin": Color(0.86, 0.64, 0.46),
		},
		{
			"id": "jade", "name": "Jade", "cost": 5000, "gems": 0, "tint": Color(0.8, 2.3, 1.1), "pose": "pose_ready", "trail": "leaves",
			"ability": {"power_bonus": 1.5}, "desc": "Finds 50% more power-ups",
			"glb": "res://assets/characters/rex.glb", "scale": 1.84, "yaw": PI * 0.5,
			"shirt": Color(0.12, 0.56, 0.60), "pants": Color(0.30, 0.22, 0.14),
			"hat": Color(0.50, 0.33, 0.16), "pack": Color(0.60, 0.45, 0.25), "skin": Color(0.86, 0.64, 0.46),
		},
		{
			"id": "gild", "name": "Gilded", "cost": 9000, "gems": 0, "tint": Color(2.8, 2.1, 0.7), "pose": "idle", "trail": "gold",
			"ability": {"coin_luck": 0.15, "boost_mult": 1.3}, "desc": "More double coins, longer boost",
			"glb": "res://assets/characters/rex.glb", "scale": 1.84, "yaw": PI * 0.5,
			"shirt": Color(0.12, 0.56, 0.60), "pants": Color(0.30, 0.22, 0.14),
			"hat": Color(0.50, 0.33, 0.16), "pack": Color(0.60, 0.45, 0.25), "skin": Color(0.86, 0.64, 0.46),
		},
		{
			"id": "shade", "name": "Shade", "cost": 0, "gems": 25, "tint": Color(1.7, 0.8, 2.4), "pose": "pose_loosen", "trail": "shadow",
			"ability": {"gem_bonus": 1.6, "magnet_mult": 1.2}, "desc": "Finds more gems",
			"glb": "res://assets/characters/rex.glb", "scale": 1.84, "yaw": PI * 0.5,
			"shirt": Color(0.12, 0.56, 0.60), "pants": Color(0.30, 0.22, 0.14),
			"hat": Color(0.50, 0.33, 0.16), "pack": Color(0.60, 0.45, 0.25), "skin": Color(0.86, 0.64, 0.46),
		},
	]


static func get_def(id: String) -> Dictionary:
	for d in all():
		if str(d.id) == id:
			return d
	return all()[0]


static func index_of(id: String) -> int:
	var list := all()
	for i in list.size():
		if str(list[i].id) == id:
			return i
	return 0


static func build(id: String) -> Node3D:
	var d := get_def(id)
	var path := str(d.glb)
	var own := "res://assets/characters/%s.glb" % id
	if id != "rex" and ResourceLoader.exists(own):
		var ps_own: PackedScene = load(own)
		var root_own := Node3D.new()
		var inst_own: Node3D = ps_own.instantiate()
		inst_own.scale = Vector3.ONE * float(d.get("own_scale", d.scale))
		inst_own.rotation.y = float(d.yaw)
		root_own.add_child(inst_own)
		return root_own
	if ResourceLoader.exists(path):
		var ps: PackedScene = load(path)
		var root := Node3D.new()
		var inst: Node3D = ps.instantiate()
		inst.scale = Vector3.ONE * float(d.scale)
		inst.rotation.y = float(d.yaw)
		root.add_child(inst)
		if d.has("tint"):
			_tint(inst, d.tint)
		return root
	return _placeholder(d)


## Outfit colour: multiplies every surface's albedo (values above 1 brighten the dark cloth).
static func _tint(n: Node, tint: Color) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		if mi.mesh != null:
			for i in mi.mesh.get_surface_count():
				var src := mi.get_active_material(i)
				if src is StandardMaterial3D:
					var m := (src as StandardMaterial3D).duplicate() as StandardMaterial3D
					m.albedo_color = Color(m.albedo_color.r * tint.r, m.albedo_color.g * tint.g,
						m.albedo_color.b * tint.b, m.albedo_color.a)
					m.rim_enabled = true
					m.rim = 0.35
					m.rim_tint = 0.6
					mi.set_surface_override_material(i, m)
	for c in n.get_children():
		_tint(c, tint)


static func find_anim_player(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n
	for c in n.get_children():
		var r := find_anim_player(c)
		if r != null:
			return r
	return null


## Maps our keys (run, jump, slide, death, idle, stumble, airfall, trip, attack) to animation names in the file.
static func anim_map(p: AnimationPlayer) -> Dictionary:
	var out := {}
	# Exact names first (our own exports), then loose matches for third-party files.
	for anim_name in p.get_animation_list():
		var low := String(anim_name).to_lower()
		if low in ["run", "jump", "slide", "death", "idle", "stumble", "airfall", "trip", "attack", "pose_ready", "pose_loosen"]:
			out[low] = String(anim_name)
	for anim_name in p.get_animation_list():
		var low := String(anim_name).to_lower()
		var key := ""
		if low.contains("run"):
			key = "run"
		elif low.contains("jump"):
			key = "jump"
		elif low.contains("slide"):
			key = "slide"
		elif low.contains("death") or low.contains("die") or low.contains("fall"):
			key = "death"
		elif low.contains("idle"):
			key = "idle"
		if key != "" and not out.has(key):
			out[key] = String(anim_name)
	for k in ["run", "idle", "airfall", "pose_ready", "pose_loosen"]:
		if out.has(k):
			var anim := p.get_animation(out[k])
			if anim != null:
				anim.loop_mode = Animation.LOOP_LINEAR
	return out


static func _part(mesh: PrimitiveMesh, mat: Material, pos: Vector3) -> MeshInstance3D:
	mesh.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	return mi


static func _placeholder(d: Dictionary) -> Node3D:
	var root := Node3D.new()
	var shirt := Art.mat(null, d.shirt, 0.7)
	var pants := Art.mat(null, d.pants, 0.9)
	var skin := Art.mat(null, d.skin, 0.8)
	var hat := Art.mat(null, d.hat, 0.8)
	var pack := Art.mat(null, d.pack, 0.9)

	var torso := CapsuleMesh.new()
	torso.radius = 0.28
	torso.height = 0.95
	root.add_child(_part(torso, shirt, Vector3(0, 1.28, 0)))

	var backpack := BoxMesh.new()
	backpack.size = Vector3(0.5, 0.6, 0.25)
	root.add_child(_part(backpack, pack, Vector3(0, 1.35, 0.3)))

	var head := SphereMesh.new()
	head.radius = 0.23
	head.height = 0.46
	root.add_child(_part(head, skin, Vector3(0, 1.9, 0)))

	var brim := CylinderMesh.new()
	brim.top_radius = 0.42
	brim.bottom_radius = 0.42
	brim.height = 0.04
	root.add_child(_part(brim, hat, Vector3(0, 2.04, 0)))
	var crown := CylinderMesh.new()
	crown.top_radius = 0.24
	crown.bottom_radius = 0.26
	crown.height = 0.22
	root.add_child(_part(crown, hat, Vector3(0, 2.17, 0)))

	var parts := {}
	for side in [-1.0, 1.0]:
		var leg := Node3D.new()
		leg.position = Vector3(0.15 * side, 0.95, 0)
		root.add_child(leg)
		var leg_mesh := CapsuleMesh.new()
		leg_mesh.radius = 0.13
		leg_mesh.height = 0.95
		leg.add_child(_part(leg_mesh, pants, Vector3(0, -0.47, 0)))
		parts["legL" if side < 0.0 else "legR"] = leg

		var arm := Node3D.new()
		arm.position = Vector3(0.4 * side, 1.6, 0)
		root.add_child(arm)
		var arm_mesh := CapsuleMesh.new()
		arm_mesh.radius = 0.1
		arm_mesh.height = 0.7
		arm.add_child(_part(arm_mesh, shirt, Vector3(0, -0.35, 0)))
		parts["armL" if side < 0.0 else "armR"] = arm

	root.set_meta("parts", parts)
	return root
