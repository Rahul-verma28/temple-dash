class_name Track
extends Node3D
## Builds the path as straight segments joined by sharp corners, ahead of the runner,
## and frees segments behind it. Each segment carries its own obstacles, coins and holes.
## T corners build both branches; the one the player does not take is thrown away.

const COIN_Y := 0.9

var segs: Array = []          # main chain of Seg, oldest first
var cur := 0                  # index in segs of the runner's segment
var total_len := 0.0          # metres of path generated so far (drives difficulty)
var tutorial_queue: Array = []  # first run: obstacle kinds to introduce, one at a time, in order
var _recent: Array = []
var _next_gem := 450.0             # distance of the next gem pickup
var box_test := false               # testing: boxes in the centre lane
var _next_box := 1000.0            # distance of the next mystery box (about every 1.5-2 minutes)
var power_bonus := 1.0             # character ability: more power-ups
var debug_kinds: Array = []         # testing: only these obstacle kinds

signal impact(pos: Vector3, power: float)
var debug_event := ""                # testing: force this set piece (--event=)
var _next_event := 700.0             # run distance of the next set piece
const EVENT_LEN := {"temple": 58.0, "chase": 72.0, "zip": 56.0, "cart": 84.0}
## Each world's signature set piece; the others still turn up now and then.
const WORLD_EVENT := ["chase", "zip", "cart", "temple", "chase"]   # a moving obstacle landed (dust, shake)
var best_mark := 0.0               # distance of the player's best run (marker on the path)
var gem_bonus := 1.0               # character ability: more gems
var _tut_marking := false
const BUILD_BUDGET_US := 3000       # queued path building per frame (see _process)
var _pending: Array = []            # [[Seg, stage]] visual builds still to do, oldest first
var _perf_log := false
var _sync_build := false            # testing: old behaviour, build whole segments at once
static var perf_lines: PackedStringArray = []   # --perf-log output, printed at the end (printing mid-run causes hitches)

var _rng := RandomNumberGenerator.new()
var _m := {}                  # materials
var _mesh := {}               # shared meshes
var dist_offset := 0.0        # run distance at the first segment (tests, chosen start world)
var _wm := {}                 # per-world materials, built on first use: {world index: {...}}
var _cw := {}                 # the world being built right now
var _ruin_meshes: Array = []  # meshes carrying the carved-stone material (re-skinned per world)


func _ready() -> void:
	_rng.seed = 7000 + int(Time.get_ticks_usec() % 1000000)
	_make_assets()
	var first := Seg.new()
	first.setup(0, Vector3.ZERO, 95.0)
	first.index = 0
	first.start_d = dist_offset
	first.world = Worlds.index_at(dist_offset)
	first.end_turn = 1 if _rng.randf() < 0.5 else -1
	_perf_log = "--perf-log" in OS.get_cmdline_user_args()
	_sync_build = "--sync-build" in OS.get_cmdline_user_args()
	_build(first)
	segs.append(first)


func current() -> Seg:
	return segs[cur]


func next_seg() -> Seg:
	return segs[cur + 1] if cur + 1 < segs.size() else null


## Keep VIEW_AHEAD metres of path built past the runner. Stops at an undecided T corner.
func ensure_ahead(a: float) -> void:
	var ahead := current().length - a
	for i in range(cur + 1, segs.size()):
		ahead += (segs[i] as Seg).length
	while ahead < Cfg.VIEW_AHEAD:
		var last: Seg = segs.back()
		if last.end_turn == 0:
			if last.branches.is_empty():
				last.branches = [_make_next(last, -1), _make_next(last, 1)]
			break
		var s := _make_next(last, last.end_turn)
		segs.append(s)
		ahead += s.length


## Called when the runner turns onto the next segment. Returns the new current segment.
func advance(turn: int) -> Seg:
	flush()
	var here := current()
	if here.end_turn == 0:
		if here.branches.is_empty():
			here.branches = [_make_next(here, -1), _make_next(here, 1)]
		var keep: Seg = here.branches[0 if turn < 0 else 1]
		var drop: Seg = here.branches[1 if turn < 0 else 0]
		here.branches = []
		# Free the untaken branch a moment later (once the camera has turned away). Capture its
		# nodes, not the Seg: Seg is RefCounted and is gone by then, so a callable on it never ran
		# and every untaken branch used to stay in the scene for the rest of the run.
		var dead_nodes := drop.all_nodes()
		get_tree().create_timer(1.2).timeout.connect(func():
			for n in dead_nodes:
				if is_instance_valid(n):
					n.queue_free())
		segs.append(keep)
	cur += 1
	# Free segments well behind the runner.
	while cur > 2:
		var old: Seg = segs.pop_front()
		old.free_node()
		cur -= 1
	return current()


## Remove obstacles and holes in [a0, a1] of a segment (used by revive).
func clear_area(s: Seg, a0: float, a1: float) -> void:
	for o in s.obstacles.duplicate():
		var od: Dictionary = o
		if float(od.a1) >= a0 and float(od.a0) <= a1:
			remove_obstacle(s, od)


func remove_obstacle(s: Seg, od: Dictionary) -> void:
	var n: Node3D = od.node
	if is_instance_valid(n):
		n.queue_free()
	s.obstacles.erase(od)


# ---------------------------------------------------------------- generation

func _make_next(prev: Seg, turn: int) -> Seg:
	var s := Seg.new()
	s.index = prev.index + 1
	var h := prev.heading + turn
	var start := prev.end_point()
	var seg_len := _rng.randf_range(Cfg.SEG_MIN, Cfg.SEG_MAX)
	# A set piece is due: make this straight long enough to hold it.
	if prev.start_d + prev.length - dist_offset + seg_len >= _next_event - 10.0 and tutorial_queue.is_empty():
		seg_len = maxf(seg_len, 150.0)
	# Shorten if it would run into recent path.
	for attempt in 4:
		s.setup(h, start, seg_len)
		if not _overlaps(s.footprint(6.0), prev):
			break
		seg_len = maxf(Cfg.SEG_MIN * 0.7, seg_len * 0.7)
	s.setup(h, start, seg_len)
	s.end_turn = _pick_end_turn(s, turn)
	s.start_d = prev.start_d + prev.length
	s.world = Worlds.index_at(s.start_d)
	s.gate = s.world != prev.world
	var ahead := Worlds.index_at(s.start_d + 450.0)
	if ahead != s.world:
		Worlds.prefetch(ahead)
	_build(s)
	return s


func _pick_end_turn(s: Seg, came_turn: int) -> int:
	# Prefer zig-zag (turn back the other way) so the path never loops onto itself.
	var preferred := -came_turn
	var ok_pref := _probe_ok(s, preferred)
	var ok_other := _probe_ok(s, -preferred)
	if total_len > 350.0 and ok_pref and ok_other and _rng.randf() < 0.22:
		return 0
	if ok_pref:
		return preferred
	if ok_other:
		return -preferred
	return preferred


func _probe_ok(s: Seg, turn: int) -> bool:
	var probe := Seg.new()
	probe.setup(s.heading + turn, s.end_point(), Cfg.SEG_MAX)
	return not _overlaps(probe.footprint(6.0), s)


func _overlaps(r: Rect2, skip: Seg) -> bool:
	var n := segs.size()
	for i in range(maxi(0, n - 10), n):
		var o: Seg = segs[i]
		if o == skip:
			continue
		if o.footprint(4.0).intersects(r):
			return true
	return false


# ---------------------------------------------------------------- assets

const TREES := ["tree1", "tree2", "tree4", "tree7", "tree8"]
const SHRUBS := ["bush1", "bushflower", "fern", "tallgrass"]
const ROCKS := ["mossrock_0", "mossrock_1", "mossrock_2", "mossrock_3", "mossrock_4", "mossrock_5"]


func _make_assets() -> void:
	_m.floor = _floor_material()
	_m.wall = Lib.pbr("mossy_sandstone", 1.0, Color(1.05, 1.0, 0.92))
	_m.cliff = Lib.pbr("cliff_side", 1.0, Color(0.95, 0.9, 0.86))
	_m.pit = (_m.cliff as BaseMaterial3D).duplicate()
	_m.pit.vertex_color_use_as_albedo = true
	# World-mapped stone for carved pieces (pillars, beams, gates): no UV seams on boxes.
	_m.ruin = Lib.pbr("mossy_sandstone", 0.42, Color(1.08, 1.02, 0.94), true)
	_m.spire = Lib.pbr("cliff_side", 1.0 / 14.0, Color(0.92, 0.88, 0.86), true)
	_m.gold = Art.mat(null, Color(1.0, 0.74, 0.22), 0.18, Color(1.0, 0.55, 0.08), 0.35, 1.0)
	_m.gold.cull_mode = BaseMaterial3D.CULL_BACK
	_m.gold_face = Art.mat(null, Color(1.0, 0.82, 0.36), 0.32, Color(1.0, 0.6, 0.12), 0.4, 1.0)
	_m.gold_face.cull_mode = BaseMaterial3D.CULL_BACK
	_m.flame = Art.mat(null, Color(1.0, 0.62, 0.22), 0.5, Color(1.0, 0.5, 0.12), 4.0, 0.0, true)
	_m.flame_core = Art.mat(null, Color(1.0, 0.92, 0.6), 0.5, Color(1.0, 0.85, 0.5), 5.0, 0.0, true)
	_m.blade = Art.mat(null, Color(0.42, 0.43, 0.46), 0.3, Color(0, 0, 0), 1.0, 0.9)
	_m.slot = Art.mat(null, Color(0.05, 0.04, 0.04), 1.0)
	_m.danger = Art.mat(null, Color(0.9, 0.12, 0.06), 0.5, Color(1.0, 0.12, 0.04), 2.5)
	_m.rope = Art.mat(null, Color(0.55, 0.42, 0.25), 0.95)
	_m.metal = Art.mat(null, Color(0.82, 0.84, 0.88), 0.25, Color(0, 0, 0), 1.0, 1.0)
	_m.magnet = Art.mat(null, Color(0.85, 0.12, 0.10), 0.35, Color(0.8, 0.08, 0.05), 0.6, 0.2)
	_m.boost = Art.mat(null, Color(1.0, 0.72, 0.1), 0.3, Color(1.0, 0.55, 0.05), 1.6, 0.3)
	_m.shield = Art.mat(null, Color(0.35, 0.85, 1.0), 0.3, Color(0.2, 0.7, 1.0), 1.2, 0.3)
	_m.best = Art.mat(null, Color(1.0, 0.8, 0.25), 0.3, Color(1.0, 0.7, 0.15), 2.2)
	_m.gem = Art.mat(null, Color(0.2, 0.95, 0.85), 0.08, Color(0.1, 0.9, 0.8), 1.4, 0.4)
	for k in ["magnet", "boost", "shield", "gem"]:
		var glow := StandardMaterial3D.new()
		var c: Color = (_m[k] as StandardMaterial3D).emission
		glow.albedo_color = Color(c.r, c.g, c.b, 0.22)
		glow.emission_enabled = true
		glow.emission = c
		glow.emission_energy_multiplier = 0.8
		glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		glow.rim_enabled = false
		_m[k + "_glow"] = glow

	# Coin: a gold rim ring with a slightly paler face.
	var rim := TorusMesh.new()
	rim.inner_radius = 0.27
	rim.outer_radius = 0.38
	rim.rings = 20
	rim.ring_segments = 6
	rim.material = _m.gold
	_mesh.coin_rim = rim
	_mesh.coin = _cyl(0.29, 0.29, 0.06, _m.gold_face, 18)
	_mesh.flame = _sphere(0.2, _m.flame, 8, 4)
	_mesh.flame_core = _sphere(0.11, _m.flame_core, 6, 3)
	var hw2 := Cfg.PATH_HALF_WIDTH + 0.7
	var fm := ShaderMaterial.new()
	fm.shader = load("res://shaders/flame_jet.gdshader")
	_mesh.jet_outer = _cyl(0.62, 0.1, hw2, fm, 16)
	_mesh.jet_outer.rings = 6
	_mesh.blade = _cyl(0.95, 0.95, 0.14, _m.blade, 28)
	_mesh.hub = _cyl(0.3, 0.3, 0.24, _m.danger, 10)
	_mesh.tooth = _box(Vector3(0.16, 0.12, 0.26), _m.danger)
	_mesh.orb = _sphere(0.62, _m.magnet_glow, 18, 9)
	# Gem: an octahedron (a sphere with 4 sides and 2 rings), stretched tall.
	_mesh.gem = _sphere(0.32, _m.gem, 4, 2)
	_mesh.post = _box(Vector3(0.32, 1.3, 0.32), _m.ruin)
	_mesh.bowl = _cyl(0.32, 0.16, 0.26, _m.ruin, 8)
	_mesh.pillar_box = _box(Vector3(1.0, 1.0, 1.0), _m.ruin)
	_mesh.spire = _cyl(1.0, 1.35, 1.0, _m.spire, 9)
	var hw := Cfg.PATH_HALF_WIDTH
	_mesh.beam = _box(Vector3(hw * 2.0 + 2.0, 0.85, 0.95), _m.ruin)
	_mesh.beam_trim = _box(Vector3(hw * 2.0 + 2.5, 0.22, 1.15), _m.ruin)
	_mesh.endwall = _box(Vector3(hw * 2.0 + Cfg.WALL_WIDTH * 2.0, 3.2, 1.2), _m.ruin)
	_mesh.endcap = _box(Vector3(hw * 2.0 + Cfg.WALL_WIDTH * 2.0 + 0.7, 0.45, 1.5), _m.ruin)
	_mesh.endpillar = _box(Vector3(1.2, 5.0, 1.3), _m.ruin)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.5
	ring.outer_radius = 0.78
	ring.rings = 24
	ring.ring_segments = 8
	ring.material = _m.gold
	_mesh.idol = ring
	_mesh.magnet_icon = _horseshoe()
	_mesh.magnet_tip = _box(Vector3(0.17, 0.14, 0.17), _m.metal)
	_mesh.bolt = _bolt()
	_mesh.shield_icon = _cyl(0.32, 0.32, 0.1, _m.shield, 6)
	var srim := TorusMesh.new()
	srim.inner_radius = 0.3
	srim.outer_radius = 0.38
	srim.rings = 6
	srim.ring_segments = 6
	srim.material = _m.metal
	_mesh.shield_rim = srim
	_ruin_meshes = [_mesh.post, _mesh.bowl, _mesh.pillar_box, _mesh.beam, _mesh.beam_trim, _mesh.endwall,
		_mesh.endcap, _mesh.endpillar]
	# World extras.
	var ice := StandardMaterial3D.new()
	ice.albedo_color = Color(0.62, 0.86, 1.0, 0.78)
	ice.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ice.roughness = 0.08
	ice.metallic_specular = 0.9
	ice.emission_enabled = true
	ice.emission = Color(0.35, 0.7, 1.0)
	ice.emission_energy_multiplier = 0.45
	ice.rim_enabled = true
	ice.rim = 0.6
	_mesh.crystal = _sphere(0.5, ice, 4, 2)
	_mesh.icicle = _cyl(0.0, 0.16, 1.0, ice, 5)
	var lava := Art.mat(null, Color(1.0, 0.42, 0.08), 0.6, Color(1.0, 0.35, 0.05), 3.2, 0.0, true)
	_mesh.lava = _sphere(0.5, lava, 10, 5)
	_mesh.obelisk = _cyl(0.32, 0.62, 1.0, _m.ruin, 4)
	_mesh.cap = _cyl(0.0, 0.42, 0.5, _m.gold, 4)
	_mesh.gate_name_bg = _box(Vector3(1, 1, 1), _m.slot)
	_mesh.rope_box = _box(Vector3(1, 1, 1), _m.rope)
	# Spike bed: rows of iron spikes across the whole path, one mesh.
	var cone := _cyl(0.0, 0.1, 0.62, null, 5)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in 2:
		for i in 13:
			var x := -Cfg.PATH_HALF_WIDTH + 0.25 + i * (Cfg.PATH_HALF_WIDTH * 2.0 - 0.5) / 12.0
			st.append_from(cone, 0, Transform3D(Basis.IDENTITY, Vector3(x + row * 0.12, 0.31, -0.22 + row * 0.44)))
	st.generate_normals()
	var bed := st.commit()
	bed.surface_set_material(0, _m.blade)
	_mesh.spikes = bed
	var shade := StandardMaterial3D.new()
	shade.albedo_color = Color(0, 0, 0, 0.55)
	shade.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shade.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shade.albedo_texture = Runner._soft_dot()
	var disc := PlaneMesh.new()
	disc.size = Vector2(2.2, 2.2)
	disc.material = shade
	_mesh.shadow = disc


