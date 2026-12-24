class_name Worlds
extends RefCounted
## The five worlds a run passes through, in order, each LENGTH metres long, then round again.
## Everything that makes a world look like itself lives here: sky photo and light, the path's
## stone and what grows in its cracks, rails, cliffs, carved stone, how rocks, trees and shrubs
## are dressed, and the ambient particles. Scenery and Track read these; nothing else does.

const LENGTH := 900.0        # metres per world
const BLEND := 160.0         # light and sky blend over this many metres after a crossing

static var _list: Array = []


static func all() -> Array:
	if not _list.is_empty():
		return _list
	_list = [
		{
			"id": "jungle", "music": "run", "amb_loop": "", "name": "LOST JUNGLE", "sky": "res://assets/sky/sky.hdr",
			"tint": Color(0.97, 1.02, 0.95), "sun": Color(1.0, 0.95, 0.84), "sun_e": 1.3,
			"fog": Color(0.74, 0.84, 0.80), "fog_d": 0.0058, "top": Color(0.97, 1.0, 0.96),
			"shade": Color(0.58, 0.70, 0.68), "amb": 1.0, "sat": 1.16, "sea_glow": 0.0,
			"floor": ["stone_pathway", Color(1.0, 0.96, 0.91), Color(0.15, 0.19, 0.08), Color(0.30, 0.24, 0.18)],
			"wall": ["mossy_sandstone", Color(1.05, 1.0, 0.92)],
			"cliff": ["cliff_side", Color(0.95, 0.9, 0.86)],
			"ruin": ["mossy_sandstone", Color(1.08, 1.02, 0.94)],
			"rock": [], "tree": [], "shrub": [], "swap": {}, "ambient": "pollen", "extra": "jungle",
		},
		{
			"id": "frozen", "music": "frozen", "amb_loop": "res://assets/audio/ambience/wind.ogg", "name": "FROZEN KINGDOM", "sky": "res://assets/sky/snow_field_puresky.hdr",
			"tint": Color(0.95, 1.0, 1.1), "sun": Color(0.92, 0.96, 1.05), "sun_e": 1.15,
			"fog": Color(0.82, 0.88, 0.96), "fog_d": 0.0085, "top": Color(1.0, 1.0, 1.02),
			"shade": Color(0.70, 0.78, 0.90), "amb": 1.05, "sat": 0.92, "sea_glow": 0.0,
			"floor": ["slab_tiles", Color(0.9, 0.95, 1.04), Color(0.86, 0.91, 0.98), Color(0.70, 0.78, 0.88)],
			"wall": ["castle_wall_slates", Color(0.92, 0.97, 1.06)],
			"cliff": ["marble_cliff_01", Color(0.96, 0.98, 1.04)],
			"ruin": ["castle_wall_slates", Color(0.95, 1.0, 1.08)],
			# Snow-laden: rocks become pale marble, trees and shrubs frosted white.
			"rock": ["marble_cliff_01", Color(1.0, 1.02, 1.08)],
			"tree": ["#", Color(0.74, 0.82, 0.94)], "shrub": ["#", Color(0.78, 0.86, 0.96)],
			"swap": {"fern": "bush1", "tallgrass": "bush1", "bushflower": "bush1"}, "ambient": "snow", "extra": "ice",
		},
		{
			"id": "desert", "music": "desert", "amb_loop": "res://assets/audio/ambience/wind.ogg", "name": "FORGOTTEN DESERT", "sky": "res://assets/sky/qwantani_noon_puresky.hdr",
			"tint": Color(1.06, 1.0, 0.9), "sun": Color(1.0, 0.92, 0.78), "sun_e": 1.55,
			"fog": Color(0.93, 0.85, 0.72), "fog_d": 0.0048, "top": Color(1.0, 0.95, 0.86),
			"shade": Color(0.86, 0.73, 0.58), "amb": 1.05, "sat": 1.1, "sea_glow": 0.0,
			"floor": ["red_sandstone_pavement", Color(1.02, 0.97, 0.9), Color(0.80, 0.67, 0.46), Color(0.72, 0.56, 0.38)],
			"wall": ["yellow_stone_wall", Color(1.05, 1.0, 0.92)],
			"cliff": ["cliff_side", Color(1.12, 0.96, 0.78)],
			"ruin": ["yellow_stone_wall", Color(1.08, 1.02, 0.92)],
			"rock": ["cliff_side", Color(1.1, 0.95, 0.76)],
			"tree": [], "shrub": ["#", Color(0.78, 0.68, 0.42)],
			"swap": {"tree1": "palm5", "tree2": "palm5", "tree4": "palm5", "tree7": "palm5", "tree8": "palm5",
				"fern": "tallgrass", "bushflower": "tallgrass", "vines": ""}, "ambient": "sand", "extra": "obelisk",
		},
		{
			"id": "inferno", "music": "inferno", "amb_loop": "", "name": "INFERNO TEMPLE", "sky": "res://assets/sky/industrial_sunset_02_puresky.hdr",
			"tint": Color(1.25, 0.72, 0.52), "sun": Color(1.0, 0.56, 0.36), "sun_e": 1.15,
			"fog": Color(0.42, 0.17, 0.10), "fog_d": 0.0105, "top": Color(1.0, 0.42, 0.14),
			"shade": Color(0.32, 0.06, 0.03), "amb": 0.75, "sat": 1.15, "sea_glow": 1.0,
			"floor": ["volcanic_herringbone_01", Color(0.95, 0.88, 0.86), Color(0.10, 0.08, 0.08), Color(0.26, 0.12, 0.07)],
			"wall": ["stacked_stone_wall", Color(0.55, 0.48, 0.47)],
			"cliff": ["dark_rock_02", Color(0.8, 0.72, 0.7)],
			"ruin": ["stacked_stone_wall", Color(0.62, 0.52, 0.5)],
			"rock": ["dark_rock_02", Color(0.75, 0.66, 0.64)],
			"tree": ["#", Color(0.09, 0.07, 0.07)], "shrub": ["#", Color(0.12, 0.08, 0.07)],
			"swap": {"tree1": "tree7", "tree2": "tree8", "tree4": "tree7", "fern": "", "bushflower": "", "tallgrass": "",
				"vines": ""}, "ambient": "embers", "extra": "lava",
		},
		{
			"id": "sunken", "music": "sunken", "amb_loop": "", "name": "SUNKEN KINGDOM", "sky": "res://assets/sky/snow_field_puresky.hdr",
			"tint": Color(0.42, 0.82, 0.92), "sun": Color(0.62, 0.92, 1.0), "sun_e": 0.95,
			"fog": Color(0.16, 0.42, 0.52), "fog_d": 0.016, "top": Color(0.42, 0.80, 0.86),
			"shade": Color(0.10, 0.30, 0.40), "amb": 0.95, "sat": 1.12, "sea_glow": 0.0,
			"floor": ["stone_floor", Color(0.82, 0.96, 0.96), Color(0.08, 0.32, 0.27), Color(0.20, 0.30, 0.28)],
			"wall": ["coral_fort_wall_01", Color(0.9, 1.0, 1.0)],
			"cliff": ["seaside_rock", Color(0.8, 0.95, 0.98)],
			"ruin": ["coral_fort_wall_01", Color(0.92, 1.02, 1.02)],
			"rock": ["seaside_rock", Color(0.82, 0.98, 1.0)],
			# Trees become kelp, shrubs coral.
			"tree": ["#", Color(0.16, 0.42, 0.22)], "shrub": ["#coral", Color(1.0, 0.45, 0.45)],
			"swap": {"tree1": "tallgrass", "tree2": "tallgrass", "tree4": "tallgrass", "tree7": "tallgrass", "tree8": "tallgrass",
				"fern": "bushflower"}, "ambient": "bubbles", "extra": "coral",
		},
	]
	return _list


