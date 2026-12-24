extends Node
## Save data (autoload "Profile"). Stored in user://save.json, written atomically with a backup
## copy so a crash mid-write can never wipe progress.

const SAVE_PATH := "user://save.json"
const TMP_PATH := "user://save.tmp"
const BAK_PATH := "user://save.bak"

var coins: int = 0
var gems: int = 0
var best_score: int = 0
var best_distance: int = 0
var selected: String = "rex"
var unlocked: Array = ["rex"]
var sound_on: bool = true          # sound effects
var music_on: bool = true
var haptics_on: bool = true
var tilt_on: bool = true
var tutorial_done: bool = false
var quality: int = 1                # 0 = full; each step trades looks for frame rate (new players start at 1)
var quality_auto: bool = true       # adapt quality to the frame rate (both ways); off = pinned

# Missions: three active at a time; finishing all three raises the score multiplier.
var mission_level: int = 1
var missions: Array = []            # [{id, kind, target, run, progress, done}]

# Daily reward calendar and spin.
var daily_streak: int = 0           # days claimed in the current streak (0..7)
var daily_last: int = -1            # day number of the last claim
var spin_last: int = -1             # day number of the last free spin

# Upgrades and consumables.
var upgrades: Dictionary = {"magnet": 0, "boost": 0, "shield": 0, "coin_value": 0}
var head_starts: int = 0

var leaderboard: Array = []         # top runs: [{score, distance, coins, char, day}]
var stats: Dictionary = {}          # lifetime numbers, see stat()


func _ready() -> void:
	load_save()
	if missions.is_empty():
		Missions.refill()


func load_save() -> void:
	var d := _read(SAVE_PATH)
	if d.is_empty():
		d = _read(BAK_PATH)
	if d.is_empty():
		return
	coins = int(d.get("coins", 0))
	gems = int(d.get("gems", 0))
	best_score = int(d.get("best_score", 0))
	best_distance = int(d.get("best_distance", 0))
	selected = str(d.get("selected", "rex"))
	unlocked = d.get("unlocked", ["rex"])
	sound_on = bool(d.get("sound_on", true))
	music_on = bool(d.get("music_on", true))
	haptics_on = bool(d.get("haptics_on", true))
	tilt_on = bool(d.get("tilt_on", true))
	tutorial_done = bool(d.get("tutorial_done", best_score > 0))
	quality = clampi(int(d.get("quality", 1)), 0, 3)
	quality_auto = bool(d.get("quality_auto", true))
	mission_level = maxi(1, int(d.get("mission_level", 1)))
	missions = d.get("missions", [])
	daily_streak = int(d.get("daily_streak", 0))
	daily_last = int(d.get("daily_last", -1))
	spin_last = int(d.get("spin_last", -1))
	var up: Dictionary = d.get("upgrades", {})
	for k in upgrades:
		upgrades[k] = int(up.get(k, 0))
	head_starts = int(d.get("head_starts", 0))
	leaderboard = d.get("leaderboard", [])
	stats = d.get("stats", {})
	if not unlocked.has(selected):
		selected = "rex"


func _read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var data: Variant = JSON.parse_string(f.get_as_text())
	return data if typeof(data) == TYPE_DICTIONARY else {}


func save() -> void:
	var text := JSON.stringify({
		"version": 2,
		"coins": coins,
		"gems": gems,
		"best_score": best_score,
		"best_distance": best_distance,
		"selected": selected,
		"unlocked": unlocked,
		"sound_on": sound_on,
		"music_on": music_on,
		"haptics_on": haptics_on,
		"tilt_on": tilt_on,
		"tutorial_done": tutorial_done,
		"quality": quality,
		"quality_auto": quality_auto,
		"mission_level": mission_level,
		"missions": missions,
		"daily_streak": daily_streak,
		"daily_last": daily_last,
		"spin_last": spin_last,
		"upgrades": upgrades,
		"head_starts": head_starts,
		"leaderboard": leaderboard,
		"stats": stats,
	})
	# Write to a temp file, keep the previous save as a backup, then swap in the new one.
	var f := FileAccess.open(TMP_PATH, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(text)
	f.close()
	var dir := DirAccess.open("user://")
	if dir == null:
		return
	if dir.file_exists("save.json"):
		dir.copy("save.json", "save.bak")
	dir.rename("save.tmp", "save.json")


func is_unlocked(id: String) -> bool:
	return unlocked.has(id)


func unlock(id: String, cost: int) -> bool:
	if is_unlocked(id) or coins < cost:
		return false
	coins -= cost
	unlocked.append(id)
	save()
	return true


func spend_coins(amount: int) -> bool:
	if coins < amount:
		return false
	coins -= amount
	save()
	return true


func spend_gems(amount: int) -> bool:
	if gems < amount:
		return false
	gems -= amount
	save()
	return true


func add_coins(amount: int) -> void:
	coins += amount
	save()


func add_gems(amount: int) -> void:
	gems += amount
	save()


func record_best(score: int) -> void:
	if score > best_score:
		best_score = score
	save()


## Called once when a run ends for good (not on revive). Updates the leaderboard and stats.
func record_run(score: int, distance: int, coins_run: int, cause: String) -> void:
	best_score = maxi(best_score, score)
	best_distance = maxi(best_distance, distance)
	if score > 0:
		leaderboard.append({"score": score, "distance": distance, "coins": coins_run,
			"char": selected, "day": today(), "world": stat("run_world")})
		leaderboard.sort_custom(func(x, y): return int(x.score) > int(y.score))
		if leaderboard.size() > 10:
			leaderboard.resize(10)
	add_stat("runs", 1)
	add_stat("distance", distance)
	add_stat("coins", coins_run)
	add_stat("best_coins", maxi(0, coins_run - stat("best_coins")))
	var deaths: Dictionary = stats.get("deaths", {})
	deaths[cause] = int(deaths.get(cause, 0)) + 1
	stats["deaths"] = deaths
	save()


func stat(key: String) -> int:
	return int(stats.get(key, 0))


func add_stat(key: String, amount: int) -> void:
	stats[key] = stat(key) + amount


func unlock_with_gems(id: String, cost: int) -> bool:
	if is_unlocked(id) or gems < cost:
		return false
	gems -= cost
	unlocked.append(id)
	save()
	return true


func set_selected(id: String) -> void:
	if is_unlocked(id):
		selected = id
		save()


func set_sound(on: bool) -> void:
	sound_on = on
	save()


## Local calendar day number (days since 1970 in the phone's time zone).
static func today() -> int:
	var d := Time.get_date_dict_from_system()
	return int(Time.get_unix_time_from_datetime_dict({"year": d.year, "month": d.month, "day": d.day}) / 86400)


## Gameplay numbers that upgrades change.
func power_time(kind: String) -> float:
	var base := {"magnet": Cfg.MAGNET_TIME, "boost": Cfg.BOOST_TIME, "shield": Cfg.SHIELD_TIME}
	return float(base.get(kind, 5.0)) + 2.0 * int(upgrades.get(kind, 0))


func vibrate(ms: int) -> void:
	if haptics_on and OS.has_feature("mobile"):
		Input.vibrate_handheld(ms)