## U-shaped magnet: a tube bent round a half circle with two straight legs.
func _horseshoe() -> ArrayMesh:
	var pts: Array = []
	pts.append(Vector3(-0.22, 0.26, 0))
	for i in 9:
		var t := PI + PI * float(i) / 8.0
		pts.append(Vector3(cos(t) * 0.22, sin(t) * 0.22 - 0.02, 0))
	pts.append(Vector3(0.22, 0.26, 0))
	return _tube(pts, 0.075, _m.magnet)


## Lightning bolt as a zig-zag tube.
func _bolt() -> ArrayMesh:
	var pts := [Vector3(0.12, 0.42, 0), Vector3(-0.1, 0.04, 0), Vector3(0.1, 0.04, 0), Vector3(-0.12, -0.42, 0)]
	return _tube(pts, 0.07, _m.boost)


func _tube(pts: Array, r: float, mat: Material) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides := 8
	var rings: Array = []
	for i in pts.size():
		var p: Vector3 = pts[i]
		var fwd: Vector3
		if i == 0:
			fwd = (pts[1] as Vector3) - p
		elif i == pts.size() - 1:
			fwd = p - (pts[i - 1] as Vector3)
		else:
			fwd = (pts[i + 1] as Vector3) - (pts[i - 1] as Vector3)
		fwd = fwd.normalized()
		var side := fwd.cross(Vector3.BACK).normalized()
		var up := side.cross(fwd).normalized()
		var ring: Array = []
		for k in sides:
			var ang := TAU * float(k) / float(sides)
			ring.append([p + (side * cos(ang) + up * sin(ang)) * r, (side * cos(ang) + up * sin(ang))])
		rings.append(ring)
	for i in rings.size() - 1:
		for k in sides:
			var k2 := (k + 1) % sides
			var a: Array = rings[i][k]
			var b: Array = rings[i][k2]
			var c: Array = rings[i + 1][k2]
			var d: Array = rings[i + 1][k]
			for v in [a, c, b, a, d, c]:
				st.set_normal(v[1])
				st.add_vertex(v[0])
	st.set_material(mat)
	var m := st.commit()
	return m


func _cyl(top: float, bottom: float, h: float, mat: Material, seg: int) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = h
	c.radial_segments = seg
	c.rings = 1
	c.material = mat
	return c


func _sphere(r: float, mat: Material, seg: int, rings: int) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = seg
	s.rings = rings
	s.material = mat
	return s


func _box(size: Vector3, mat: Material) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	b.material = mat
	return b