static func count() -> int:
	return all().size()


## World index for a distance along the run.
static func index_at(d: float) -> int:
	return int(maxf(d, 0.0) / LENGTH) % count()


static func get_world(i: int) -> Dictionary:
	return all()[posmod(i, count())]


static func by_id(id: String) -> int:
	for i in count():
		if str(all()[i].id) == id:
			return i
	return 0


# ---------------------------------------------------------------- background loading

static var _requested: Dictionary = {}     # path -> true while loading
static var _held: Dictionary = {}          # path -> Resource (kept so later load() calls hit the cache)


## Start loading world i's textures, sky and music on a background thread, so building its first
## segment (and the sky and music switch) does not stall a frame. Call well before the crossing.
static func prefetch(i: int) -> void:
	var w := get_world(i)
	var paths: Array = [str(w.sky), "res://assets/audio/music/%s.ogg" % str(w.music)]
	if str(w.amb_loop) != "":
		paths.append(str(w.amb_loop))
	for key in ["floor", "wall", "cliff", "ruin", "rock"]:
		var spec: Array = w[key]
		if spec.size() >= 2:
			for f in ["albedo.jpg", "normal.jpg", "arm.jpg"]:
				paths.append("res://assets/textures/%s/%s" % [str(spec[0]), f])
	for p in paths:
		if _held.has(p) or _requested.has(p) or not ResourceLoader.exists(p):
			continue
		if ResourceLoader.load_threaded_request(p) == OK:
			_requested[p] = true


## Collect finished background loads (call every frame).
static func poll() -> void:
	if _requested.is_empty():
		return
	for p in _requested.keys():
		var st := ResourceLoader.load_threaded_get_status(p)
		if st == ResourceLoader.THREAD_LOAD_LOADED:
			_held[p] = ResourceLoader.load_threaded_get(p)
			_requested.erase(p)
		elif st == ResourceLoader.THREAD_LOAD_FAILED or st == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			_requested.erase(p)
