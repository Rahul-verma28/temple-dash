class_name Missions
extends RefCounted
## Missions: three active at a time. Finishing all three raises the mission level, which is the
## score multiplier (x1, x2, x3...) and pays a reward. State lives in Profile.missions.
##
## During a run, call begin_run() at the start, then add(kind, amount) as things happen.
## add() returns the missions it just completed so the HUD can celebrate them.

## kind, text ({n} = target), single run?, target for level L.
const POOL := [
	["coins", "Collect {n} coins in one run", true],
	["distance", "Run {n} m in one run", true],
	["jumps", "Jump {n} times in one run", true],
	["slides", "Slide {n} times in one run", true],
	["turns", "Take {n} corners in one run", true],
	["lanes", "Change lanes {n} times in one run", true],
	["score", "Score {n} in one run", true],
	["powerups", "Pick up {n} power-ups", false],
	["coins", "Collect {n} coins in total", false],
	["distance", "Run {n} m in total", false],
	["runs", "Play {n} runs", false],
	["gems", "Find {n} gems", false],
]

const MAX_LEVEL := 30

static var _run: Dictionary = {}     # this run's counts by kind


static func target_for(kind: String, single: bool, level: int) -> int:
	var l := level
	if single:
		match kind:
			"coins": return 50 + 25 * l
			"distance": return int(roundf((400 + 200 * l) / 50.0)) * 50
			"jumps": return 10 + 4 * l
			"slides": return 8 + 3 * l
			"turns": return 6 + 2 * l
			"lanes": return 20 + 8 * l
			"score": return int(roundf((4000 + 2500 * l) / 500.0)) * 500
	else:
		match kind:
			"powerups": return 2 + l / 2
			"coins": return 300 + 150 * l
			"distance": return 2000 + 1000 * l
			"runs": return 3 + l / 2
			"gems": return 1 + l / 3
	return 10


static func text(m: Dictionary) -> String:
	for p in POOL:
		if str(p[0]) == str(m.kind) and bool(p[2]) == bool(m.run):
			return str(p[1]).replace("{n}", MenuScreen._fmt(int(m.target)))
	return str(m.kind)


## Top up to three active missions, never two of the same kind.
static func refill() -> void:
	var used := {}
	for m in Profile.missions:
		used[str(m.kind)] = true
	if Profile.missions.size() >= 3:
		return
	var tries := 0
	while Profile.missions.size() < 3 and tries < 50:
		tries += 1
		var p: Array = POOL[randi() % POOL.size()]
		if used.has(str(p[0])):
			continue
		used[str(p[0])] = true
		Profile.missions.append({"kind": p[0], "run": p[2], "target": target_for(p[0], p[2], Profile.mission_level),
			"progress": 0, "done": false})
	Profile.save()


static func begin_run() -> void:
	_run = {}


## Record something that happened. Returns the missions completed by this event.
static func add(kind: String, amount: int = 1) -> Array:
	_run[kind] = int(_run.get(kind, 0)) + amount
	return _apply(kind, int(_run[kind]), amount)


## For values that are a running total within the run (distance, score): set, don't add.
static func set_run_value(kind: String, value: int) -> Array:
	var before := int(_run.get(kind, 0))
	if value <= before:
		return []
	_run[kind] = value
	return _apply(kind, value, value - before)


static func _apply(kind: String, run_value: int, amount: int) -> Array:
	var done_now: Array = []
	for m in Profile.missions:
		if bool(m.done) or str(m.kind) != kind:
			continue
		if bool(m.run):
			m.progress = maxi(int(m.progress), run_value)
		else:
			m.progress = int(m.progress) + amount
		if int(m.progress) >= int(m.target):
			m.progress = int(m.target)
			m.done = true
			done_now.append(m)
	return done_now


static func all_done() -> bool:
	for m in Profile.missions:
		if not bool(m.done):
			return false
	return Profile.missions.size() >= 3


static func multiplier() -> int:
	return Profile.mission_level


## If all three are done: level up, pay out and deal a new set. Returns the reward, or {}.
static func try_level_up() -> Dictionary:
	if not all_done():
		return {}
	var reward := {"coins": 200 + 100 * Profile.mission_level, "gems": 1 if Profile.mission_level % 3 == 0 else 0}
	Profile.mission_level = mini(MAX_LEVEL, Profile.mission_level + 1)
	Profile.coins += int(reward.coins)
	Profile.gems += int(reward.gems)
	Profile.missions.clear()
	refill()
	reward["level"] = Profile.mission_level
	return reward


## Single-run missions that were not finished go back to zero for the next run.
static func end_run() -> void:
	for m in Profile.missions:
		if bool(m.run) and not bool(m.done):
			m.progress = 0
	Profile.save()