func _inst(parent: Node3D, mesh: Mesh, pos: Vector3, rot: Vector3 = Vector3.ZERO,
		scl: Vector3 = Vector3.ONE, mat: Material = null, shadow: bool = false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.rotation = rot
	mi.scale = scl
	if mat != null:
		mi.material_override = mat
	elif _cw.has("ruin") and _cw.ruin != _m.ruin:
		if mesh in _ruin_meshes:
			mi.material_override = _cw.ruin
		elif mesh == _mesh.get("spire"):
			mi.material_override = _cw.spire
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


## Place a library model so its bounding box is about `fit` metres (x wide, y tall, z deep).
## A zero component keeps the aspect from the other components.
func _model(parent: Node3D, key: String, pos: Vector3, fit: Vector3, yaw: float = 0.0,
		shadow: bool = false, mat: Material = null) -> MeshInstance3D:
	# World dressing: swap the model (palms in the desert, kelp underwater, none at all) and
	# re-skin it (snowy rocks, frosted trees, coral).
	var orig := key
	key = str(_cw.get("swap", {}).get(key, key))
	if key == "":
		var empty := MeshInstance3D.new()
		parent.add_child(empty)
		return empty
	if mat == null:
		if (orig in ROCKS or orig == "rockmed") and _cw.get("rock") != null:
			mat = _cw.rock
		elif orig in TREES and _cw.get("tree") != null:
			mat = _cw.tree
		elif (orig in SHRUBS or orig == "vines") and _cw.get("shrub") != null:
			mat = _cw.shrub[_rng.randi_range(0, _cw.shrub.size() - 1)] if _cw.shrub is Array else _cw.shrub
	var sz := Lib.size(key)
	var u := 0.0
	for i in 3:
		if fit[i] > 0.0:
			u = maxf(u, fit[i] / maxf(sz[i], 0.01))
	var scl := Vector3(u, u, u)
	for i in 3:
		if fit[i] > 0.0:
			scl[i] = fit[i] / maxf(sz[i], 0.01)
	var mi := _inst(parent, Lib.mesh(key), pos, Vector3(0, yaw, 0), scl, mat, shadow)
	mi.visibility_range_end = Cfg.DECOR_RANGE
	return mi


# ---------------------------------------------------------------- building

func _build(s: Seg) -> void:
	# Obstacles, coins and holes are planned now: gameplay, the bot and the tutorial read them.
	# The heavy visual work (path mesh, then scenery) is queued and done a little each frame in
	# _process, in the same order, so a new segment never costs one long frame.
	var t0 := Time.get_ticks_usec()
	s.node = Node3D.new()
	s.node.name = "Seg%d" % s.index
	s.node.transform = s.xform()
	add_child(s.node)
	_use_world(s.world)
	_plan_content(s)
	total_len += s.length
	_pending.append([s, 0])
	if _sync_build:
		flush()
	if _perf_log:
		perf_lines.append("BUILD seg=%d stage=content %.1fms kinds=%s" % [s.index, (Time.get_ticks_usec() - t0) / 1000.0, str(_recent)])


## Queued visual build: stage 0 = path mesh, stage 1 = scenery.
func _process(_delta: float) -> void:
	Worlds.poll()
	var t0 := Time.get_ticks_usec()
	while not _pending.is_empty() and Time.get_ticks_usec() - t0 < BUILD_BUDGET_US:
		_build_step()


func _build_step() -> void:
	var job: Array = _pending[0]
	var s: Seg = job[0]
	if s.node == null or not is_instance_valid(s.node):
		_pending.pop_front()   # freed before it was finished (untaken T branch)
		return
	var t0 := Time.get_ticks_usec()
	var stage_name := "ground" if int(job[1]) == 0 else "decor"
	_use_world(s.world)
	if int(job[1]) == 0:
		_build_ground(s)
		job[1] = 1
	else:
		_clear_decor_on(s)
		if not ("--nodecor" in OS.get_cmdline_user_args()):
			_build_decor(s)
		_pending.pop_front()
	if _perf_log:
		perf_lines.append("BUILD seg=%d stage=%s %.1fms" % [s.index, stage_name, (Time.get_ticks_usec() - t0) / 1000.0])


## Run start, while the screen is still black: build one throwaway segment holding every
## obstacle kind, a gap, a crumbling edge, power-ups and the BEST marker, and let it draw for a few
## frames. The first use of each material variant (dissolve fades, pit walls, flame, glow) compiles a
## shader; doing it here means it never happens mid-run as a hitch. Generator state is saved and
## restored, so the real path is exactly what it would have been.
func prewarm(near: Vector3) -> void:
	var saved_rng := _rng.state
	var saved := [_recent.duplicate(), _next_gem, total_len, tutorial_queue.duplicate(), _next_box, _next_event]
	tutorial_queue = []
	var s := Seg.new()
	s.index = -1
	s.setup(0, near, 460.0)
	s.end_turn = 1
	s.world = Worlds.index_at(dist_offset)
	_use_world(s.world)
	s.node = Node3D.new()
	s.node.name = "Prewarm"
	s.node.transform = s.xform()
	add_child(s.node)
	var a := 6.0
	for kind in ["root", "arch", "boulder", "gap", "crumble", "fire", "blade", "bridge", "combo", "coins",
			"spikes", "dropstone", "toppler", "swing", "roller"]:
		a += maxf(_place(s, a, kind, 3000.0), 8.0)
	for k in ["magnet", "boost", "shield", "gem", "box"]:
		_add_powerup(s, a, 0, k)
		a += 4.0
	_best_marker(s, a)
	# Set pieces: each builds its own meshes and materials (rails, ropes, colonnade).
	for ev in ["temple", "chase", "zip", "cart"]:
		_set_piece(s, a + 4.0, ev)
		a += float(EVENT_LEN[ev]) * 0.25
	s.events.clear()
	_build_coins(s)
	# World-only material variants (frost, char, kelp, coral, ice, lava, gold caps).
	var wx := Node3D.new()
	wx.position = Seg.local(a + 6.0, 0.0, 0.5)
	s.node.add_child(wx)
	_inst(wx, _mesh.pillar_box, Vector3(-1, 0, 0), Vector3.ZERO, Vector3.ONE * 0.3, _flat_mat(Color.WHITE))
	_inst(wx, _mesh.pillar_box, Vector3(1, 0, 0), Vector3.ZERO, Vector3.ONE * 0.3, _flat_mat(Color.WHITE, 0.25))
	for k in ["crystal", "icicle", "lava", "obelisk", "cap"]:
		_inst(wx, _mesh[k], Vector3(randf_range(-2, 2), 0.3, 0), Vector3.ZERO, Vector3.ONE * 0.3)
	_inst(wx, _mesh.pillar_box, Vector3(0, 0, 0), Vector3.ZERO, Vector3.ONE * 0.3, Lib.pbr("cliff_side", 0.3, Color.WHITE, true))
	_build_ground(s)
	# Every other world's ground, walls and scenery once, so crossing into it never builds a
	# material or compiles a shader mid-run.
	var extra: Array[Seg] = []
	for w in Worlds.count():
		if w == s.world:
			continue
		_use_world(w)
		var sw := Seg.new()
		sw.index = -2 - w
		sw.setup(0, near + Vector3(2.0 * w, 0, -3.0), 14.0)
		sw.end_turn = 1
		sw.world = w
		sw.node = Node3D.new()
		sw.node.transform = sw.xform()
		add_child(sw.node)
		_build_ground(sw)
		var wn := Node3D.new()
		wn.position = Seg.local(6.0, 0.0)
		sw.node.add_child(wn)
		for key in ["tree1", "tree2", "tree4", "fern", "bushflower", ROCKS[0]]:
			if Lib.has(key):
				_model(wn, key, Vector3(randf_range(-3, 3), 0, 0), Vector3(0, 1.0, 0))
		_extra(wn, 6.0, 2.0, 1.0)
		extra.append(sw)
	_use_world(s.world)
	_rng.state = saved_rng
	_recent = saved[0]
	_next_gem = saved[1]
	_next_box = saved[4]
	_next_event = saved[5]
	total_len = saved[2]
	tutorial_queue = saved[3]
	for i in 4:
		await get_tree().process_frame
	s.free_node()
	for sw in extra:
		sw.free_node()


## Finish every queued build now (run start, revive, or before entering a segment).
func flush() -> void:
	while not _pending.is_empty():
		_build_step()


func _plan_content(s: Seg) -> void:
	var hw := Cfg.PATH_HALF_WIDTH
	# Give the player a clear run-up after each corner while the camera swings round.
	var a := hw + Cfg.AFTER_CORNER_CLEAR
	if s.index == 0:
		a = Cfg.SAFE_START
	var a_end := s.length - Cfg.CORNER_CLEAR
	var last_power := -999.0
	while a < a_end:
		var d := total_len + a
		var kind: String
		var tut := ""
		if tutorial_queue.is_empty() and d > _next_event:
			var ev: String = debug_event if debug_event != "" else (WORLD_EVENT[s.world % WORLD_EVENT.size()]
				if _rng.randf() < 0.6 else ["temple", "chase", "zip", "cart"][_rng.randi_range(0, 3)])
			var need: float = EVENT_LEN[ev]
			if a >= 16.0 and a + need < a_end:
				_set_piece(s, a, ev)
				_next_event = d + (_rng.randf_range(160.0, 220.0) if debug_event != "" else _rng.randf_range(650.0, 950.0))
				a += need + 22.0
				continue
		if not tutorial_queue.is_empty():
			kind = tutorial_queue.pop_front()
			tut = kind
		else:
			kind = _pick_kind(d)
		_recent.append(kind)
		if _recent.size() > 2:
			_recent.pop_front()
		_tut_marking = tut != ""
		var used := _place(s, a, kind, d)
		_tut_marking = false
		if tut != "":
			_mark_tutorial(s, tut)
		if tut == "" and d > _next_box:
			_add_powerup(s, a + 10.0, 0 if box_test else _rng.randi_range(-1, 1), "box")
			_next_box += _rng.randf_range(1200.0, 1700.0)
		elif tut == "" and d > _next_gem:
			_add_powerup(s, a + 6.0, _rng.randi_range(-1, 1), "gem")
			_next_gem += _rng.randf_range(500.0, 800.0) / gem_bonus
		elif tut == "" and d > 180.0 and a - last_power > 60.0 and _rng.randf() < 0.18 * power_bonus:
			var kinds := ["magnet", "boost", "shield"]
			_add_powerup(s, a + 8.0, _rng.randi_range(-1, 1), kinds[_rng.randi_range(0, 2)])
			last_power = a
		var gap := _rest_gap(d) if tut == "" else 42.0
		a += maxf(used, gap)
	if best_mark > 30.0 and best_mark >= total_len and best_mark < total_len + s.length:
		_best_marker(s, clampf(best_mark - total_len, 3.0, s.length - 3.0))
	# Coins leading into the corner.
	if s.length > 40.0:
		_coin_line(s, s.length - 16.0, s.length - 6.0, 0, COIN_Y)
	_build_coins(s)


## Which obstacle comes next at distance d. New kinds are introduced one at a time, and the
## same kind never appears three times running.
func _pick_kind(d: float) -> String:
	if not debug_kinds.is_empty():
		return debug_kinds[_rng.randi() % debug_kinds.size()]
	var opts := {"root": 1.0, "coins": 0.25}
	if d > 150.0:
		opts["boulder"] = 1.1
	if d > 260.0:
		opts["arch"] = 0.9
	if d > 420.0:
		opts["gap"] = 0.7
	if d > 750.0:
		opts["crumble"] = 0.55
	if d > 600.0:
		opts["fire"] = 0.7
	if d > 950.0:
		opts["blade"] = 0.8
	if d > 1150.0:
		opts["bridge"] = 0.4
	if d > 1500.0:
		opts["combo"] = clampf((d - 1500.0) / 2000.0, 0.0, 0.8)
	# Moving obstacles (M5): each warns, then settles into a fair shape before you reach it.
	if d > 350.0:
		opts["spikes"] = 0.6
	if d > 520.0:
		opts["dropstone"] = 0.6
	if d > 800.0:
		opts["toppler"] = 0.5
	if d > 1000.0:
		opts["swing"] = 0.55
	if d > 1300.0:
		opts["roller"] = 0.45
	if _recent.size() == 2 and _recent[0] == _recent[1] and opts.has(_recent[0]):
		opts.erase(_recent[0])
	var total := 0.0
	for k in opts:
		total += float(opts[k])
	var r := _rng.randf() * total
	for k in opts:
		r -= float(opts[k])
		if r <= 0.0:
			return k
	return "root"


## Metres of clear path after an obstacle: generous early on, tighter as the run goes on.
func _rest_gap(d: float) -> float:
	var t := clampf((d - 500.0) / 2500.0, 0.0, 1.0)
	if d < 500.0:
		return _rng.randf_range(34.0, 44.0)
	return _rng.randf_range(lerpf(26.0, 15.0, t), lerpf(36.0, 22.0, t))


## Build one obstacle (with its coins). Returns how many metres it takes up.
func _place(s: Seg, a: float, kind: String, d: float) -> float:
	var lw := Cfg.LANE_WIDTH
	match kind:
		"root":
			_add_root(s, a)
			_coin_arc(s, a - 4.0, a + 4.0, _rng.randi_range(-1, 1))
		"arch":
			_add_arch(s, a)
			_coin_line(s, a - 5.0, a + 4.0, _rng.randi_range(-1, 1), 0.55)
		"boulder":
			var lanes_free := [-1, 0, 1]
			var lane := 0 if _tut_marking else _rng.randi_range(-1, 1)
			_add_boulder(s, a, lane)
			lanes_free.erase(lane)
			var p2 := clampf((d - 1200.0) / 1800.0, 0.0, 0.6)
			if not _tut_marking and _rng.randf() < p2:
				var lane2: int = lanes_free[_rng.randi_range(0, 1)]
				_add_boulder(s, a + _rng.randf_range(0.0, 3.0), lane2)
				lanes_free.erase(lane2)
			var cl: int = lanes_free[_rng.randi_range(0, lanes_free.size() - 1)]
			_coin_line(s, a - 8.0, a + 2.0, cl, COIN_Y)
		"gap":
			var glen := 3.6
			s.holes.append({"a0": a - glen * 0.5, "a1": a + glen * 0.5, "x0": -99.0, "x1": 99.0})
			_coin_arc(s, a - 4.5, a + 4.5, _rng.randi_range(-1, 1))
		"crumble":
			# Path crumbles away on one side: only one or two lanes stay solid.
			var keep := _rng.randi_range(-1, 1)
			var glen2 := _rng.randf_range(8.0, 13.0)
			var a0 := a - 2.0
			if keep == -1:
				s.holes.append({"a0": a0, "a1": a0 + glen2, "x0": -lw * 0.5, "x1": 99.0})
			elif keep == 1:
				s.holes.append({"a0": a0, "a1": a0 + glen2, "x0": -99.0, "x1": lw * 0.5})
			else:
				s.holes.append({"a0": a0, "a1": a0 + glen2, "x0": -99.0, "x1": -lw * 0.5 - 0.1})
				s.holes.append({"a0": a0, "a1": a0 + glen2, "x0": lw * 0.5 + 0.1, "x1": 99.0})
			_coin_line(s, a0 - 6.0, a0 + glen2, keep, COIN_Y)
			return glen2 + 2.0
		"fire":
			_add_fire(s, a)
			_coin_line(s, a - 5.0, a + 4.0, _rng.randi_range(-1, 1), 0.55)
		"blade":
			var lanes := [-1, 0, 1]
			var bl: int = lanes[_rng.randi_range(0, 2)]
			_add_blade(s, a, bl)
			lanes.erase(bl)
			if d > 2200.0 and _rng.randf() < 0.4:
				var bl2: int = lanes[_rng.randi_range(0, 1)]
				_add_blade(s, a + 7.0, bl2)
				lanes.erase(bl2)
			_coin_line(s, a - 8.0, a + 2.0, lanes[_rng.randi_range(0, lanes.size() - 1)], COIN_Y)
			return 9.0
		"bridge":
			# Narrow rope bridge: only the centre lane is solid.
			var blen := _rng.randf_range(14.0, 20.0)
			var b0 := a - 2.0
			s.holes.append({"a0": b0, "a1": b0 + blen, "x0": -99.0, "x1": -lw * 0.5 - 0.1})
			s.holes.append({"a0": b0, "a1": b0 + blen, "x0": lw * 0.5 + 0.1, "x1": 99.0})
			_bridge_ropes(s, b0, b0 + blen)
			_coin_line(s, b0 - 6.0, b0 + blen, 0, COIN_Y)
			return blen + 2.0
		"spikes":
			_add_spikes(s, a)
			_coin_arc(s, a - 4.0, a + 4.0, _rng.randi_range(-1, 1))
		"dropstone":
			var dl := _rng.randi_range(-1, 1)
			_add_dropstone(s, a, dl)
			var dfree := [-1, 0, 1]
			dfree.erase(dl)
			_coin_line(s, a - 8.0, a + 2.0, dfree[_rng.randi_range(0, 1)], COIN_Y)
		"toppler":
			_add_toppler(s, a)
			_coin_arc(s, a - 4.0, a + 4.0, _rng.randi_range(-1, 1))
		"swing":
			_add_swing(s, a)
			_coin_line(s, a - 5.0, a + 4.0, _rng.randi_range(-1, 1), 0.55)
		"roller":
			var rl := _rng.randi_range(-1, 1)
			_add_roller(s, a, rl)
			var rfree := [-1, 0, 1]
			rfree.erase(rl)
			_coin_line(s, a, a + 14.0, rfree[_rng.randi_range(0, 1)], COIN_Y)
			return 26.0
		"combo":
			# Jump then slide (or the other way round) in quick succession.
			var gap := lerpf(12.0, 9.0, clampf((d - 1500.0) / 3000.0, 0.0, 1.0))
			if _rng.randf() < 0.5:
				_add_root(s, a)
				_add_arch(s, a + gap)
			else:
				_add_arch(s, a)
				_add_root(s, a + gap)
			_coin_line(s, a - 4.0, a + gap + 3.0, _rng.randi_range(-1, 1), COIN_Y)
			return gap + 4.0
		_:
			# Free coins: a straight line, a zig-zag across the lanes, or an S-curve.
			var r := _rng.randf()
			if r < 0.4 or d < 200.0:
				_coin_line(s, a - 4.0, a + 8.0, _rng.randi_range(-1, 1), COIN_Y)
			elif r < 0.7:
				_coin_zigzag(s, a - 4.0, a + 14.0)
				return 14.0
			else:
				_coin_wave(s, a - 4.0, a + 16.0)
				return 16.0
	return 3.0


## Tag the obstacle (or gap) just placed so the run screen can coach the player through it.
func _mark_tutorial(s: Seg, kind: String) -> void:
	if kind == "gap":
		if not s.holes.is_empty():
			s.holes[-1]["tut"] = "gap"
	elif not s.obstacles.is_empty():
		s.obstacles[-1]["tut"] = kind


## Solid parts of the walkway as rectangles (a0, a1, x0, x1) with holes cut out.
func _solid_rects(s: Seg, a_begin: float, a_end: float, x_lo: float, x_hi: float) -> Array:
	var cuts := [a_begin, a_end]
	for h in s.holes:
		var hd: Dictionary = h
		for v in [float(hd.a0), float(hd.a1)]:
			if v > a_begin and v < a_end:
				cuts.append(v)
	cuts.sort()
	var out: Array = []
	for i in range(cuts.size() - 1):
		var a0: float = cuts[i]
		var a1: float = cuts[i + 1]
		if a1 - a0 < 0.01:
			continue
		var mid := (a0 + a1) * 0.5
		var spans := [Vector2(x_lo, x_hi)]
		for h in s.holes:
			var hd: Dictionary = h
			if mid <= float(hd.a0) or mid >= float(hd.a1):
				continue
			var next: Array = []
			for sp in spans:
				var v: Vector2 = sp
				var hx0 := maxf(float(hd.x0), v.x)
				var hx1 := minf(float(hd.x1), v.y)
				if hx1 <= hx0:
					next.append(v)
					continue
				if hx0 - v.x > 0.01:
					next.append(Vector2(v.x, hx0))
				if v.y - hx1 > 0.01:
					next.append(Vector2(hx1, v.y))
			spans = next
		for sp in spans:
			var v2: Vector2 = sp
			out.append([a0, a1, v2.x, v2.y])
	return out


func _build_ground(s: Seg) -> void:
	var hw := Cfg.PATH_HALF_WIDTH
	var ww := Cfg.WALL_WIDTH
	var full := hw + ww
	var a_begin := -14.0 if s.index == 0 else hw
	var a_end := s.length + hw
	var top := SurfaceTool.new()
	top.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cliff := SurfaceTool.new()
	cliff.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wall := SurfaceTool.new()
	wall.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pit := SurfaceTool.new()
	pit.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pit_used := false
	var depth := 46.0
	var flare := 4.0
	var tu := Cfg.TEXTURE_UNITS
	var cu := Cfg.CLIFF_UNITS

	var rects := _solid_rects(s, a_begin, a_end, -full, full)
	for r in rects:
		var a0: float = r[0]
		var a1: float = r[1]
		var x0: float = r[2]
		var x1: float = r[3]
		# Walkway top.
		var e0 := a0 - s.length
		var e1 := a1 - s.length
		_quad(top, Seg.local(a0, x0), Seg.local(a0, x1), Seg.local(a1, x1), Seg.local(a1, x0),
			Vector2(x0 / tu, -a0 / tu), Vector2(x1 / tu, -a0 / tu), Vector2(x1 / tu, -a1 / tu), Vector2(x0 / tu, -a1 / tu),
			[Vector2(x0, e0), Vector2(x1, e0), Vector2(x1, e1), Vector2(x0, e1)])
		# Cliff faces under each edge. Outer faces flare out like a rock pillar;
		# faces next to a hole drop straight down.
		var outer_l := x0 <= -full + 0.01
		var outer_r := x1 >= full - 0.01
		var at_start := a0 <= a_begin + 0.01
		var at_end := a1 >= a_end - 0.01
		var fl_l := flare if outer_l else 0.0
		var fl_r := flare if outer_r else 0.0
		var fl_s := 0.0 if (at_start and s.index > 0) else (flare if at_start else 0.0)
		var fl_e := flare if at_end else 0.0
		var bot0 := Vector2(x0 - fl_l, a0 - fl_s)   # (x, a) at the bottom corners
		var bot1 := Vector2(x1 + fl_r, a0 - fl_s)
		var bot2 := Vector2(x1 + fl_r, a1 + fl_e)
		var bot3 := Vector2(x0 - fl_l, a1 + fl_e)
		var y_b := -depth
		# Faces beside a gap go into the "pit" surface, which fades to black with depth so a gap
		# reads as a drop rather than a brown block.
		# left face (x0)
		pit_used = _cliff_face(cliff, pit, not outer_l, Seg.local(a0, x0), Seg.local(a1, x0),
			Seg.local(bot3.y, bot3.x, y_b), Seg.local(bot0.y, bot0.x, y_b),
			Vector2(a0 / cu, 0), Vector2(a1 / cu, 0), Vector2(a1 / cu, depth / cu), Vector2(a0 / cu, depth / cu)) or pit_used
		# right face (x1)
		pit_used = _cliff_face(cliff, pit, not outer_r, Seg.local(a1, x1), Seg.local(a0, x1),
			Seg.local(bot1.y, bot1.x, y_b), Seg.local(bot2.y, bot2.x, y_b),
			Vector2(a1 / cu, 0), Vector2(a0 / cu, 0), Vector2(a0 / cu, depth / cu), Vector2(a1 / cu, depth / cu)) or pit_used
		# start face (a0), skipped where it joins the previous corner
		if not (at_start and s.index > 0):
			pit_used = _cliff_face(cliff, pit, not at_start, Seg.local(a0, x1), Seg.local(a0, x0),
				Seg.local(bot0.y, bot0.x, y_b), Seg.local(bot1.y, bot1.x, y_b),
				Vector2(x1 / cu, 0), Vector2(x0 / cu, 0), Vector2(x0 / cu, depth / cu), Vector2(x1 / cu, depth / cu)) or pit_used
		# end face (a1)
		pit_used = _cliff_face(cliff, pit, not at_end, Seg.local(a1, x0), Seg.local(a1, x1),
			Seg.local(bot2.y, bot2.x, y_b), Seg.local(bot3.y, bot3.x, y_b),
			Vector2(x0 / cu, 0), Vector2(x1 / cu, 0), Vector2(x1 / cu, depth / cu), Vector2(x0 / cu, depth / cu)) or pit_used

	# Low stone rails along both edges, open on the turning side of the corner.
	var wh := 0.55
	var wall_used := false
	for side in [-1, 1]:
		var xi: float = hw * side
		var xo: float = full * side
		var lo := minf(xi, xo)
		var hi := maxf(xi, xo)
		var spans: Array = []
		for r in _solid_rects(s, a_begin, a_end, lo, hi):
			if float(r[3]) - float(r[2]) > ww * 0.9:
				spans.append(Vector2(r[0], r[1]))
		if s.allows(side):
			var open0 := s.length - hw
			var cut: Array = []
			for sp in spans:
				var v: Vector2 = sp
				if v.y <= open0:
					cut.append(v)
				elif v.x < open0:
					cut.append(Vector2(v.x, open0))
			spans = cut
		for sp in spans:
			var v: Vector2 = sp
			_wall_box(wall, v.x, v.y, lo, hi, 0.0, wh)
			wall_used = true

	var mesh := ArrayMesh.new()
	var mats := [_cw.floor, _cw.cliff, _cw.wall, _cw.pit]
	var tools := [top, cliff, wall, pit]
	for i in 4:
		var st: SurfaceTool = tools[i]
		if (i == 2 and not wall_used) or (i == 3 and not pit_used):
			continue
		st.generate_tangents()
		st.commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, mats[i])
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	s.node.add_child(mi)

	# Dead end past the corner: a mossy rock wall with a carved idol stone and a tree.
	# Run into it if you do not turn.
	var end_a := s.length + hw + 0.6
	_inst(s.node, _mesh.endwall, Seg.local(end_a + 0.3, 0.0, 1.0), Vector3.ZERO, Vector3(0.62, 0.62, 0.8), null, true)
	_inst(s.node, _mesh.idol, Seg.local(end_a - 0.25, 0.0, 1.05), Vector3(PI * 0.5, 0, 0), Vector3(0.62, 0.62, 0.62))
	for side in [-1.0, 1.0]:
		_model(s.node, ROCKS[_rng.randi_range(0, 5)], Seg.local(end_a + 1.5, side * (hw - 0.8), -0.6),
			Vector3(4.2, 3.6, 3.0), PI if _rng.randf() < 0.5 else 0.0, true).visibility_range_end = 0.0
		_torch(s.node, end_a - 0.4, side * (hw * 0.42), 1.45)
	_model(s.node, ROCKS[_rng.randi_range(0, 5)], Seg.local(end_a + 3.2, 0.0, -0.8), Vector3(6.0, 4.2, 3.6),
		PI if _rng.randf() < 0.5 else 0.0, true).visibility_range_end = 0.0
	_model(s.node, TREES[_rng.randi_range(0, TREES.size() - 1)], Seg.local(end_a + 3.6, _rng.randf_range(-1.5, 1.5), 2.4),
		Vector3(0, 8.0, 0), _rng.randf() * TAU, true)
	_model(s.node, SHRUBS[_rng.randi_range(0, 1)], Seg.local(end_a + 0.9, -hw * 0.9, 1.6), Vector3(0, 1.4, 0), 0.0)
	_model(s.node, SHRUBS[_rng.randi_range(0, 1)], Seg.local(end_a + 0.9, hw * 0.9, 1.6), Vector3(0, 1.4, 0), 0.0)


