class_name Progress
extends RefCounted
## M9 progression: achievements, the daily challenge and world unlocks. Everything is earned by
## playing; rewards are coins and gems for cosmetics, never an in-run advantage.
## State lives in Profile.stats (saved with the profile):
##   ach: [ids earned]   max_world: farthest world reached   start_world: chosen start world
##   ev_<kind>: set pieces cleared   near: near misses   dc_done: day the daily challenge was done

## id, title, description, kind (total = lifetime + this run, best = best single run), key, target, gems
const ACHIEVEMENTS := [
	["first_steps", "First Steps", "Finish your first run", "total", "runs", 1, 2],
	["sprinter", "Sprinter", "Run 1,000 m in one run", "best", "distance", 1000, 3],
	["marathon", "Marathoner", "Run 3,000 m in one run", "best", "distance", 3000, 8],
	["legend", "Temple Legend", "Run 6,000 m in one run", "best", "distance", 6000, 15],
	["wanderer", "Wanderer", "Run 25,000 m in total", "total", "distance", 25000, 6],
	["globetrotter", "Globetrotter", "Run 100,000 m in total", "total", "distance", 100000, 15],
	["hoarder", "Hoarder", "Collect 300 coins in one run", "best", "coins", 300, 4],
	["treasury", "Royal Treasury", "Collect 10,000 coins in total", "total", "coins", 10000, 10],
	["frost", "Into the Frost", "Reach the Frozen Kingdom", "best", "world", 1, 3],
	["sands", "Lost in the Sands", "Reach the Forgotten Desert", "best", "world", 2, 5],
	["fire", "Through the Fire", "Reach the Inferno Temple", "best", "world", 3, 8],
	["deep", "Into the Deep", "Reach the Sunken Kingdom", "best", "world", 4, 12],
	["daredevil", "Daredevil", "Pull off 50 near misses", "total", "near", 50, 5],
	["escapist", "Escape Artist", "Outrun the collapsing temple 5 times", "total", "ev_temple", 5, 4],
	["outrun", "Rolling Thunder", "Escape the giant boulder 5 times", "total", "ev_chase", 5, 4],
	["zipper", "Zip Master", "Ride 5 zip-lines", "total", "ev_zip", 5, 4],
	["miner", "Mine Rider", "Survive 5 mine cart rides", "total", "ev_cart", 5, 4],
	["daily3", "Creature of Habit", "Complete 3 daily challenges", "total", "dc_count", 3, 6],
]

## kind, text pattern, low, high, step (target picked per day)
const DAILY := [
	["distance", "Run %s m in one run", 800, 2600, 100],
	["coins", "Collect %s coins in one run", 150, 450, 25],
	["events", "Clear %s set pieces in one run", 2, 4, 1],
	["near", "Pull off %s near misses in one run", 4, 12, 1],
	["world", "Reach world %s in one run", 2, 3, 1],
]
const DAILY_GEMS := 5
const DAILY_COINS := 250


static func earned() -> Array:
	return Profile.stats.get("ach", [])


static func _value(kind: String, key: String, run: Dictionary) -> int:
	var r := int(run.get(key, 0))
	if kind == "best":
		match key:
			"distance":
				return maxi(Profile.best_distance, r)
			"coins":
				return maxi(Profile.stat("best_coins"), r)
			"world":
				return maxi(Profile.stat("max_world"), r)
	return Profile.stat(key) + r


## Progress toward one achievement, 0..target.
static func progress_of(a: Array, run: Dictionary = {}) -> int:
	return mini(_value(str(a[3]), str(a[4]), run), int(a[5]))


## Award anything newly reached. run = this run's live values. Returns banner texts.
static func check(run: Dictionary) -> Array:
	var out: Array = []
	var got: Array = earned()
	for a in ACHIEVEMENTS:
		if got.has(a[0]):
			continue
		if _value(str(a[3]), str(a[4]), run) >= int(a[5]):
			got.append(a[0])
			Profile.add_gems(int(a[6]))
			out.append("ACHIEVEMENT: %s  +%d gems" % [a[1], a[6]])
	Profile.stats["ach"] = got
	var dc := daily()
	if Profile.stat("dc_done") != Profile.today() and int(run.get(str(dc.kind), 0)) >= int(dc.target):
		Profile.stats["dc_done"] = Profile.today()
		Profile.add_stat("dc_count", 1)
		Profile.add_gems(DAILY_GEMS)
		Profile.add_coins(DAILY_COINS)
		out.append("DAILY CHALLENGE DONE  +%d gems" % DAILY_GEMS)
	if not out.is_empty():
		Profile.save()
	return out


## Today's challenge: same for everyone on the same day.
static func daily() -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("templedash-daily-%d" % Profile.today())
	var d: Array = DAILY[rng.randi_range(0, DAILY.size() - 1)]
	var steps := (int(d[3]) - int(d[2])) / int(d[4])
	var target := int(d[2]) + rng.randi_range(0, steps) * int(d[4])
	var shown := str(target + 1) if str(d[0]) == "world" else MenuScreen._fmt(target)
	return {"kind": d[0], "target": target, "text": str(d[1]) % shown}


static func daily_done() -> bool:
	return Profile.stat("dc_done") == Profile.today()


## Fold a finished run's extra numbers into the lifetime stats.
static func end_run(run: Dictionary) -> void:
	Profile.stats["max_world"] = maxi(Profile.stat("max_world"), int(run.get("world", 0)))
	Profile.stats["run_world"] = int(run.get("world", 0))
	Profile.add_stat("near", int(run.get("near", 0)))
	for k in ["temple", "chase", "zip", "cart"]:
		Profile.add_stat("ev_" + k, int(run.get("ev_" + k, 0)))


## Worlds the player may start in: any they have reached.
static func start_world() -> int:
	return clampi(Profile.stat("start_world"), 0, Profile.stat("max_world"))


static func set_start_world(i: int) -> void:
	Profile.stats["start_world"] = clampi(i, 0, Profile.stat("max_world"))
	Profile.save()
