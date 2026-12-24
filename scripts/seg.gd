class_name Seg
extends RefCounted
## One straight piece of path. It starts at a corner centre (origin), runs along dir
## for `length` metres, and ends at the next corner centre.
## Gameplay positions are (a, x, y): a = metres along dir from origin, x = metres to the right.
## The square corner platform at the end (a in length +- half width) belongs to this segment.

var index := 0
var origin := Vector3.ZERO
var dir := Vector3.FORWARD
var right := Vector3.RIGHT
var length := 60.0
var heading := 0                    # 0..3, quarter turns to the right of the start heading
var end_turn := 1                   # -1 corner turns left, 1 turns right, 0 = T (both)
var node: Node3D = null
var start_d := 0.0                  # run distance where this segment starts (picks its world)
var world := 0                      # Worlds index
var gate := false                   # first segment of a new world: build the crossing gate

var holes: Array = []               # {a0, a1, x0, x1}
var obstacles: Array = []           # {kind, a0, a1, x0, x1, y0, y1, node}
var coins: Array = []               # {a, x, y, i, taken}: drawn by coin_mm, one instance each
var coin_mm: Array = []             # [rim MultiMesh, face MultiMesh]: all coins in two draw calls
var powerups: Array = []            # {a, x, y, kind, node, spin, taken}
var decor: Array = []               # {node, c: Vector2 world XZ, r} scenery that can be removed
var events: Array = []              # set pieces: {kind, a0, a1}
var branches: Array = []            # for T corners: [left Seg, right Seg] until the player picks one


static func dir_of(h: int) -> Vector3:
	match posmod(h, 4):
		0: return Vector3(0, 0, -1)
		1: return Vector3(1, 0, 0)
		2: return Vector3(0, 0, 1)
		_: return Vector3(-1, 0, 0)


func setup(h: int, start: Vector3, seg_len: float) -> void:
	heading = posmod(h, 4)
	origin = start
	dir = dir_of(heading)
	right = dir_of(heading + 1)
	length = seg_len


func basis() -> Basis:
	return Basis(right, Vector3.UP, -dir)


func xform() -> Transform3D:
	return Transform3D(basis(), origin)


func end_point() -> Vector3:
	return origin + dir * length


## World position for path coordinates.
func point(a: float, x: float, y: float = 0.0) -> Vector3:
	return origin + dir * a + right * x + Vector3.UP * y


## Local position inside this segment's node.
static func local(a: float, x: float, y: float = 0.0) -> Vector3:
	return Vector3(x, y, -a)


func allows(turn: int) -> bool:
	return end_turn == 0 or end_turn == turn


func is_hole(a: float, x: float) -> bool:
	for h in holes:
		var hd: Dictionary = h
		if a > float(hd.a0) + 0.25 and a < float(hd.a1) - 0.25 and x > float(hd.x0) and x < float(hd.x1):
			return true
	return false


## World-space rectangle this segment covers, for overlap tests: Rect2 on the XZ plane.
func footprint(margin: float) -> Rect2:
	var hw := Cfg.PATH_HALF_WIDTH + margin
	var a := origin - dir * hw
	var b := origin + dir * (length + hw)
	var r := Rect2(Vector2(a.x, a.z), Vector2.ZERO)
	r = r.expand(Vector2(b.x, b.z))
	return r.grow_individual(
		hw if absf(dir.z) > 0.5 else 0.0, hw if absf(dir.x) > 0.5 else 0.0,
		hw if absf(dir.z) > 0.5 else 0.0, hw if absf(dir.x) > 0.5 else 0.0)


## This segment's scene node plus those of any branches built beyond it.
func all_nodes() -> Array:
	var out: Array = []
	if node != null and is_instance_valid(node):
		out.append(node)
	for b in branches:
		out.append_array((b as Seg).all_nodes())
	return out


func free_node() -> void:
	if node != null and is_instance_valid(node):
		node.queue_free()
	node = null
	for b in branches:
		(b as Seg).free_node()