## Materials of world i (cached), made current for everything built until the next call.
func _use_world(i: int) -> void:
	if not _wm.has(i):
		var w := Worlds.get_world(i)
		var d := {}
		if str(w.id) == "jungle":
			for k in ["floor", "wall", "cliff", "pit", "ruin", "spire"]:
				d[k] = _m[k]
		else:
			var f: Array = w.floor
			d.floor = _floor_material(str(f[0]), f[1], f[2], f[3])
			d.wall = Lib.pbr(str(w.wall[0]), 1.0, w.wall[1])
			d.cliff = Lib.pbr(str(w.cliff[0]), 1.0, w.cliff[1])
			d.pit = (d.cliff as BaseMaterial3D).duplicate()
			d.pit.vertex_color_use_as_albedo = true
			d.ruin = Lib.pbr(str(w.ruin[0]), 0.42, w.ruin[1], true)
			d.spire = Lib.pbr(str(w.cliff[0]), 1.0 / 14.0, w.cliff[1], true)
		var r: Array = w.rock
		d.rock = Lib.pbr(str(r[0]), 0.3, r[1], true) if r.size() == 2 else null
		d.tree = _flat_mat(w.tree[1]) if (w.tree as Array).size() == 2 else null
		if (w.shrub as Array).size() == 2:
			if str(w.shrub[0]) == "#coral":
				d.shrub = [_flat_mat(Color(1.0, 0.45, 0.42), 0.25), _flat_mat(Color(1.0, 0.62, 0.25), 0.25),
					_flat_mat(Color(0.75, 0.4, 0.9), 0.25)]
			else:
				d.shrub = _flat_mat(w.shrub[1])
		else:
			d.shrub = null
		d.swap = w.swap
		d.extra = str(w.extra)
		d.id = str(w.id)
		d.name = str(w.name)
		_wm[i] = d
	_cw = _wm[i]


## Plain matte colour for re-skinned foliage (frost, char, kelp); `glow` adds a little emission.
func _flat_mat(c: Color, glow: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.9
	m.rim_enabled = true
	m.rim = 0.25
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = glow
	return m


## The walkway's stone: see shaders/path_floor.gdshader. moss/dirt colour what grows in the cracks
## and drifts in from the rails (moss, snow, sand, ash, algae).
func _floor_material(tex: String = "stone_pathway", tint: Color = Color(1.0, 0.96, 0.91),
		moss: Color = Color(0.15, 0.19, 0.08), dirt: Color = Color(0.30, 0.24, 0.18)) -> ShaderMaterial:
	var base := "res://assets/textures/%s/" % tex
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/path_floor.gdshader")
	m.set_shader_parameter("stone_albedo", load(base + "albedo.jpg"))
	m.set_shader_parameter("stone_normal", load(base + "normal.jpg"))
	m.set_shader_parameter("stone_arm", load(base + "arm.jpg"))
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = 0.012
	n.fractal_octaves = 4
	var t := NoiseTexture2D.new()
	t.width = 256
	t.height = 256
	t.seamless = true
	t.generate_mipmaps = true
	t.noise = n
	m.set_shader_parameter("noise_tex", t)
	m.set_shader_parameter("half_width", Cfg.PATH_HALF_WIDTH)
	m.set_shader_parameter("lane_width", Cfg.LANE_WIDTH)
	m.set_shader_parameter("tint", Vector3(tint.r, tint.g, tint.b))
	m.set_shader_parameter("moss_color", moss)
	m.set_shader_parameter("dirt_color", dirt)
	return m


func _wall_box(st: SurfaceTool, a0: float, a1: float, x0: float, x1: float, y0: float, y1: float) -> void:
	var tu := 1.8
	# top
	_quad(st, Seg.local(a0, x0, y1), Seg.local(a0, x1, y1), Seg.local(a1, x1, y1), Seg.local(a1, x0, y1),
		Vector2(x0 / tu, a0 / tu), Vector2(x1 / tu, a0 / tu), Vector2(x1 / tu, a1 / tu), Vector2(x0 / tu, a1 / tu))
	# inner and outer faces
	_quad(st, Seg.local(a0, x1, y0), Seg.local(a1, x1, y0), Seg.local(a1, x1, y1), Seg.local(a0, x1, y1),
		Vector2(a0 / tu, y0 / tu), Vector2(a1 / tu, y0 / tu), Vector2(a1 / tu, y1 / tu), Vector2(a0 / tu, y1 / tu))
	_quad(st, Seg.local(a0, x0, y0), Seg.local(a0, x0, y1), Seg.local(a1, x0, y1), Seg.local(a1, x0, y0),
		Vector2(a0 / tu, y0 / tu), Vector2(a0 / tu, y1 / tu), Vector2(a1 / tu, y1 / tu), Vector2(a1 / tu, y0 / tu))
	# end caps
	_quad(st, Seg.local(a0, x0, y0), Seg.local(a0, x1, y0), Seg.local(a0, x1, y1), Seg.local(a0, x0, y1),
		Vector2(x0 / tu, y0 / tu), Vector2(x1 / tu, y0 / tu), Vector2(x1 / tu, y1 / tu), Vector2(x0 / tu, y1 / tu))
	_quad(st, Seg.local(a1, x0, y0), Seg.local(a1, x0, y1), Seg.local(a1, x1, y1), Seg.local(a1, x1, y0),
		Vector2(x0 / tu, y0 / tu), Vector2(x0 / tu, y1 / tu), Vector2(x1 / tu, y1 / tu), Vector2(x1 / tu, y0 / tu))


func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		ua: Vector2, ub: Vector2, uc: Vector2, ud: Vector2, uv2: Array = []) -> void:
	# Normal points along (b - a) x (c - a); vertices go out clockwise as seen from that side,
	# which is Godot's front face. uv2, when given, is [a, b, c, d].
	var n := (b - a).cross(c - a).normalized()
	st.set_normal(n)
	var pts := [a, c, b, a, d, c]
	var uvs := [ua, uc, ub, ua, ud, uc]
	var order := [0, 2, 1, 0, 3, 2]
	for k in 6:
		st.set_uv(uvs[k])
		if not uv2.is_empty():
			st.set_uv2(uv2[order[k]])
		st.add_vertex(pts[k])


## One cliff face from its top edge (ta -> tb at path level) down to its bottom edge (bb, ba).
## Plain faces go to `cliff`; faces beside a gap go to `pit`, split so they darken quickly.
func _cliff_face(cliff: SurfaceTool, pit: SurfaceTool, is_pit: bool, ta: Vector3, tb: Vector3,
		bb: Vector3, ba: Vector3, uta: Vector2, utb: Vector2, ubb: Vector2, uba: Vector2) -> bool:
	if not is_pit:
		_quad(cliff, ta, tb, bb, ba, uta, utb, ubb, uba)
		return false
	var steps := [0.0, 0.08, 0.25, 1.0]
	var shade := [0.75, 0.32, 0.06, 0.0]
	for i in 3:
		var t0: float = steps[i]
		var t1: float = steps[i + 1]
		var n := (tb - ta).cross(ba.lerp(ta, 0.0) - ta).normalized()
		var pa0 := ta.lerp(ba, t0)
		var pb0 := tb.lerp(bb, t0)
		var pa1 := ta.lerp(ba, t1)
		var pb1 := tb.lerp(bb, t1)
		var c0 := Color(shade[i], shade[i], shade[i])
		var c1 := Color(shade[i + 1], shade[i + 1], shade[i + 1])
		var ua0 := uta.lerp(uba, t0)
		var ub0 := utb.lerp(ubb, t0)
		var ua1 := uta.lerp(uba, t1)
		var ub1 := utb.lerp(ubb, t1)
		pit.set_normal(n)
		for v in [[pa0, ua0, c0], [pb1, ub1, c1], [pb0, ub0, c0], [pa0, ua0, c0], [pa1, ua1, c1], [pb1, ub1, c1]]:
			pit.set_color(v[2])
			pit.set_uv(v[1])
			pit.add_vertex(v[0])
	return true


func _hole_near(s: Seg, a: float, pad: float) -> bool:
	for h in s.holes:
		var hd: Dictionary = h
		if a > float(hd.a0) - pad and a < float(hd.a1) + pad:
			return true
	return false


func _build_decor(s: Seg) -> void:
	var hw := Cfg.PATH_HALF_WIDTH
	var full := hw + Cfg.WALL_WIDTH
	# Crossing into a new world: a great named gate. Otherwise, a carved gateway after some corners.
	if s.gate:
		_world_gate(s, hw + 14.0)
	elif s.index > 0 and _rng.randf() < 0.45:
		_gateway(s, hw + 4.5)
	var a := 5.0 + _rng.randf() * 5.0
	var side := 1.0 if _rng.randf() < 0.5 else -1.0
	# Keep the last stretch before a corner clear: the camera swings through it when turning.
	while a < s.length - Cfg.CORNER_DECOR_CLEAR:
		var pick := _rng.randf()
		var reach := 5.5 if pick < 0.42 else (3.6 if pick > 0.84 else 1.6)
		var gx := side * (full + (2.4 if pick < 0.42 else (1.9 if pick > 0.84 else 0.6)))
		var grp := _decor_group(s, a, gx, reach) if not _hole_near(s, a, 3.0) else null
		if grp != null:
			if pick < 0.42:
				_ledge(grp, a, side, full)
			elif pick < 0.70:
				# Shrubs growing out of the cliff edge, right beside the rail.
				var k: String = SHRUBS[_rng.randi_range(0, SHRUBS.size() - 1)]
				var h := 1.3 if k != "fern" else 1.0
				_model(grp, k, Seg.local(a, side * (full + 0.55), -0.35), Vector3(0, h * _rng.randf_range(0.9, 1.4), 0),
					_rng.randf() * TAU)
				if _rng.randf() < 0.5:
					_model(grp, "vines", Seg.local(a + 1.5, side * (full + 0.2), -1.3), Vector3(0, 1.6, 0),
						side * PI * 0.5)
			elif pick < 0.84:
				_torch(grp, a, side * (hw + Cfg.WALL_WIDTH * 0.5), 0.55)
				if _cw.extra != "jungle" and _rng.randf() < 0.6:
					_extra(grp, a + 2.5, side * (full + 1.2), side)
			else:
				# Broken column on a rock shelf.
				var x := side * (full + 1.9)
				_model(grp, ROCKS[_rng.randi_range(0, 5)], Seg.local(a, x, -1.6), Vector3(3.2, 1.8, 3.2), _rng.randf() * TAU)
				var colh := _rng.randf_range(2.2, 4.5)
				_inst(grp, _mesh.pillar_box, Seg.local(a, x, colh * 0.5), Vector3(0, _rng.randf(), _rng.randf_range(-0.08, 0.08)),
					Vector3(0.9, colh, 0.9), null, true)
		side = -side
		a += _rng.randf_range(5.0, 9.0)
	# Rock spires rising out of the clouds, crowned with trees.
	for k in 3:
		var fa := _rng.randf_range(0.0, s.length)
		var fx := (1.0 if _rng.randf() < 0.5 else -1.0) * _rng.randf_range(22.0, 70.0)
		var w := _rng.randf_range(4.0, 9.0)
		var sg := _decor_group(s, fa, fx, w * 1.3 + 3.0)
		if sg != null:
			_spire(sg, Seg.local(fa, fx, _rng.randf_range(-12.0, 3.0)), w)


## A node to hang one piece of scenery on, registered so that it can be removed if a later
## piece of path runs through it. Returns null if the spot is already on (or next to) path.
func _decor_group(s: Seg, a: float, x: float, r: float) -> Node3D:
	var w := s.point(a, x)
	var c := Vector2(w.x, w.z)
	for o in _all_segs():
		if o == s:
			continue
		if (o as Seg).footprint(r + Cfg.WALL_WIDTH + 1.0).has_point(c):
			return null
	var g := Node3D.new()
	s.node.add_child(g)
	s.decor.append({"node": g, "c": c, "r": r})
	return g


## Remove scenery of other segments that the new segment's path runs through.
func _clear_decor_on(s: Seg) -> void:
	for o in _all_segs():
		if o == s:
			continue
		var os: Seg = o
		for d in os.decor.duplicate():
			var dd: Dictionary = d
			if s.footprint(float(dd.r) + Cfg.WALL_WIDTH + 1.0).has_point(dd.c):
				var n: Node3D = dd.node
				if is_instance_valid(n):
					n.queue_free()
				os.decor.erase(dd)


func _all_segs() -> Array:
	var out: Array = []
	for sg in segs:
		out.append(sg)
		for b in (sg as Seg).branches:
			out.append(b)
	return out


## Rock shelf jutting from the cliff below the path edge, with a tree and a bush on it.
func _ledge(parent: Node3D, a: float, side: float, full: float) -> void:
	var x := side * (full + 2.4)
	var w := _rng.randf_range(3.4, 4.6)
	_model(parent, ROCKS[_rng.randi_range(0, 5)], Seg.local(a, x, -2.2), Vector3(w, 2.0, w), _rng.randf() * TAU)
	var tree: String = TREES[_rng.randi_range(0, TREES.size() - 1)]
	_model(parent, tree, Seg.local(a, x + side * 0.3, -0.45), Vector3(0, _rng.randf_range(6.5, 9.5), 0),
		_rng.randf() * TAU, true)
	if _rng.randf() < 0.6:
		_model(parent, SHRUBS[_rng.randi_range(0, 1)], Seg.local(a + 1.6, x - side * 0.9, -0.5),
			Vector3(0, 1.3, 0), _rng.randf() * TAU)


func _spire(parent: Node3D, top: Vector3, w: float) -> void:
	var h := top.y + 60.0
	var n := Node3D.new()
	n.position = top
	n.rotation.y = _rng.randf() * TAU
	parent.add_child(n)
	var col := _inst(n, _mesh.spire, Vector3(0, -h * 0.5, 0), Vector3.ZERO, Vector3(w, h, w))
	col.visibility_range_end = 260.0
	_model(n, ROCKS[_rng.randi_range(0, 5)], Vector3(0, -1.2, 0), Vector3(w * 2.3, 2.4, w * 2.3), 0.0)
	for t in _rng.randi_range(1, 3):
		var off := Vector3(_rng.randf_range(-0.5, 0.5), 0, _rng.randf_range(-0.5, 0.5)) * w
		var mi := _model(n, TREES[_rng.randi_range(0, TREES.size() - 1)], off + Vector3(0, 0.6, 0),
			Vector3(0, _rng.randf_range(6.0, 10.0), 0), _rng.randf() * TAU)
		mi.visibility_range_end = 260.0


func _gateway(s: Seg, a: float) -> void:
	var hw := Cfg.PATH_HALF_WIDTH
	var n := Node3D.new()
	n.position = Seg.local(a, 0.0)
	s.node.add_child(n)
	var px := hw + 1.25
	var ph := 7.2
	for side in [-1.0, 1.0]:
		_inst(n, _mesh.pillar_box, Vector3(side * px, ph * 0.5, 0), Vector3.ZERO, Vector3(1.5, ph, 1.5), null, true)
		_inst(n, _mesh.pillar_box, Vector3(side * px, 0.3, 0), Vector3.ZERO, Vector3(2.0, 0.6, 2.0))
		_inst(n, _mesh.pillar_box, Vector3(side * px, ph + 0.1, 0), Vector3.ZERO, Vector3(1.9, 0.35, 1.9))
		_torch(n, 0.0, side * px, ph + 0.28)
		_model(n, "vines", Vector3(side * (px - 0.2), ph - 1.4, 0.8), Vector3(0, 1.8, 0), side * PI * 0.5)
	_inst(n, _mesh.pillar_box, Vector3(0, ph + 0.75, 0), Vector3.ZERO, Vector3(px * 2.0 + 2.6, 1.0, 1.7), null, true)
	_inst(n, _mesh.pillar_box, Vector3(0, ph + 1.45, 0), Vector3.ZERO, Vector3(px * 2.0 + 3.2, 0.4, 2.0))
	_inst(n, _mesh.idol, Vector3(0, ph + 0.75, 0.9), Vector3(PI * 0.5, 0, 0), Vector3(0.7, 0.7, 0.7))
	_near_fade(n)


## A world's own touch beside the path: ice crystals, a sandstone obelisk, a lava pool, coral.
func _extra(parent: Node3D, a: float, x: float, side: float) -> void:
	match str(_cw.extra):
		"ice":
			for k in _rng.randi_range(2, 4):
				var h := _rng.randf_range(1.2, 3.2)
				_inst(parent, _mesh.crystal, Seg.local(a + _rng.randf_range(-1.0, 1.0), x + side * _rng.randf_range(0.0, 1.2), h * 0.3),
					Vector3(_rng.randf_range(-0.35, 0.35), _rng.randf() * TAU, _rng.randf_range(-0.35, 0.35)), Vector3(0.7, h, 0.7))
		"obelisk":
			var h := _rng.randf_range(4.0, 6.5)
			var n := _inst(parent, _mesh.obelisk, Seg.local(a, x + side * 0.6, h * 0.5 - 0.3), Vector3(0, PI * 0.25, 0),
				Vector3(1.0, h, 1.0), null, true)
			_inst(n, _mesh.cap, Vector3(0, 0.5 + 0.25 / h, 0), Vector3.ZERO, Vector3(1.0, 0.5 / h * 2.0, 1.0))
		"lava":
			_model(parent, "rockmed", Seg.local(a, x + side * 0.8, -0.9), Vector3(2.6, 1.4, 2.6), _rng.randf() * TAU)
			_inst(parent, _mesh.lava, Seg.local(a, x + side * 0.8, -0.35), Vector3.ZERO, Vector3(1.6, 0.25, 1.6))
		"coral":
			for k in _rng.randi_range(2, 3):
				_model(parent, "bush1", Seg.local(a + _rng.randf_range(-1.2, 1.2), x + side * _rng.randf_range(0.0, 1.2), -0.3),
					Vector3(0, _rng.randf_range(0.9, 1.8), 0), _rng.randf() * TAU)


## The crossing into a new world: tall pillars in the new world's stone, a lintel carrying its name,
## torches, and the world's own flourish (icicles, gold caps, lava bowls, coral).
func _world_gate(s: Seg, a: float) -> void:
	var hw := Cfg.PATH_HALF_WIDTH
	var n := Node3D.new()
	n.position = Seg.local(a, 0.0)
	s.node.add_child(n)
	var px := hw + 1.5
	var ph := 9.0
	for side in [-1.0, 1.0]:
		_inst(n, _mesh.pillar_box, Vector3(side * px, ph * 0.5, 0), Vector3.ZERO, Vector3(2.0, ph, 2.0), null, true)
		_inst(n, _mesh.pillar_box, Vector3(side * px, 0.4, 0), Vector3.ZERO, Vector3(2.7, 0.8, 2.7))
		_torch(n, 0.0, side * (px - 1.6), 0.0)
		match str(_cw.extra):
			"ice":
				for k in 4:
					_inst(n, _mesh.icicle, Vector3(side * px + _rng.randf_range(-0.8, 0.8), ph + 0.2 - 0.6, 1.05),
						Vector3(PI, 0, 0), Vector3(1.0, _rng.randf_range(0.8, 1.6), 1.0))
			"obelisk":
				_inst(n, _mesh.cap, Vector3(side * px, ph + 2.2, 0), Vector3(0, PI * 0.25, 0), Vector3(2.2, 2.4, 2.2))
			"lava":
				_inst(n, _mesh.lava, Vector3(side * px, ph + 1.95, 0), Vector3.ZERO, Vector3(1.4, 0.5, 1.4))
			"coral":
				_model(n, "bush1", Vector3(side * px, ph + 1.6, 0), Vector3(0, 1.8, 0), _rng.randf() * TAU)
			_:
				_model(n, "vines", Vector3(side * (px - 0.3), ph - 1.6, 1.0), Vector3(0, 2.2, 0), side * PI * 0.5)
	_inst(n, _mesh.pillar_box, Vector3(0, ph + 1.0, 0), Vector3.ZERO, Vector3(px * 2.0 + 3.2, 2.0, 2.2), null, true)
	_inst(n, _mesh.pillar_box, Vector3(0, ph + 2.2, 0), Vector3.ZERO, Vector3(px * 2.0 + 3.8, 0.45, 2.5))
	var lbl := Label3D.new()
	lbl.text = str(_cw.name)
	lbl.font = Ui.font("title")
	lbl.font_size = 120
	lbl.outline_size = 26
	lbl.modulate = Color(1.0, 0.86, 0.4)
	lbl.outline_modulate = Color(0.12, 0.06, 0.0)
	lbl.pixel_size = 0.009
	lbl.position = Vector3(0, ph + 1.0, 1.13)
	lbl.shaded = false
	lbl.double_sided = false
	n.add_child(lbl)
	_near_fade(n)


## Glowing line across the path with two banner poles, where the player's best run ended.
func _best_marker(s: Seg, a: float) -> void:
	var hw := Cfg.PATH_HALF_WIDTH
	var n := Node3D.new()
	n.position = Seg.local(a, 0.0)
	s.node.add_child(n)
	_inst(n, _mesh.pillar_box, Vector3(0, 0.03, 0), Vector3.ZERO, Vector3(hw * 2.0, 0.06, 0.35), _m.best)
	for side in [-1.0, 1.0]:
		_inst(n, _mesh.pillar_box, Vector3(side * (hw + 0.4), 1.6, 0), Vector3.ZERO, Vector3(0.18, 3.2, 0.18), _m.best)
	var lbl := Label3D.new()
	lbl.text = "BEST  %d m" % int(best_mark)
	lbl.font = Ui.font("title")
	lbl.font_size = 96
	lbl.outline_size = 22
	lbl.modulate = Color(1.0, 0.85, 0.3)
	lbl.outline_modulate = Color(0.15, 0.08, 0.0)
	lbl.pixel_size = 0.012
	lbl.position = Vector3(0, 3.6, 0)
	lbl.shaded = false
	lbl.double_sided = false
	n.add_child(lbl)
	_near_fade(n)


func _torch(parent: Node3D, a: float, x: float, y: float) -> void:
	_inst(parent, _mesh.post, Seg.local(a, x, y + 0.65))
	_inst(parent, _mesh.bowl, Seg.local(a, x, y + 1.4))
	var f := _inst(parent, _mesh.flame, Seg.local(a, x, y + 1.66), Vector3.ZERO, Vector3(1.0, 1.6, 1.0))
	_inst(f, _mesh.flame_core, Vector3(0, -0.05, 0))
	f.set_meta("flame", true)


# ---------------------------------------------------------------- obstacles and pickups

func _obstacle_node(s: Seg, a: float, x: float) -> Node3D:
	var n := Node3D.new()
	n.position = Seg.local(a, x)
	s.node.add_child(n)
	return n


## Fallen tree trunk across the whole path: jump over it.
func _add_root(s: Seg, a: float) -> void:
	var hw := Cfg.PATH_HALF_WIDTH
	var n := _obstacle_node(s, a, 0.0)
	var tr := _model(n, "trunk", Vector3(0, -0.02, 0), Vector3(hw * 2.0 + 2.4, 0.72, 0.72), 0.0, true)
	tr.rotation = Vector3(_rng.randf_range(-0.3, 0.3), _rng.randf_range(-0.05, 0.05), 0.0)
	tr.visibility_range_end = 0.0
	# Roots clawing over the rail at each end.
	for side in [-1.0, 1.0]:
		var r := _model(n, "roots", Vector3(side * (hw + 0.4), -0.1, 0.0), Vector3(2.4, 1.0, 1.6),
			PI * 0.5 + side * 0.4, true)
		r.visibility_range_end = 0.0
	s.obstacles.append({"kind": "root", "a0": a - 0.4, "a1": a + 0.4, "x0": -9.0, "x1": 9.0,
		"y0": 0.0, "y1": 0.7, "node": n})


## Low overhead barrier: slide under it. Either a carved stone beam on two columns,
## or a tree trunk wedged between two rocks.
func _add_arch(s: Seg, a: float) -> void:
	var hw := Cfg.PATH_HALF_WIDTH
	var n := _obstacle_node(s, a, 0.0)
	if _rng.randf() < 0.55:
		for side in [-1.0, 1.0]:
			_inst(n, _mesh.pillar_box, Vector3(side * (hw + 0.55), 2.0, 0), Vector3.ZERO, Vector3(1.0, 4.0, 1.0), null, true)
			_inst(n, _mesh.pillar_box, Vector3(side * (hw + 0.55), 4.1, 0), Vector3.ZERO, Vector3(1.3, 0.3, 1.3))
		_inst(n, _mesh.beam, Vector3(0, 1.25 + 0.43, 0), Vector3.ZERO, Vector3.ONE, null, true)
		_inst(n, _mesh.beam_trim, Vector3(0, 1.25 + 0.97, 0))
		_inst(n, _mesh.idol, Vector3(0, 1.68, 0.5), Vector3(PI * 0.5, 0, 0), Vector3(0.45, 0.45, 0.45))
		_model(n, "vines", Vector3(-1.9, 2.1, 0.3), Vector3(0, 1.0, 0), 0.0).visibility_range_end = 0.0
		_model(n, "vines", Vector3(2.2, 2.1, -0.3), Vector3(0, 1.0, 0), PI).visibility_range_end = 0.0
	else:
		for side in [-1.0, 1.0]:
			_model(n, ROCKS[_rng.randi_range(0, 5)], Vector3(side * (hw + 0.9), -0.3, 0), Vector3(2.4, 2.6, 2.4),
				_rng.randf() * TAU, true).visibility_range_end = 0.0
		var tr := _model(n, "trunk", Vector3(0, 1.28, 0), Vector3(hw * 2.0 + 3.2, 0.85, 0.85), 0.0, true)
		tr.rotation.z = _rng.randf_range(-0.04, 0.04)
		tr.visibility_range_end = 0.0
	s.obstacles.append({"kind": "arch", "a0": a - 0.5, "a1": a + 0.5, "x0": -9.0, "x1": 9.0,
		"y0": 1.22, "y1": 4.0, "node": n})
	_near_fade(n)


## Fire jets roaring across the path from carved heads on both rails: slide under them.
func _add_fire(s: Seg, a: float) -> void:
	var hw := Cfg.PATH_HALF_WIDTH
	var n := _obstacle_node(s, a, 0.0)
	for side in [-1.0, 1.0]:
		_inst(n, _mesh.pillar_box, Vector3(side * (hw + 0.5), 1.1, 0), Vector3.ZERO, Vector3(1.0, 2.2, 1.1), null, true)
		_inst(n, _mesh.pillar_box, Vector3(side * (hw + 0.3), 1.75, 0), Vector3.ZERO, Vector3(0.8, 0.7, 0.8))
		_inst(n, _mesh.idol, Vector3(side * (hw - 0.05), 1.75, 0), Vector3(PI * 0.5, side * PI * 0.5, 0), Vector3(0.4, 0.4, 0.4))
	var jets := Node3D.new()
	n.add_child(jets)
	var length := hw + 0.7
	for side in [-1.0, 1.0]:
		# Narrow at the nozzle, flaring out towards the middle of the path.
		var rot := Vector3(0, 0, side * PI * 0.5)
		_inst(jets, _mesh.jet_outer, Vector3(side * (hw - length * 0.5 + 0.1), 1.78, 0), rot)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.55, 0.2)
	light.light_energy = 2.5
	light.omni_range = 6.0
	light.position = Vector3(0, 1.8, 0.6)
	n.add_child(light)
	s.obstacles.append({"kind": "fire", "a0": a - 0.5, "a1": a + 0.5, "x0": -9.0, "x1": 9.0,
		"y0": 1.22, "y1": 4.0, "node": n, "jet": jets})
	_near_fade(n)


## Spinning saw blade rising from a slot in one lane: change lanes or jump it.
func _add_blade(s: Seg, a: float, lane: int) -> void:
	var x := float(lane) * Cfg.LANE_WIDTH
	var n := _obstacle_node(s, a, x)
	_inst(n, _mesh.pillar_box, Vector3(0, 0.005, 0), Vector3.ZERO, Vector3(0.5, 0.02, 3.0), _m.slot)
	for side in [-1.0, 1.0]:
		_inst(n, _mesh.pillar_box, Vector3(side * 0.3, 0.01, 0), Vector3.ZERO, Vector3(0.08, 0.03, 3.0), _m.danger)
	var spin := Node3D.new()
	spin.position = Vector3(0, 0.1, 0)
	spin.set_meta("spin", true)
	n.add_child(spin)
	_inst(spin, _mesh.blade, Vector3.ZERO, Vector3(0, 0, PI * 0.5), Vector3.ONE, null, true)
	_inst(spin, _mesh.hub, Vector3.ZERO, Vector3(0, 0, PI * 0.5))
	for k in 12:
		var ang := TAU * k / 12.0
		_inst(spin, _mesh.tooth, Vector3(0, sin(ang) * 0.98, cos(ang) * 0.98), Vector3(ang, 0, 0))
	s.obstacles.append({"kind": "blade", "a0": a - 0.8, "a1": a + 0.8, "x0": x - 0.6, "x1": x + 0.6,
		"y0": 0.0, "y1": 0.95, "node": n, "spin": spin})


## Posts and ropes along both edges of the centre lane over a narrow bridge.
func _bridge_ropes(s: Seg, a0: float, a1: float) -> void:
	var lw := Cfg.LANE_WIDTH
	var n := Node3D.new()
	s.node.add_child(n)
	for side in [-1.0, 1.0]:
		var x: float = side * (lw * 0.5 + 0.05)
		var a := a0
		while a <= a1 + 0.01:
			_inst(n, _mesh.pillar_box, Seg.local(a, x, 0.45), Vector3.ZERO, Vector3(0.14, 0.9, 0.14), _m.rope)
			a += 3.0
		var mid := (a0 + a1) * 0.5
		_inst(n, _mesh.pillar_box, Seg.local(mid, x, 0.8), Vector3.ZERO, Vector3(0.05, 0.05, a1 - a0), _m.rope)


## Dither out the overhead parts of an obstacle as the camera passes through them.
func _near_fade(n: Node) -> void:
	for c in n.get_children():
		if c is GeometryInstance3D:
			var g: GeometryInstance3D = c
			g.visibility_range_begin = 4.0
			g.visibility_range_begin_margin = 1.5
			g.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		_near_fade(c)


## Mossy boulder blocking one lane: change lanes.
func _add_boulder(s: Seg, a: float, lane: int) -> void:
	var x := float(lane) * Cfg.LANE_WIDTH
	var n := _obstacle_node(s, a, x)
	var b := _model(n, ROCKS[_rng.randi_range(0, 5)], Vector3(0, -0.15, 0), Vector3(1.85, 2.25, 1.6),
		_rng.randf_range(-0.4, 0.4) + (PI if _rng.randf() < 0.5 else 0.0), true)
	b.visibility_range_end = 0.0
	s.obstacles.append({"kind": "boulder", "a0": a - 0.75, "a1": a + 0.75, "x0": x - 0.85, "x1": x + 0.85,
		"y0": 0.0, "y1": 2.3, "node": n})


# ---------------------------------------------------------------- moving obstacles (M5)
# Each is driven by how far the runner still is from it, never by the clock, so at any speed it
# warns early and reaches its final, dodgeable shape about a second before the runner arrives.
# Until then its hit box is parked out of reach (y0 = 99). `bot` tells the autoplay bot what
# the final shape asks for: "lane", "jump" or "slide".

## Floor spikes across every lane, glinting in their slots, that shoot up as you near: jump.
func _add_spikes(s: Seg, a: float) -> void:
	var hw := Cfg.PATH_HALF_WIDTH
	var n := _obstacle_node(s, a, 0.0)
	_inst(n, _mesh.pillar_box, Vector3(0, 0.005, 0), Vector3.ZERO, Vector3(hw * 2.0, 0.02, 1.1), _m.slot)
	for side in [-1.0, 1.0]:
		_inst(n, _mesh.pillar_box, Vector3(0, 0.012, side * 0.58), Vector3.ZERO, Vector3(hw * 2.0, 0.03, 0.07), _m.danger)
	var bed := Node3D.new()
	bed.position = Vector3(0, -0.5, 0)
	n.add_child(bed)
	_inst(bed, _mesh.spikes, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, null, true)
	s.obstacles.append({"kind": "spikes", "a0": a - 0.55, "a1": a + 0.55, "x0": -9.0, "x1": 9.0,
		"y0": 0.0, "y1": 0.6, "node": n, "move": "spikes", "part": bed, "hit": a, "bot": "jump", "t": 0.0})


## A carved block dropping out of the sky into one lane; its shadow grows first: change lanes.
func _add_dropstone(s: Seg, a: float, lane: int) -> void:
	var x := float(lane) * Cfg.LANE_WIDTH
	var n := _obstacle_node(s, a, x)
	var sh := _inst(n, _mesh.shadow, Vector3(0, 0.03, 0), Vector3.ZERO, Vector3.ONE * 0.2)
	var block := Node3D.new()
	block.position = Vector3(0, 16.0, 0)
	n.add_child(block)
	_inst(block, _mesh.pillar_box, Vector3(0, 0.85, 0), Vector3(0, _rng.randf_range(-0.2, 0.2), 0), Vector3(1.7, 1.7, 1.6), null, true)
	_inst(block, _mesh.idol, Vector3(0, 0.95, 0.82), Vector3(PI * 0.5, 0, 0), Vector3(0.4, 0.4, 0.4))
	block.visible = false
	s.obstacles.append({"kind": "dropstone", "a0": a - 0.8, "a1": a + 0.8, "x0": x - 0.85, "x1": x + 0.85,
		"y0": 99.0, "y1": 1.75, "node": n, "move": "drop", "part": block, "shade": sh, "hit": a,
		"bot": "lane", "t": 0.0, "done": false})


## A pillar beside the path that cracks, wobbles and crashes down across it: jump.
func _add_toppler(s: Seg, a: float) -> void:
	var hw := Cfg.PATH_HALF_WIDTH
	var side := 1.0 if _rng.randf() < 0.5 else -1.0
	var n := _obstacle_node(s, a, 0.0)
	var pivot := Node3D.new()
	pivot.position = Vector3(side * (hw + 0.9), 0.0, 0)
	n.add_child(pivot)
	var h := hw * 2.0 + 2.2
	_inst(pivot, _mesh.pillar_box, Vector3(0, h * 0.5, 0), Vector3.ZERO, Vector3(0.95, h, 0.95), null, true)
	_inst(pivot, _mesh.pillar_box, Vector3(0, h + 0.15, 0), Vector3.ZERO, Vector3(1.2, 0.3, 1.2))
	_inst(n, _mesh.pillar_box, Vector3(side * (hw + 0.9), 0.2, 0), Vector3.ZERO, Vector3(1.4, 0.4, 1.4))
	s.obstacles.append({"kind": "toppler", "a0": a - 0.55, "a1": a + 0.55, "x0": -9.0, "x1": 9.0,
		"y0": 99.0, "y1": 0.95, "node": n, "move": "topple", "part": pivot, "side": side, "hit": a,
		"bot": "jump", "t": 0.0, "done": false})
	_near_fade(n)


## A log on chains swinging fore and aft at head height, timed to sweep through as you arrive: slide.
func _add_swing(s: Seg, a: float) -> void:
	var hw := Cfg.PATH_HALF_WIDTH
	var n := _obstacle_node(s, a, 0.0)
	var top := 6.4
	for side in [-1.0, 1.0]:
		_inst(n, _mesh.pillar_box, Vector3(side * (hw + 0.6), top * 0.5, 0), Vector3.ZERO, Vector3(0.8, top, 0.8), null, true)
	_inst(n, _mesh.pillar_box, Vector3(0, top + 0.3, 0), Vector3.ZERO, Vector3(hw * 2.0 + 2.2, 0.6, 0.9), null, true)
	var pivot := Node3D.new()
	pivot.position = Vector3(0, top, 0)
	n.add_child(pivot)
	var swing_log := _model(pivot, "trunk", Vector3(0, -(top - 1.75), 0), Vector3(hw * 2.0 - 0.2, 0.8, 0.8), 0.0, true)
	swing_log.visibility_range_end = 0.0
	for side in [-1.0, 1.0]:
		_inst(pivot, _mesh.pillar_box, Vector3(side * (hw - 0.8), -(top - 1.75) * 0.5, 0), Vector3.ZERO,
			Vector3(0.07, top - 1.75, 0.07), _m.rope)
	s.obstacles.append({"kind": "swing", "a0": a - 0.6, "a1": a + 0.6, "x0": -9.0, "x1": 9.0,
		"y0": 1.22, "y1": 4.0, "node": n, "move": "swing", "part": pivot, "hit": a, "bot": "slide", "t": 0.0})
	_near_fade(n)


## A boulder that breaks loose further down the path and rolls at you in one lane: change lanes.
func _add_roller(s: Seg, a: float, lane: int) -> void:
	var x := float(lane) * Cfg.LANE_WIDTH
	var start := a + 24.0
	var n := _obstacle_node(s, start, x)
	var ball := Node3D.new()
	ball.position = Vector3(0, 1.05, 0)
	n.add_child(ball)
	var b := _model(ball, ROCKS[_rng.randi_range(0, 5)], Vector3(0, -1.0, 0), Vector3(2.1, 2.1, 2.1), 0.0, true)
	b.visibility_range_end = 0.0
	s.obstacles.append({"kind": "roller", "a0": start - 0.95, "a1": start + 0.95, "x0": x - 0.9, "x1": x + 0.9,
		"y0": 0.0, "y1": 2.1, "node": n, "move": "roll", "part": ball, "pos": start, "hit": start,
		"bot": "lane", "ba0": a - 2.0, "ba1": start + 1.0, "t": 0.0, "done": false})


# ---------------------------------------------------------------- set pieces (M6)

const ZIP_TOP0 := 4.9
const ZIP_TOP1 := 3.9


## Height of the runner's feet while hanging from the zip-line at distance ra.
static func zip_hang_y(ev: Dictionary, ra: float) -> float:
	var a0 := float(ev.a0) + 1.5
	var a1 := float(ev.a1) - 1.5
	var t := clampf((ra - a0) / (a1 - a0), 0.0, 1.0)
	return lerpf(ZIP_TOP0, ZIP_TOP1, t) - 2.05


func _set_piece(s: Seg, a: float, kind: String) -> void:
	var a1 := a + float(EVENT_LEN[kind])
	s.events.append({"kind": kind, "a0": a, "a1": a1})
	var hw := Cfg.PATH_HALF_WIDTH
	var lw := Cfg.LANE_WIDTH
	match kind:
		"temple":
			# A colonnade whose roof gives way: blocks crash into lanes one after another.
			var k := a + 2.0
			while k < a1:
				for side in [-1.0, 1.0]:
					var n := _obstacle_node(s, k, side * (hw + 0.6))
					_inst(n, _mesh.pillar_box, Vector3(0, 2.6, 0), Vector3.ZERO, Vector3(0.9, 5.2, 0.9), null, true)
					_inst(n, _mesh.pillar_box, Vector3(0, 5.35, 0), Vector3.ZERO, Vector3(1.2, 0.3, 1.2))
				var top := _obstacle_node(s, k, 0.0)
				_inst(top, _mesh.pillar_box, Vector3(0, 5.65, 0), Vector3(0, 0, _rng.randf_range(-0.05, 0.05)),
					Vector3(hw * 2.0 + 2.4, 0.5, 1.0))
				k += 7.0
			var lane := _rng.randi_range(-1, 1)
			var b := a + 10.0
			while b < a1 - 4.0:
				_add_dropstone(s, b, lane)
				var free := [-1, 0, 1]
				free.erase(lane)
				_coin_line(s, b - 6.0, b + 1.0, free[_rng.randi_range(0, 1)], COIN_Y)
				lane = free[_rng.randi_range(0, 1)]
				b += _rng.randf_range(10.0, 13.0)
		"chase":
			# A giant boulder rolls after you (run_screen drives it); dodge what is in front.
			var b := a + 14.0
			while b < a1 - 6.0:
				if _rng.randf() < 0.65:
					var l := _rng.randi_range(-1, 1)
					_add_boulder(s, b, l)
					var free := [-1, 0, 1]
					free.erase(l)
					_coin_line(s, b - 7.0, b + 1.0, free[_rng.randi_range(0, 1)], COIN_Y)
				else:
					_add_root(s, b)
					_coin_arc(s, b - 4.0, b + 4.0, _rng.randi_range(-1, 1))
				b += _rng.randf_range(12.0, 15.0)
		"zip":
			# A chasm with a rope across it: the runner grabs the handle and slides over.
			var g0 := a + 6.0
			var g1 := a1 - 6.0
			s.holes.append({"a0": g0, "a1": g1, "x0": -99.0, "x1": 99.0})
			for e in [[a + 1.5, ZIP_TOP0], [a1 - 1.5, ZIP_TOP1]]:
				var n := _obstacle_node(s, e[0], 0.0)
				for side in [-1.0, 1.0]:
					_inst(n, _mesh.rope_box, Vector3(side * (hw - 0.2), e[1] * 0.5, 0), Vector3.ZERO,
						Vector3(0.45, e[1], 0.45), null, true)
				_inst(n, _mesh.rope_box, Vector3(0, e[1], 0), Vector3.ZERO, Vector3(hw * 2.0, 0.35, 0.45))
			var rope_len := a1 - a - 3.0
			var rn := _obstacle_node(s, a + 1.5 + rope_len * 0.5, 0.0)
			var drop := ZIP_TOP0 - ZIP_TOP1
			_inst(rn, _mesh.rope_box, Vector3(0, (ZIP_TOP0 + ZIP_TOP1) * 0.5 + 0.1, 0), Vector3(atan2(-drop, rope_len), 0, 0),
				Vector3(0.035, 0.035, rope_len))
			for lane in [-1, 0, 1]:
				var c := g0 + 3.0
				while c < g1 - 2.0:
					if _rng.randf() < 0.5:
						_coin_line(s, c, c + 6.0, lane, zip_hang_y(s.events[-1], c + 3.0) + 0.9)
					c += 10.0
		"cart":
			# Mine rails in every lane; the runner rides a cart through barriers.
			var rail := Art.mat(null, Color(0.38, 0.36, 0.34), 0.35, Color(0, 0, 0), 1.0, 0.9)
			var wood: Material = _m.rope
			var mid := (a + a1) * 0.5
			var n := _obstacle_node(s, mid, 0.0)
			for lane in [-1, 0, 1]:
				for side in [-1.0, 1.0]:
					_inst(n, _mesh.pillar_box, Vector3(lane * lw + side * 0.45, 0.06, 0), Vector3.ZERO,
						Vector3(0.08, 0.12, a1 - a), rail)
			var k := a
			while k < a1:
				var sl := _obstacle_node(s, k, 0.0)
				_inst(sl, _mesh.pillar_box, Vector3(0, 0.02, 0), Vector3.ZERO, Vector3(hw * 2.0 - 0.2, 0.05, 0.3), wood)
				k += 1.6
			var b := a + 16.0
			while b < a1 - 8.0:
				if _rng.randf() < 0.7:
					var l := _rng.randi_range(-1, 1)
					_add_boulder(s, b, l)
					if _rng.randf() < 0.35:
						var free := [-1, 0, 1]
						free.erase(l)
						_add_boulder(s, b, free[_rng.randi_range(0, 1)])
					_coin_line(s, b - 7.0, b, _rng.randi_range(-1, 1), COIN_Y)
				else:
					_add_arch(s, b)
				b += _rng.randf_range(11.0, 14.0)


## Drive the moving obstacles of segment s. ra = runner's distance along s (negative while the
## runner is still on the segment before it).
func update_moving(s: Seg, ra: float, speed: float, dt: float) -> void:
	if s == null:
		return
	var v := maxf(speed, 6.0)
	for o in s.obstacles:
		var od: Dictionary = o
		if not od.has("move") or not is_instance_valid(od.node):
			continue
		var secs := (float(od.hit) - ra) / v          # seconds until the runner gets there
		var part: Node3D = od.part
		match str(od.move):
			"spikes":
				var up := clampf((1.0 - secs) / 0.18, 0.0, 1.0)
				part.position.y = lerpf(-0.5, 0.0, up * up * (3.0 - 2.0 * up))
				if up >= 1.0 and not od.get("done", false):
					od.done = true
					Sfx.play("slide", 1.4)
			"drop":
				# Shadow grows from 2.6 s; the block falls 1.75 -> 1.2 s before arrival.
				(od.shade as Node3D).scale = Vector3.ONE * clampf((2.6 - secs) / 1.4, 0.15, 1.0)
				var f := clampf((1.75 - secs) / 0.55, 0.0, 1.0)
				part.visible = f > 0.0
				part.position.y = 16.0 * (1.0 - f * f)
				if f >= 1.0 and not od.done:
					od.done = true
					od.y0 = 0.0
					(od.shade as Node3D).visible = false
					impact.emit(part.global_position, 0.45)
					Sfx.play("smash")
			"topple":
				# Wobbles from 2.4 s, falls 1.6 -> 1.1 s before arrival.
				var side: float = od.side
				var wob := clampf((2.4 - secs) / 0.8, 0.0, 1.0)
				var f := clampf((1.6 - secs) / 0.5, 0.0, 1.0)
				var ang := f * f * (PI * 0.5 - 0.08) + (sin(Time.get_ticks_msec() * 0.03) * 0.03 * wob if f == 0.0 else 0.0)
				part.rotation.z = side * ang
				if f >= 1.0 and not od.done:
					od.done = true
					od.y0 = 0.0
					impact.emit(part.global_position - Vector3(0, 0, 0), 0.55)
					Sfx.play("smash")
			"swing":
				# At the bottom of its arc exactly when the runner arrives.
				var ph := secs * 2.4
				part.rotation.x = sin(ph) * 0.75 * clampf(secs / 0.6, 0.35, 1.0)
			"roll":
				# Breaks loose when the runner is 4.2 s away, rolls at 9 m/s toward them.
				if secs < 4.2 and not od.done:
					od.t = float(od.t) + dt
					var pos: float = float(od.pos) - 9.0 * dt
					od.pos = pos
					od.hit = pos
					od.a0 = pos - 0.95
					od.a1 = pos + 0.95
					(od.node as Node3D).position = Seg.local(pos, (float(od.x0) + float(od.x1)) * 0.5)
					part.rotation.x += dt * 9.0 / 1.05
					if float(od.t) < dt * 1.5:
						Sfx.play("whoosh", 0.6)
						impact.emit(part.global_position, 0.2)
					if float(od.t) > 7.0:
						od.done = true
						od.y0 = 99.0
						(od.node as Node3D).visible = false


func _coin_line(s: Seg, a0: float, a1: float, lane: int, y: float) -> void:
	var x := float(lane) * Cfg.LANE_WIDTH
	var a := maxf(a0, 1.0)
	while a <= minf(a1, s.length - 2.0):
		if not s.is_hole(a, x):
			_add_coin(s, a, x, y)
		a += 1.8


## Trail that hops lane to lane: straight runs joined by diagonal steps.
func _coin_zigzag(s: Seg, a0: float, a1: float) -> void:
	var lw := Cfg.LANE_WIDTH
	var lane := _rng.randi_range(-1, 1)
	var dir := 1 if lane < 1 else -1
	var a := maxf(a0, 1.0)
	var since := 0.0
	var x := float(lane) * lw
	while a <= minf(a1, s.length - 2.0):
		if not s.is_hole(a, x):
			_add_coin(s, a, x, COIN_Y)
		a += 1.6
		since += 1.6
		if since >= 4.8:
			var target := lane + dir
			if target > 1 or target < -1:
				dir = -dir
				target = lane + dir
			lane = target
			since = 0.0
		x = move_toward(x, float(lane) * lw, lw * 0.5)


## Smooth S-curve sweeping from one side of the path to the other.
func _coin_wave(s: Seg, a0: float, a1: float) -> void:
	var lw := Cfg.LANE_WIDTH
	var phase := _rng.randf() * TAU
	var a := maxf(a0, 1.0)
	while a <= minf(a1, s.length - 2.0):
		var x := sin(phase + (a - a0) / (a1 - a0) * TAU) * lw
		if not s.is_hole(a, x):
			_add_coin(s, a, x, COIN_Y)
		a += 1.5


func _coin_arc(s: Seg, a0: float, a1: float, lane: int) -> void:
	var x := float(lane) * Cfg.LANE_WIDTH
	var n := 7
	for k in range(n + 1):
		var t := float(k) / float(n)
		_add_coin(s, a0 + (a1 - a0) * t, x, COIN_Y + 1.4 * sin(PI * t))


func _add_coin(s: Seg, a: float, x: float, y: float) -> void:
	s.coins.append({"a": a, "x": x, "y": y, "i": s.coins.size(), "taken": false})


# ---------------------------------------------------------------- coins (batched)
# Every coin of a segment is one instance in two MultiMeshes (rim and face): two draw calls
# instead of two per coin, and no scene nodes per coin.

const COIN_TILT := Basis(Vector3.RIGHT, PI * 0.5)


func _build_coins(s: Seg) -> void:
	if s.coins.is_empty() or s.node == null:
		return
	s.coin_mm = []
	for mesh in [_mesh.coin_rim, _mesh.coin]:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = s.coins.size()
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		s.node.add_child(mi)
		s.coin_mm.append(mm)
	for c in s.coins:
		coin_set(s, c, 0.0)


## Place (or re-place, after a magnet pull) one coin, turned `angle` radians about its axis.
func coin_set(s: Seg, c: Dictionary, angle: float) -> void:
	if s.coin_mm.is_empty():
		return
	var t := Transform3D(Basis(Vector3.UP, angle) * COIN_TILT, Seg.local(float(c.a), float(c.x), float(c.y)))
	for mm in s.coin_mm:
		(mm as MultiMesh).set_instance_transform(int(c.i), t)


func coin_hide(s: Seg, c: Dictionary) -> void:
	if s.coin_mm.is_empty():
		return
	var t := Transform3D(Basis().scaled(Vector3.ZERO), Seg.local(float(c.a), float(c.x), float(c.y)))
	for mm in s.coin_mm:
		(mm as MultiMesh).set_instance_transform(int(c.i), t)


func coin_global(s: Seg, c: Dictionary) -> Vector3:
	return s.point(float(c.a), float(c.x), float(c.y))


func _add_powerup(s: Seg, a: float, lane: int, kind: String) -> void:
	var x := float(lane) * Cfg.LANE_WIDTH
	if s.is_hole(a, x):
		return
	var p := {"a": a, "x": x, "y": 1.2, "kind": kind, "taken": false}
	var node := Node3D.new()
	node.position = Seg.local(a, x, 1.2)
	s.node.add_child(node)
	var spin := Node3D.new()
	node.add_child(spin)
	if kind == "box":
		_mystery_box(node, spin)
		p["node"] = node
		p["spin"] = spin
		s.powerups.append(p)
		return
	_inst(node, _mesh.orb, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, _m[kind + "_glow"])
	match kind:
		"gem":
			_inst(spin, _mesh.gem, Vector3.ZERO, Vector3.ZERO, Vector3(1.0, 1.5, 1.0))
		"magnet":
			_inst(spin, _mesh.magnet_icon, Vector3.ZERO)
			_inst(spin, _mesh.magnet_tip, Vector3(-0.22, 0.3, 0))
			_inst(spin, _mesh.magnet_tip, Vector3(0.22, 0.3, 0))
		"boost":
			_inst(spin, _mesh.bolt, Vector3.ZERO)
		_:
			_inst(spin, _mesh.shield_icon, Vector3.ZERO, Vector3(PI * 0.5, 0, 0), Vector3(1.0, 1.0, 1.25))
			_inst(spin, _mesh.shield_rim, Vector3.ZERO, Vector3(PI * 0.5, 0, 0), Vector3(1.0, 1.0, 1.25))
	var light := OmniLight3D.new()
	light.light_color = (_m[kind] as StandardMaterial3D).emission
	light.light_energy = 1.2
	light.omni_range = 3.5
	node.add_child(light)
	p["node"] = node
	p["spin"] = spin
	s.powerups.append(p)


## Mystery box: a gold-banded treasure chest with a glowing "?" and a beam of light above it, so
## it can be spotted from far down the path.
func _mystery_box(node: Node3D, spin: Node3D) -> void:
	if not _m.has("box_wood"):
		_m.box_wood = Art.mat(null, Color(0.42, 0.22, 0.1), 0.75)
		_m.box_glow = PowerFx._add_mat(Color(1.0, 0.78, 0.3), 0.55)
		_m.box_beam = PowerFx._add_mat(Color(1.0, 0.8, 0.35), 0.35)
		_mesh.box_part = _box(Vector3(1, 1, 1), null)
		var beam := CylinderMesh.new()
		beam.top_radius = 0.25
		beam.bottom_radius = 0.55
		beam.height = 9.0
		beam.radial_segments = 12
		beam.cap_top = false
		beam.cap_bottom = false
		_mesh.box_beam = beam
	spin.scale = Vector3.ONE * 1.4
	# Chest body, curved-ish lid (two slabs), gold bands and corners.
	_inst(spin, _mesh.box_part, Vector3(0, -0.12, 0), Vector3.ZERO, Vector3(0.9, 0.5, 0.6), _m.box_wood, true)
	_inst(spin, _mesh.box_part, Vector3(0, 0.2, 0), Vector3.ZERO, Vector3(0.92, 0.16, 0.62), _m.box_wood)
	_inst(spin, _mesh.box_part, Vector3(0, 0.32, 0), Vector3.ZERO, Vector3(0.92, 0.1, 0.42), _m.box_wood)
	for bx in [-0.3, 0.3]:
		_inst(spin, _mesh.box_part, Vector3(bx, 0.05, 0), Vector3.ZERO, Vector3(0.09, 0.72, 0.64), _m.gold)
	_inst(spin, _mesh.box_part, Vector3(0, 0.12, 0), Vector3.ZERO, Vector3(0.94, 0.06, 0.64), _m.gold)
	_inst(spin, _mesh.box_part, Vector3(0, 0.03, 0.31), Vector3.ZERO, Vector3(0.16, 0.2, 0.04), _m.gold_face)
	for side in [-1.0, 1.0]:
		var q := Label3D.new()
		q.text = "?"
		q.font_size = 120
		q.pixel_size = 0.004
		q.outline_size = 18
		q.modulate = Color(1.0, 0.92, 0.5)
		q.outline_modulate = Color(0.45, 0.2, 0.02)
		q.position = Vector3(0, -0.1, side * 0.315)
		q.rotation.y = 0.0 if side > 0 else PI
		q.shaded = false
		spin.add_child(q)
	# Soft glow shell and a beam of light rising from it.
	_inst(node, _mesh.orb, Vector3.ZERO, Vector3.ZERO, Vector3.ONE * 1.25, _m.box_glow)
	_inst(node, _mesh.box_beam, Vector3(0, 4.2, 0), Vector3.ZERO, Vector3.ONE, _m.box_beam)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.78, 0.35)
	light.light_energy = 1.8
	light.omni_range = 4.5
	node.add_child(light)


func coin_local(c: Dictionary) -> Vector3:
	return Seg.local(float(c.a), float(c.x), float(c.y))
