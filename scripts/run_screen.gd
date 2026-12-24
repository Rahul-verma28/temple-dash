class_name RunScreen
extends Node3D
## One run: world, input, turning, collisions, chaser, scoring, camera and game-over flow.

signal go_menu
signal go_restart

enum State { RUNNING, PAUSED, DEAD, OVER }

var autoplay := false
var tour_end := 0.0
var _frames_seen := 0
var _q_good := 0.0       # seconds of steady high fps (auto quality)
var _q_drops := 0       # auto quality drops this run
var _hitches := 0
var _big_hitches := 0
var _worst_ms := 0.0
var _last_frame_us := 0   # app-tour recording: the bot plays until this run time, then lets itself crash

var track: Track
var runner: Runner
var chaser: Chaser
var scenery: Scenery
var hud: Hud
var cam: Camera3D
var _cam_roll := 0.0

var state: State = State.RUNNING
var run_time := 0.0
var coins_run := 0
var boost_t := 0.0
var _pmax := {"boost": 5.0, "shield": 8.0, "magnet": 9.0, "saved": 3.0}
var _head_offer := false
var _head_shown := false
var _best_to_beat := 0
var _biome_offset := 0.0
var _bonus := 0                     # near-miss and perfect-turn points (before the multiplier)
var _last_action_t := -9.0
var _last_action := ""
var _growl_cd := 0.0
var magnet_t := 0.0
var shield_t := 0.0
var invincible_t := 0.0
var stumble_t := 0.0
var slow_t := 0.0
var revived := false
var death_cause := ""
var corners_taken := 0

var _banked := 0
var _shake := 0.0
var _event: Dictionary = {}          # set piece the runner is inside (M6)
var _event_key := ""
var _giant: Node3D = null            # boulder-chase boulder
var _giant_gap := 9.0
var _event_fx_t := 0.0
var _chase_cam := 0.0
var _zip_cam := 0.0                # camera pulls up and back during the boulder chase
var _land_dip := 0.0                 # M8: camera dips on a landing
var _fov_kick := 0.0                 # M8: FOV punch on speed tiers / set pieces
var _speed_tier := 0
var _streak := 0                     # coins taken without a long pause
var _streak_t := 0.0
var _run_secs := 120.0               # bot run length (--run-secs= for the soak test)
var _soak_min := -1
var _stat_tick := -1
var _hint_t := 0.0
var _q_up_done := false               # quality already raised for next run
var _power_test := ""                # testing: start the run with this power-up active
var _fx: PowerFx                     # power-up auras around the runner
var _run: Dictionary = {}            # M9: this run's numbers for achievements and the daily challenge
var _over_timer := 0.0
const SWIPE_PX := 38.0               # finger travel (viewport px, 720 wide) that fires a swipe
const SWIPE_RELEASE_PX := 22.0       # shorter flicks still count when the finger lifts
var _touching := false
var _last_swipe_dir := Vector2.ZERO
var gems_run := 0
var revives := 0                      # Save Me costs 1, 2, 4... gems
var _mult := 1
var _last_dist_int := -1
var _run_recorded := false
var _fps_frames := 0                 # frame-rate watchdog: frames and wall time in this window
var _fps_window := 0.0
var _tutorial := false                # first run: coach each move in slow motion
var _tut_kind := ""                   # move being coached right now ("" = none)
var _tut_target: Dictionary = {}      # the obstacle or gap being coached
var _tut_seen := {}                   # moves already learned this run
var _tut_corners := 0                 # corners_taken when the turn lesson started
const TUT_STEPS := ["root", "arch", "boulder", "gap", "turn"]
const TUT_TEXT := {
	"root": ["SWIPE UP", "Jump over the fallen tree", [Vector2.UP]],
	"gap": ["SWIPE UP", "Jump across the gap", [Vector2.UP]],
	"arch": ["SWIPE DOWN", "Slide under the stone gate", [Vector2.DOWN]],
	"boulder": ["SWIPE LEFT OR RIGHT", "Change lanes around the boulder", [Vector2.LEFT, Vector2.RIGHT]],
}
var _swiped := false
var _touch_start := Vector2.ZERO
var _t := 0.0
var _cam_yaw := 0.0
var _speed := Cfg.BASE_SPEED
var _crashed_corner := false
var _fell_hole: Dictionary = {}
var _shot_dir := ""
var _perf_tick := 0
var _shot_times: Array = [1.0, 3.5, 7.0, 12.0, 20.0, 30.0, 45.0]


func _ready() -> void:
	if autoplay:
		RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	for arg in OS.get_cmdline_user_args():
		if String(arg).begins_with("--shots="):
			_shot_dir = String(arg).substr(8)
		if String(arg).begins_with("--shot-every="):
			var step := float(String(arg).substr(13))
			_shot_times = []
			var t := step
			while t < 60.0:
				_shot_times.append(t)
				t += step
	scenery = Scenery.new()
	add_child(scenery)
	cam = Camera3D.new()
	cam.fov = 66.0
	cam.near = 0.2
	cam.far = 800.0
	add_child(cam)
	cam.current = true

	track = Track.new()
	track.power_bonus = _ability("power_bonus", 1.0)
	track.best_mark = float(Profile.best_distance)
	_best_to_beat = Profile.best_distance
	for arg in OS.get_cmdline_user_args():
		if String(arg).begins_with("--biome-offset="):
			_biome_offset = float(String(arg).substr(15))
		if String(arg).begins_with("--event="):
			track.debug_event = String(arg).substr(8)
			track._next_event = 90.0
		if String(arg).begins_with("--run-secs="):
			_run_secs = float(String(arg).substr(11))
		if String(arg) == "--box-test":
			track._next_box = 120.0
			track.box_test = true
		if String(arg).begins_with("--power-test="):
			_power_test = String(arg).substr(13)
		if String(arg).begins_with("--kinds="):
			track.debug_kinds = Array(String(arg).substr(8).split(","))
		if String(arg).begins_with("--best-test="):
			track.best_mark = float(String(arg).substr(12))
			_best_to_beat = int(track.best_mark)
	track.gem_bonus = _ability("gem_bonus", 1.0)
	_tutorial = not Profile.tutorial_done and not autoplay or "--tutorial" in OS.get_cmdline_user_args()
	if _tutorial:
		track.tutorial_queue = ["root", "arch", "boulder", "gap"]
	if not autoplay and not _tutorial and not Array(OS.get_cmdline_user_args()).any(func(x): return String(x).begins_with("--biome-offset=")):
		_biome_offset = Progress.start_world() * Worlds.LENGTH
	track.dist_offset = _biome_offset
	add_child(track)
	track.impact.connect(func(pos: Vector3, power: float):
		_shake = maxf(_shake, power)
		_dust(pos + Vector3.UP * 0.4, int(14 + power * 20)))
	runner = Runner.new()
	add_child(runner)
	_fx = PowerFx.new()
	runner.add_child(_fx)
	var char_id := Profile.selected
	for arg in OS.get_cmdline_user_args():
		if String(arg).begins_with("--char="):    # test hook: run as another outfit
			char_id = String(arg).substr(7)
	runner.setup(char_id)
	runner.set_seg(track.current(), 2.0, 0.0)
	track.ensure_ahead(runner.a)
	track.flush()
	if not ("--no-prewarm" in OS.get_cmdline_user_args()):
		track.prewarm(Vector3(0, 0, -6))
		_prewarm_effects()
	runner.place()
	chaser = Chaser.new()
	add_child(chaser)
	chaser.record(0.0, runner.global_position, runner.yaw)

	hud = Hud.new()
	add_child(hud)
	if "--no-hud" in OS.get_cmdline_user_args():
		hud.visible = false
	hud.pause_pressed.connect(_pause)
	hud.resume_pressed.connect(_resume)
	hud.restart_pressed.connect(func(): _leave(go_restart))
	hud.menu_pressed.connect(func(): _leave(go_menu))
	hud.revive_pressed.connect(_revive)
	hud.head_start_pressed.connect(_use_head_start)
	_cam_yaw = runner.yaw
	_update_camera(10.0)
	hud.update_run(0, 0, 0, "", 0.0)
	runner.landed.connect(func():
		_dust(runner.global_position, 10)
		_land_dip = 0.22)
	runner.jumped.connect(func():
		_mission_event("jumps")
		_mark_action("jump"))
	runner.slid.connect(func():
		_mission_event("slides")
		_mark_action("slide"))
	Missions.begin_run()
	_mult = Missions.multiplier()
	hud.set_multiplier(_mult)
	_mission_event("runs")
	_world_audio()


func _process(delta: float) -> void:
	var dt := minf(delta, 0.05)
	_t += dt
	if autoplay:
		_track_hitches()
	if _shot_dir != "" and _t > 3.0 and _t - dt <= 3.0 and "--banner-test" in OS.get_cmdline_user_args():
		hud.mission_banner("Collect 300 coins in total")
	if state == State.RUNNING:
		_run_frame(dt)
		_death_test()
	elif state == State.DEAD:
		runner.step(dt, 0.0)
		runner.place()
		if not runner.falling:
			chaser.pounce(dt)
		chaser.update(dt, runner.travelled, 6.0)
		_over_timer -= dt
		if _over_timer <= 0.0:
			_show_over()
	_animate_pickups(dt)
	_update_camera(dt)
	if autoplay and Time.get_ticks_msec() / 4000 != _perf_tick:
		_perf_tick = Time.get_ticks_msec() / 4000
		Track.perf_lines.append("PERF proc=%.1fms gpu=%.1fms cpu_render=%.1fms" % [Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
			RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid()),
			RenderingServer.viewport_get_measured_render_time_cpu(get_viewport().get_viewport_rid()) + RenderingServer.get_frame_setup_time_cpu()])
		Track.perf_lines.append("PERF t=%.0f run=%.1f fps=%d draw=%d prims=%d" % [_t, run_time, Engine.get_frames_per_second(),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	if _shot_dir != "" and not _shot_times.is_empty() and _t >= float(_shot_times[0]):
		var tt: float = _shot_times.pop_front()
		get_viewport().get_texture().get_image().save_png("%s/shot_%04.1f.png" % [_shot_dir, tt])


func _run_frame(dt: float) -> void:
	run_time += dt
	_watch_fps()
	if autoplay:
		_autoplay_think()
		if run_time >= _run_secs:
			_finish_autoplay()
			return
		if "--perf-stats" in OS.get_cmdline_user_args() and int(run_time / 10.0) != _stat_tick:
			_stat_tick = int(run_time / 10.0)
			print("STATS t=%d d=%d draws=%d objects=%d prims=%dk nodes=%d process=%.2fms fps=%d" % [
				int(run_time), int(runner.travelled), Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
				Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
				Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000,
				Performance.get_monitor(Performance.OBJECT_NODE_COUNT), Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
				Performance.get_monitor(Performance.TIME_FPS)])
		if _run_secs > 120.0 and int(run_time / 60.0) != _soak_min:
			_soak_min = int(run_time / 60.0)
			print("SOAK min=%d d=%d nodes=%d objects=%d orphans=%d mem=%.0fMB fps=%d draws=%d revives=%d" % [
				_soak_min, int(runner.travelled), Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
				Performance.get_monitor(Performance.OBJECT_COUNT), Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT),
				Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, Performance.get_monitor(Performance.TIME_FPS),
				Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), revives])
			var where := {}
			for n in [track, scenery, runner, hud, chaser]:
				where[n.get_class() + str(n.get_script().resource_path.get_file() if n.get_script() else "")] = _count_tree(n)
			var loose := 0
			for c in get_children():
				if not c in [track, scenery, runner, hud, chaser]:
					loose += _count_tree(c)
			where["run_screen_other"] = loose
			var seg_kids := 0
			for sg in track.segs:
				if sg.node != null and is_instance_valid(sg.node):
					seg_kids += sg.node.get_child_count()
			where["segs"] = track.segs.size()
			where["seg_children"] = seg_kids
			print("  WHERE ", where)
	if _shot_dir != "" and "--head-test" in OS.get_cmdline_user_args():
		if run_time < 0.1:
			Profile.head_starts = maxi(Profile.head_starts, 2)
		if _head_offer and run_time > 2.0:
			_use_head_start()
	if _head_offer and (run_time > 7.0 or state != State.RUNNING):
		_head_offer = false
		hud.hide_head_start()
	elif not _head_offer and run_time < 0.5 and run_time + dt >= 0.0 and Profile.head_starts > 0 \
			and (not autoplay or "--head-test" in OS.get_cmdline_user_args()) and not _tutorial and not _head_shown:
		_head_shown = true
		_head_offer = true
		hud.show_head_start(Profile.head_starts)
	var biome := scenery.set_distance(runner.travelled + _biome_offset)
	if biome != "":
		hud.toast(biome)
		_world_audio()
	if _best_to_beat > 30 and runner.travelled > _best_to_beat:
		_best_to_beat = 0
		hud.toast("NEW BEST DISTANCE!")
		Sfx.play("newbest")
		Profile.vibrate(70)
	# Speed grows with distance: gentle at first, levelling off towards MAX_SPEED.
	_speed = Cfg.BASE_SPEED + (Cfg.MAX_SPEED - Cfg.BASE_SPEED) * (1.0 - exp(-runner.travelled / Cfg.SPEED_DIST))
	var speed := _speed
	if boost_t > 0.0:
		boost_t -= dt
		speed *= Cfg.BOOST_MULT
	if slow_t > 0.0:
		slow_t -= dt
		speed *= 0.8
	magnet_t = maxf(0.0, magnet_t - dt)
	shield_t = maxf(0.0, shield_t - dt)
	invincible_t = maxf(0.0, invincible_t - dt)
	stumble_t = maxf(0.0, stumble_t - dt)
	if _power_test != "" and run_time > 2.0:
		_activate_power(_power_test)
		_power_test = ""
	_fx.set_levels(magnet_t, shield_t, boost_t, dt)

	speed *= _update_event(dt, speed)
	runner.step(dt, speed)
	_tutorial_tick()
	_handle_corner()
	if state != State.RUNNING:
		return
	track.ensure_ahead(runner.a)
	runner.place()
	chaser.record(runner.travelled, runner.global_position, runner.yaw)
	var near := run_time < Cfg.CHASE_INTRO or stumble_t > 0.0
	chaser.target_gap = Cfg.CHASE_NEAR if near else Cfg.CHASE_FAR
	chaser.update(dt, runner.travelled, speed)

	_check_hole()
	if state != State.RUNNING:
		return
	_check_obstacles()
	if state != State.RUNNING:
		return
	_check_pickups(dt)
	_check_near_miss()
	_feel(dt, speed)
	var di := int(runner.travelled)
	if di != _last_dist_int:
		_last_dist_int = di
		if di % 50 == 0:
			_progress_tick()
		_celebrate(Missions.set_run_value("distance", di))
		_celebrate(Missions.set_run_value("score", _score()))
	_update_hint()
	hud.update_run(int(runner.travelled), _score(), coins_run, _power_text(), _power_frac())


func _score() -> int:
	return (int(runner.travelled) * Cfg.DIST_SCORE + coins_run * Cfg.COIN_SCORE + _bonus) * _mult


## Feed a mission counter and celebrate anything it completes.
func _mission_event(kind: String, amount: int = 1) -> void:
	_celebrate(Missions.add(kind, amount))


func _celebrate(done: Array) -> void:
	for m in done:
		hud.mission_banner(Missions.text(m))
		Sfx.play("powerup")
		Profile.vibrate(60)


func _mark_action(kind: String) -> void:
	_last_action_t = run_time
	_last_action = kind


func _award(points: int, label: String) -> void:
	_bonus += points
	if label.contains("NEAR"):
		_run["near"] = int(_run.get("near", 0)) + 1
	hud.popup("+%d  %s!" % [points * _mult, label])
	Sfx.play("whoosh", randf_range(0.95, 1.1))
	Profile.vibrate(25)


## Obstacles cleared with a last-moment jump, slide or lane change.
func _check_near_miss() -> void:
	if _tutorial or autoplay and not ("--near-test" in OS.get_cmdline_user_args()):
		return
	var s := runner.seg
	for o in s.obstacles:
		var od: Dictionary = o
		if od.has("passed") or runner.a - Cfg.PLAYER_HALF_LENGTH < float(od.a1):
			continue
		od["passed"] = true
		if run_time - _last_action_t > 0.32 or invincible_t > 0.0 or boost_t > 0.0:
			continue
		var k := str(od.kind)
		var full := k == "root" or k == "arch" or k == "fire"
		var centre := (float(od.x0) + float(od.x1)) * 0.5
		var beside := (k == "boulder" or k == "blade") and _last_action == "lane" \
			and absf(centre - runner.x) < Cfg.LANE_WIDTH * 1.3
		if full or beside:
			_award(50, "NEAR MISS")


## Wind, music tempo, speed lines, tilt and the beast's growl.
func _feel(dt: float, speed: float) -> void:
	var frac := clampf((_speed - Cfg.BASE_SPEED) / (Cfg.MAX_SPEED - Cfg.BASE_SPEED), 0.0, 1.0)
	Sfx.wind(0.25 + frac * 0.5 + (0.3 if boost_t > 0.0 else 0.0))
	Sfx.music_pitch(1.0 + frac * 0.07)
	var tier := int(frac * 4.0 + 0.001)
	if tier > _speed_tier:
		_speed_tier = tier
		hud.toast("SPEED UP!")
		_fov_kick = 1.0
		Sfx.play("whoosh", 1.2)
	_streak_t -= dt
	if _streak_t <= 0.0:
		_streak = 0
	hud.set_speed_lines(boost_t > 0.0)
	if Profile.tilt_on and OS.has_feature("mobile"):
		var g := Input.get_gravity()
		if g == Vector3.ZERO:
			g = Input.get_accelerometer()
		var want := clampf(g.x / 3.0, -1.0, 1.0)
		want = signf(want) * maxf(0.0, absf(want) - 0.08) / 0.92
		runner.tilt = lerpf(runner.tilt, want, 1.0 - exp(-10.0 * dt))
	_growl_cd = maxf(0.0, _growl_cd - dt)
	if _growl_cd <= 0.0 and (stumble_t > 0.0 or (run_time > 0.6 and run_time < 1.0)):
		Sfx.play("growl", randf_range(0.9, 1.05))
		_growl_cd = 3.0


func _quiet() -> void:
	Sfx.wind(0.0)
	Sfx.music_pitch(1.0)
	hud.set_speed_lines(false)


func _use_head_start() -> void:
	if not _head_offer or Profile.head_starts <= 0 or state != State.RUNNING:
		return
	_head_offer = false
	hud.hide_head_start()
	Profile.head_starts -= 1
	Profile.save()
	boost_t = 9.0
	_pmax.boost = boost_t
	invincible_t = 10.5
	_pmax.saved = 1.5
	Sfx.play("power")
	hud.toast("HEAD START!")
	hud.flash(Color(1.0, 0.85, 0.4, 0.35))
	Profile.vibrate(80)


func _power_text() -> String:
	if boost_t > 0.0:
		return "BOOST"
	if shield_t > 0.0:
		return "SHIELD"
	if magnet_t > 0.0:
		return "MAGNET"
	if invincible_t > 0.0:
		return "SAVED"
	return ""


func _power_frac() -> float:
	if boost_t > 0.0:
		return boost_t / float(_pmax.boost)
	if shield_t > 0.0:
		return shield_t / float(_pmax.shield)
	if magnet_t > 0.0:
		return magnet_t / float(_pmax.magnet)
	if invincible_t > 0.0:
		return invincible_t / maxf(float(_pmax.saved), invincible_t)
	return 0.0


# ---------------------------------------------------------------- corners

func _handle_corner() -> void:
	var s := runner.seg
	if runner.queued_turn != 0 and runner.a >= s.length - 0.6:
		_do_turn(runner.queued_turn)
		return
	if runner.a > s.length + Cfg.PATH_HALF_WIDTH - Cfg.PLAYER_HALF_LENGTH:
		# Missed the corner: straight into the carved wall.
		if boost_t > 0.0 or invincible_t > 0.0 or shield_t > 0.0:
			_do_turn(s.end_turn if s.end_turn != 0 else 1)
			return
		_crashed_corner = true
		_die(false, "Missed the turn")


func _do_turn(turn: int) -> void:
	track.ensure_ahead(runner.a)
	var next := track.advance(turn)
	runner.turn_onto(next, turn)
	corners_taken += 1
	_mission_event("turns")
	Profile.vibrate(15)
	Sfx.play("turn")


func try_turn(dir: int) -> bool:
	var s := runner.seg
	if runner.queued_turn != 0 or not s.allows(dir):
		return false
	if runner.a < s.length - Cfg.TURN_WINDOW:
		return false
	runner.queued_turn = dir
	# Turning at the last moment earns a bonus.
	if s.length - runner.a < maxf(2.2, _speed * 0.25) and not _tutorial:
		_award(25, "PERFECT TURN")
	if runner.a >= s.length - 0.6:
		_do_turn(dir)
	return true


## First time the player meets each newer obstacle or set piece: a one-line coaching hint
## (shown once per profile, a couple of seconds before it arrives).
const FIRST_HINTS := {
	"spikes": "SPIKES RISE!  SWIPE UP TO JUMP",
	"dropstone": "WATCH THE SHADOW!  CHANGE LANE",
	"toppler": "PILLAR FALLING!  JUMP IT",
	"swing": "SWINGING LOG!  SWIPE DOWN TO SLIDE",
	"roller": "BOULDER INCOMING!  CHANGE LANE",
	"crumble": "PATH CRUMBLING!  STAY ON SOLID STONE",
	"bridge": "NARROW BRIDGE!  KEEP TO THE MIDDLE",
	"blade": "SPINNING BLADE!  CHANGE LANE OR JUMP",
	"fire": "FIRE JETS!  SWIPE DOWN TO SLIDE",
	"ev_temple": "THE ROOF IS FALLING!  DODGE THE BLOCKS",
	"ev_chase": "OUTRUN THE BOULDER!  DON'T STUMBLE",
	"ev_zip": "ZIP-LINE!  SWIPE LEFT/RIGHT FOR COINS",
	"ev_cart": "MINE CART!  SWIPE TO SWITCH RAILS, DOWN TO DUCK",
}


func _first_time_hints() -> void:
	_hint_t -= get_process_delta_time()
	if _tutorial or _hint_t > 0.0:
		return
	_hint_t = 0.2     # a few checks a second is plenty
	var seen: Array = Profile.stats.get("seen", [])
	var s := runner.seg
	var look := _speed * 2.2
	var key := ""
	for o in s.obstacles:
		var od: Dictionary = o
		var d := float(od.get("ba0", od.a0)) - runner.a
		if d > 0.0 and d < look and FIRST_HINTS.has(str(od.kind)) and not seen.has(str(od.kind)):
			key = str(od.kind)
			break
	if key == "":
		for e in s.events:
			var d2 := float(e.a0) - runner.a
			if d2 > -2.0 and d2 < look and not seen.has("ev_" + str(e.kind)):
				key = "ev_" + str(e.kind)
				break
	if key == "":
		return
	seen.append(key)
	Profile.stats["seen"] = seen
	hud.mission_banner(FIRST_HINTS[key])
	Sfx.play("click")


func _update_hint() -> void:
	_first_time_hints()
	if Profile.best_score > 3000 or corners_taken >= 3:
		hud.show_hint("")
		return
	var s := runner.seg
	var to_go := s.length - runner.a
	if runner.queued_turn == 0 and to_go < Cfg.TURN_WINDOW + 6.0 and to_go > 0.0:
		var txt := "SWIPE  <  OR  >" if s.end_turn == 0 else ("<  SWIPE LEFT" if s.end_turn < 0 else "SWIPE RIGHT  >")
		hud.show_hint(txt)
	else:
		hud.show_hint("")


## Drop a quality step (and remember it) if the frame rate stays low. The first seconds are
## skipped because shaders are still compiling then.
## Auto quality (Settings > Graphics > Auto): every 4 s window under 45 fps steps quality down;
## 20 s of steady 57+ fps tries one step up. After two drops in a session it stops trying to go up.
## The level it settles on is saved, so the next run starts there. A level picked by hand is kept.
func _watch_fps() -> void:
	if run_time < 6.0 or not Profile.quality_auto or Engine.time_scale < 0.99 or _shot_dir != "":
		_fps_frames = 0
		_fps_window = 0.0
		return
	_fps_frames += 1
	_fps_window += get_process_delta_time() / maxf(Engine.time_scale, 0.01)
	if _fps_window < 4.0:
		return
	var fps := _fps_frames / _fps_window
	_fps_frames = 0
	_fps_window = 0.0
	if fps < 45.0 and Profile.quality < 3:
		_q_drops += 1
		_q_good = 0.0
		_set_quality(Profile.quality + 1, fps)
	elif fps >= 57.0:
		_q_good += 4.0
		if _q_good >= 20.0 and Profile.quality > 0 and _q_drops < 2 and not _q_up_done:
			_q_good = 0.0
			_set_quality(Profile.quality - 1, fps)
	else:
		_q_good = 0.0


func _set_quality(level: int, fps: float) -> void:
	var up := level < Profile.quality
	Profile.quality = level
	Profile.save()
	if up:
		# Raising quality mid-run would stall while the GPU prepares the richer materials, so the
		# better setting is saved for the next run (applied behind the run-start pre-warm).
		_q_up_done = true
		print("QUALITY next run %d (fps %.0f)" % [level, fps])
		return
	scenery.apply_quality(level, true)
	print("QUALITY now %d (fps %.0f)" % [level, fps])


# ---------------------------------------------------------------- tutorial

func _tutorial_tick() -> void:
	if not _tutorial or state != State.RUNNING:
		return
	if _tut_kind == "":
		_tutorial_look_ahead()
		return
	# Waiting for the right move: slow right down, then freeze just before the obstacle.
	var d := _tut_distance()
	if _tutorial_satisfied():
		_tutorial_pass()
	elif d < 2.6:
		Engine.time_scale = 0.0
	else:
		Engine.time_scale = 0.12


func _tutorial_look_ahead() -> void:
	var s := runner.seg
	# How far ahead each lesson starts: jumps must be timed close in, or you land on the obstacle.
	var leads := {"root": 4.5, "gap": 4.5, "arch": 5.5, "boulder": 7.0}
	var lead := maxf(7.0, _speed * 0.6)
	for o in s.obstacles:
		var od: Dictionary = o
		if od.has("tut") and not _tut_seen.has(od.tut):
			var d := float(od.a0) - runner.a
			if d > 0.0 and d < float(leads.get(str(od.tut), 6.0)):
				if od.tut == "boulder" and (runner.x + Cfg.PLAYER_HALF_WIDTH < float(od.x0) or runner.x - Cfg.PLAYER_HALF_WIDTH > float(od.x1)):
					_tut_seen[od.tut] = true      # already in a clear lane
					continue
				_tutorial_start(str(od.tut), od)
				return
	for h in s.holes:
		var hd: Dictionary = h
		if hd.has("tut") and not _tut_seen.has("gap"):
			var d2 := float(hd.a0) - runner.a
			if d2 > 0.0 and d2 < float(leads.gap):
				_tutorial_start("gap", hd)
				return
	if not _tut_seen.has("turn") and runner.queued_turn == 0 and s.length - runner.a < lead + 3.0:
		_tutorial_start("turn", {})


func _tutorial_start(kind: String, target: Dictionary) -> void:
	_tut_kind = kind
	_tut_target = target
	_tut_corners = corners_taken
	if kind == "turn":
		var s := runner.seg
		if s.end_turn == 0:
			hud.show_tutorial("SWIPE LEFT OR RIGHT", "Pick a path at the fork", [Vector2.LEFT, Vector2.RIGHT])
		elif s.end_turn < 0:
			hud.show_tutorial("SWIPE LEFT", "Turn the corner", [Vector2.LEFT])
		else:
			hud.show_tutorial("SWIPE RIGHT", "Turn the corner", [Vector2.RIGHT])
	else:
		var t: Array = TUT_TEXT[kind]
		hud.show_tutorial(t[0], t[1], t[2])
	Engine.time_scale = 0.12


func _tut_distance() -> float:
	if _tut_kind == "turn":
		return runner.seg.length - runner.a - 1.0
	if _tut_target.has("a0"):
		return float(_tut_target.a0) - runner.a
	return 99.0


func _tutorial_satisfied() -> bool:
	match _tut_kind:
		"root", "gap":
			return not runner.grounded
		"arch":
			return runner.is_sliding()
		"boulder":
			return runner.lane != 0
		"turn":
			return runner.queued_turn != 0 or corners_taken > _tut_corners
	return true


func _tutorial_pass() -> void:
	_tut_seen[_tut_kind] = true
	_tut_kind = ""
	_tut_target = {}
	Engine.time_scale = 1.0
	hud.hide_tutorial()
	Sfx.play("power")
	var done := true
	for k in TUT_STEPS:
		if not _tut_seen.has(k):
			done = false
	if done:
		_tutorial_finish()
	else:
		hud.toast("NICE!")


func _tutorial_finish() -> void:
	_tutorial = false
	Profile.tutorial_done = true
	Profile.save()
	hud.toast("YOU'RE READY!")


## While coaching, only the move being taught is accepted, so a stray swipe can't kill you.
func _tutorial_allows(dir: Vector2) -> bool:
	if _tut_kind == "":
		return true
	match _tut_kind:
		"root", "gap":
			return dir == Vector2.UP
		"arch":
			return dir == Vector2.DOWN
		"boulder":
			return dir.x != 0.0
		"turn":
			return dir.x != 0.0 and runner.seg.allows(int(dir.x))
	return true


# ---------------------------------------------------------------- collisions

func _check_hole() -> void:
	if not runner.grounded or runner.y > 0.01:
		return
	var s := runner.seg
	if not s.is_hole(runner.a, runner.x):
		return
	if invincible_t > 0.0 or boost_t > 0.0:
		runner.vy = Cfg.JUMP_VELOCITY * 0.8
		runner.grounded = false
		return
	for h in s.holes:
		var hd: Dictionary = h
		if runner.a > float(hd.a0) and runner.a < float(hd.a1):
			_fell_hole = hd
	_die(true, "Fell into the chasm")


func _check_obstacles() -> void:
	var s := runner.seg
	var pa := runner.a
	var px := runner.x
	var py := runner.y
	var ph := runner.height
	for o in s.obstacles.duplicate():
		var od: Dictionary = o
		if pa + Cfg.PLAYER_HALF_LENGTH < float(od.a0) or pa - Cfg.PLAYER_HALF_LENGTH > float(od.a1):
			continue
		if px + Cfg.PLAYER_HALF_WIDTH < float(od.x0) or px - Cfg.PLAYER_HALF_WIDTH > float(od.x1):
			continue
		if py + ph < float(od.y0) or py > float(od.y1):
			continue
		if invincible_t > 0.0:
			continue
		if boost_t > 0.0 or shield_t > 0.0:
			_dust((od.node as Node3D).global_position + Vector3.UP, 26, Color(0.75, 0.68, 0.58))
			track.remove_obstacle(s, od)
			Sfx.play("smash")
			_shake = 0.3
			_hit_stop(0.06)
			Profile.vibrate(40)
			if boost_t <= 0.0:
				shield_t = 0.0
				_fx.shield_hit()
			continue
		var centre := (float(od.x0) + float(od.x1)) * 0.5
		if str(od.kind) == "boulder" and absf(px - centre) > 0.75:
			# Clipped the side of a boulder while changing lanes: stumble back.
			runner.lane = clampi(int(roundf(centre / Cfg.LANE_WIDTH)) + (1 if px > centre else -1), -1, 1)
			_stumble()
			return
		var cause := "Crashed into a boulder"
		if str(od.kind) == "root":
			cause = "Tripped on a root"
		elif str(od.kind) == "arch":
			cause = "Hit the stone gate"
		elif str(od.kind) == "fire":
			cause = "Burned by the fire jets"
		elif str(od.kind) == "blade":
			cause = "Sliced by a spinning blade"
		else:
			cause = {"spikes": "Caught on the spike trap", "dropstone": "Crushed by a falling stone",
				"toppler": "Tripped on a fallen pillar", "swing": "Hit by the swinging log",
				"roller": "Flattened by a rolling boulder"}.get(str(od.kind), cause)
		_die(false, cause)
		return


func _stumble() -> void:
	if stumble_t > 0.0:
		_die(false, "Caught by the beast")
		return
	stumble_t = Cfg.STUMBLE_TIME
	runner.stumble()
	slow_t = 0.5
	_shake = 0.4
	chaser.target_gap = Cfg.CHASE_NEAR
	Sfx.play("stumble")
	hud.flash(Color(1.0, 0.3, 0.2, 0.35))


func _check_pickups(dt: float) -> void:
	var s := runner.seg
	var pa := runner.a
	var px := runner.x
	var y_lo := runner.y - 0.4
	var y_hi := runner.y + runner.height + 0.3
	for c in s.coins:
		var cd: Dictionary = c
		if bool(cd.taken):
			continue
		if magnet_t > 0.0:
			_magnet_pull(s, cd, pa, px, dt)
		if absf(float(cd.a) - pa) < 1.1 and absf(float(cd.x) - px) < 1.1 and float(cd.y) > y_lo and float(cd.y) < y_hi:
			_take_coin(s, cd)
	for p in s.powerups:
		var pd: Dictionary = p
		if bool(pd.taken):
			continue
		if absf(float(pd.a) - pa) < 1.4 and absf(float(pd.x) - px) < 1.4 and float(pd.y) > y_lo and float(pd.y) < y_hi + 0.3:
			_take_powerup(pd)


func _magnet_pull(s: Seg, cd: Dictionary, pa: float, px: float, dt: float) -> void:
	var da := float(cd.a) - pa
	if da < -1.0 or da > 14.0:
		return
	var k := minf(1.0, dt * 8.0)
	cd.a = float(cd.a) - da * k
	cd.x = float(cd.x) + (px - float(cd.x)) * k
	cd.y = float(cd.y) + (runner.y + 1.0 - float(cd.y)) * k
	track.coin_set(s, cd, _t * 4.0)


func _take_coin(s: Seg, cd: Dictionary) -> void:
	cd.taken = true
	track.coin_hide(s, cd)
	# Coin Value upgrade: each level adds a 10% chance the coin counts double.
	var worth := 2 if randf() < 0.1 * int(Profile.upgrades.get("coin_value", 0)) + _ability("coin_luck", 0.0) else 1
	coins_run += worth
	_mission_event("coins", worth)
	Sfx.coin()
	_sparkle(track.coin_global(s, cd))
	_streak += 1
	_streak_t = 1.2
	if _streak % 25 == 0:
		_bonus += _streak * 2
		hud.popup("COIN STREAK x%d  +%d" % [_streak, _streak * 2 * _mult])
		Profile.vibrate(25)


func _take_powerup(pd: Dictionary) -> void:
	pd.taken = true
	(pd.node as Node3D).queue_free()
	if str(pd.kind) == "gem":
		gems_run += 1
		Profile.gems += 1
		hud.set_gems(gems_run)
		_mission_event("gems")
		Sfx.play("purchase")
		Profile.vibrate(40)
		_sparkle((pd.node as Node3D).global_position)
		_fx.burst("gem")
		return
	if str(pd.kind) == "box":
		_open_box()
		return
	_mission_event("powerups")
	_activate_power(str(pd.kind))


func _activate_power(kind: String) -> void:
	_fx.burst(kind)
	match kind:
		"magnet":
			magnet_t = Profile.power_time("magnet") * _ability("magnet_mult", 1.0)
			_pmax.magnet = magnet_t
		"boost":
			boost_t = Profile.power_time("boost") * _ability("boost_mult", 1.0)
			_pmax.boost = boost_t
		_:
			shield_t = Profile.power_time("shield") * _ability("shield_mult", 1.0)
			_pmax.shield = shield_t
	Sfx.play("power")
	hud.flash(Color(1.0, 0.9, 0.5, 0.3))


func _animate_pickups(dt: float) -> void:
	if runner.seg == null:
		return
	if state == State.RUNNING:
		track.update_moving(runner.seg, runner.a, _speed, dt)
		var nx := track.next_seg()
		if nx != null:
			track.update_moving(nx, runner.a - runner.seg.length, _speed, dt)
	for i in range(track.cur, mini(track.cur + 3, track.segs.size())):
		var s: Seg = track.segs[i]
		# Spin every coin in step (one shared angle); taken ones stay hidden.
		var ang := _t * 4.0
		for c in s.coins:
			var cd: Dictionary = c
			if not bool(cd.taken):
				track.coin_set(s, cd, ang)
		for p in s.powerups:
			var pd: Dictionary = p
			if not bool(pd.taken):
				var sp: Node3D = pd.spin
				sp.rotation.y += dt * 2.0
				sp.position.y = sin(_t * 3.0 + float(pd.a)) * 0.15
		for o in s.obstacles:
			var od: Dictionary = o
			if od.has("spin"):
				(od.spin as Node3D).rotation.x -= dt * 13.0
			elif od.has("jet"):
				var j: Node3D = od.jet
				for k in j.get_child_count():
					var f := j.get_child(k) as Node3D
					var w := 0.88 + 0.16 * sin(_t * 23.0 + k * 1.7) + 0.08 * sin(_t * 41.0 + k)
					f.scale = Vector3(w, 0.94 + 0.06 * sin(_t * 17.0 + k), w)


# ---------------------------------------------------------------- flow

func _die(fall: bool, cause: String) -> void:
	if state != State.RUNNING:
		return
	state = State.DEAD
	death_cause = cause
	_fx.set_levels(0.0, 0.0, 0.0, 0.0)
	runner.die(fall, "trip" if cause in ["Tripped on a root", "Caught by the beast", "Tripped on a fallen pillar", "Caught on the spike trap"] else "death")
	_quiet()
	Profile.vibrate(160)
	if cause == "Caught by the beast":
		Sfx.play("growl")
	Sfx.play("crash" if not fall else "hit")
	hud.show_cause(cause)
	hud.hide_tutorial()
	_tut_kind = ""
	# Clear pickups right around the runner so nothing hides the crash.
	if runner.seg != null:
		for c in runner.seg.coins:
			if absf(float(c.a) - runner.a) < 5.0 and not bool(c.taken):
				c.taken = true
				track.coin_hide(runner.seg, c)
	if not fall:
		hud.flash(Color(1, 0.35, 0.25, 0.55))
		_dust(runner.global_position + Vector3.UP * 0.8, 18)
		# Brief slow motion so the crash reads clearly.
		Engine.time_scale = 0.3
		get_tree().create_timer(0.75, true, false, true).timeout.connect(func(): Engine.time_scale = 1.0)
	Sfx.stop_music(1.0)
	_shake = 0.7 if not fall else 0.2
	_over_timer = 1.5 if fall else (1.9 if cause == "Caught by the beast" else 1.4)


## Saves coins collected since the last bank, and the best score.
func _bank() -> void:
	Profile.add_coins(coins_run - _banked)
	_banked = coins_run
	Profile.record_best(_score())


func _exit_tree() -> void:
	Engine.time_scale = 1.0
	_quiet()


func _revive_cost() -> int:
	return 1 << revives


## Character ability value (see Characters.all()), or the default.
func _ability(key: String, default: float) -> float:
	var d := Characters.get_def(Profile.selected)
	var ab: Dictionary = d.get("ability", {})
	return float(ab.get(key, default))


func _leave(target: Signal) -> void:
	_bank()
	if not _run_recorded:
		_run_recorded = true
		_run["runs"] = 1
		_progress_tick()
		Progress.end_run(_run)
		Profile.record_run(_score(), int(runner.travelled), coins_run, death_cause if death_cause != "" else "Quit")
		Missions.end_run()
	target.emit()


func _show_over() -> void:
	state = State.OVER
	Engine.time_scale = 1.0
	_bank()
	var over_shot: bool = autoplay and "--over-shot" in OS.get_cmdline_user_args() and _shot_dir != ""
	if tour_end > 0.0:
		if run_time < tour_end:
			_revive()
			return
		over_shot = true
		get_tree().create_timer(6.0).timeout.connect(get_tree().quit)
	if autoplay and not over_shot:
		if not revived or _run_secs > 120.0:
			print("AUTOPLAY_DEATH cause=%s distance=%d -> reviving" % [death_cause, int(runner.travelled)])
			_revive()
			return
		_finish_autoplay()
		return
	var new_best := _score() >= Profile.best_score and _score() > 0
	Sfx.play("newbest" if new_best else "gameover")
	var cost := _revive_cost()
	var can_revive := Profile.gems >= cost
	var finished: Array = Profile.missions.duplicate(true)
	var reward := Missions.try_level_up()
	reward["finished"] = finished
	if reward.has("level"):
		Profile.save()
		Sfx.play("powerup")
	hud.show_over(_score(), Profile.best_score, int(runner.travelled), coins_run, death_cause,
		can_revive, cost)
	hud.set_over_missions(reward)
	if over_shot:
		await get_tree().create_timer(1.6).timeout
		get_viewport().get_texture().get_image().save_png("%s/over.png" % _shot_dir)
		get_tree().quit()


func _revive() -> void:
	if state != State.OVER:
		return
	if not autoplay and not Profile.spend_gems(_revive_cost()):
		return
	revives += 1
	_end_event()
	revived = true
	var s := runner.seg
	runner.revive()
	if _crashed_corner:
		var turn := s.end_turn if s.end_turn != 0 else 1
		track.ensure_ahead(runner.a)
		var next := track.advance(turn)
		runner.set_seg(next, Cfg.PATH_HALF_WIDTH + 1.5, 0.0)
		runner.lane = 0
	elif not _fell_hole.is_empty():
		runner.a = float(_fell_hole.a1) + 1.0
		var safe := 0
		for lane in [0, -1, 1]:
			if not runner.seg.is_hole(runner.a + 1.0, float(lane) * Cfg.LANE_WIDTH):
				safe = lane
				break
		runner.lane = safe
		runner.x = float(safe) * Cfg.LANE_WIDTH
	# Revived inside a set piece: carry on just past it rather than replaying it.
	for e in runner.seg.events:
		if runner.a >= float(e.a0) - 4.0 and runner.a <= float(e.a1):
			runner.a = minf(float(e.a1) + 2.0, runner.seg.length - Cfg.CORNER_CLEAR)
			runner.y = 0.0
			runner.vy = 0.0
			runner.grounded = true
	track.flush()
	track.clear_area(runner.seg, runner.a - 2.0, runner.a + 30.0)
	_crashed_corner = false
	_fell_hole = {}
	stumble_t = 0.0
	chaser.gap = Cfg.CHASE_FAR
	chaser.target_gap = Cfg.CHASE_FAR
	chaser.reset_trail()
	chaser.resume_run()
	runner.place()
	chaser.record(runner.travelled, runner.global_position, runner.yaw)
	invincible_t = Cfg.REVIVE_INVINCIBLE
	_pmax.saved = invincible_t
	state = State.RUNNING
	hud.hide_over()
	_world_audio()


func _pause() -> void:
	if state != State.RUNNING:
		return
	state = State.PAUSED
	hud.show_pause(true)
	_quiet()


func _resume() -> void:
	if state != State.PAUSED:
		return
	state = State.RUNNING
	hud.show_pause(false)


func _notification(what: int) -> void:
	if (what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED) and not autoplay:
		_pause()


## Bot runs: count frames that took longer than the 60 fps budget (wall-clock time between frames).
func _track_hitches() -> void:
	var now := Time.get_ticks_usec()
	var ms := (now - _last_frame_us) / 1000.0
	_last_frame_us = now
	if run_time < 1.0 or state != State.RUNNING:
		return
	_frames_seen += 1
	_worst_ms = maxf(_worst_ms, ms)
	if ms > 18.0:
		_hitches += 1
	if ms > 33.3:
		_big_hitches += 1
	if ms > 18.0 and "--perf-log" in OS.get_cmdline_user_args():
		Track.perf_lines.append("HITCH t=%.2f %.1fms d=%.0f" % [run_time, ms, runner.travelled])


func hitch_report() -> String:
	return "frames=%d over16.7ms=%d over33ms=%d worst=%.1fms" % [_frames_seen, _hitches, _big_hitches, _worst_ms]


func _finish_autoplay() -> void:
	if "--dump-track" in OS.get_cmdline_user_args():
		var live := {}
		for sg in track.segs:
			if sg.node != null:
				live[sg.node] = true
		for c in track.get_children():
			var sizes: Array = []
			for k in c.get_children():
				sizes.append([_count_tree(k), k.get_class(), k.get_child_count(), k.name])
			sizes.sort_custom(func(x, y): return x[0] > y[0])
			print("TRACKCHILD %s live=%s nodes=%d direct=%d biggest=%s" % [c.name, str(live.has(c)), _count_tree(c),
				c.get_child_count(), str(sizes.slice(0, 5))])
	for line in Track.perf_lines:
		print(line)
	print("HITCHES " + hitch_report())
	print("AUTOPLAY_RESULT distance=%d score=%d coins=%d time=%.1f corners=%d revived=%s cause=%s" % [
		int(runner.travelled), _score(), coins_run, run_time, corners_taken, str(revived), death_cause])
	get_tree().quit()


# ---------------------------------------------------------------- input

func _unhandled_input(event: InputEvent) -> void:
	if state == State.PAUSED:
		var pk := event as InputEventKey
		if pk != null and pk.pressed and (pk.keycode == KEY_ESCAPE or pk.keycode == KEY_P):
			_resume()
		return
	if state != State.RUNNING:
		return
	var touch := event as InputEventScreenTouch
	if touch != null:
		if touch.pressed:
			_touching = true
			_swiped = false
			_last_swipe_dir = Vector2.ZERO
			_touch_start = touch.position
		else:
			if _touching and not _swiped:
				var d := touch.position - _touch_start
				if d.length() > SWIPE_RELEASE_PX:
					_handle_swipe(d)
			_touching = false
		return
	var drag := event as InputEventScreenDrag
	if drag != null:
		# Fire as soon as the finger has moved far enough: feels much snappier than waiting for release.
		# After one swipe fires, the same finger can chain another in a different direction
		# (e.g. right then up) without lifting.
		if _touching:
			var d2 := drag.position - _touch_start
			if d2.length() > SWIPE_PX:
				var dir := _swipe_dir(d2)
				if dir != _last_swipe_dir:
					_swiped = true
					_last_swipe_dir = dir
					_handle_swipe(d2)
				_touch_start = drag.position
		return
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo:
		match key.keycode:
			KEY_LEFT, KEY_A:
				_handle_swipe(Vector2(-1, 0))
			KEY_RIGHT, KEY_D:
				_handle_swipe(Vector2(1, 0))
			KEY_UP, KEY_W, KEY_SPACE:
				_handle_swipe(Vector2(0, -1))
			KEY_DOWN, KEY_S:
				_handle_swipe(Vector2(0, 1))
			KEY_ESCAPE, KEY_P:
				_pause()


## Swipe direction snapped to the four axes.
func _swipe_dir(d: Vector2) -> Vector2:
	if absf(d.x) > absf(d.y):
		return Vector2(signf(d.x), 0)
	return Vector2(0, signf(d.y))


func _handle_swipe(d: Vector2) -> void:
	var dir := _swipe_dir(d)
	if not _tutorial_allows(dir):
		return
	if dir.x != 0.0:
		_horizontal(int(dir.x))
	elif dir.y < 0.0:
		runner.jump()
	else:
		runner.slide()


## Left/right: take the corner if one is coming up that way, otherwise change lane.
func _horizontal(dir: int) -> void:
	if try_turn(dir):
		return
	if runner.change_lane(dir):
		_mission_event("lanes")
		_mark_action("lane")


# ---------------------------------------------------------------- camera

func _update_camera(dt: float) -> void:
	var target_yaw := -float(runner.seg.heading) * PI * 0.5
	_cam_yaw = lerp_angle(_cam_yaw, target_yaw, 1.0 - exp(-9.0 * dt))
	var fwd := Basis(Vector3.UP, _cam_yaw) * Vector3(0, 0, -1)
	var ground := runner.seg.point(runner.a, runner.x * 0.65, 0.0)
	var focus_y := runner.y * 0.35
	if state == State.DEAD and runner.falling:
		cam.look_at(runner.global_position + Vector3.UP * 0.8, Vector3.UP)
		return
	var fast := clampf((_speed - Cfg.BASE_SPEED) / (Cfg.MAX_SPEED - Cfg.BASE_SPEED), 0.0, 1.0)
	_fov_kick = maxf(0.0, _fov_kick - dt * 6.0)
	_land_dip = maxf(0.0, _land_dip - dt * 1.1)
	var fov_target := 64.0 + fast * 6.0 + (7.0 if boost_t > 0.0 else 0.0) + (4.0 if runner.cart != null else 0.0)
	cam.fov = lerpf(cam.fov, fov_target, 1.0 - exp(-3.0 * dt)) + _fov_kick * dt * 20.0
	# Further back and a touch lower as speed builds, so more of the path ahead is visible.
	var chase := not _event.is_empty() and str(_event.kind) == "chase"
	_chase_cam = lerpf(_chase_cam, 1.0 if chase else 0.0, 1.0 - exp(-3.0 * dt))
	_zip_cam = lerpf(_zip_cam, 1.0 if runner.hang_y >= 0.0 else 0.0, 1.0 - exp(-4.0 * dt))
	var back := 5.4 + fast * 0.9 + _zip_cam * 1.5 + _chase_cam * 1.6
	# Zip-line: drop below the rope. Boulder chase: rise high so the boulder shows under the runner.
	var desired := ground - fwd * back + Vector3.UP * (3.5 - fast * 0.25 + focus_y - _zip_cam * 2.2
		+ _chase_cam * 4.5 - _land_dip * sin(_land_dip / 0.22 * PI))
	if state != State.RUNNING and state != State.PAUSED:
		# Crash: push in on the runner and look at them.
		desired = ground - fwd * 3.4 + Vector3.UP * 2.2
		cam.global_position = cam.global_position.lerp(desired, 1.0 - exp(-4.0 * dt))
		cam.look_at(runner.global_position + Vector3.UP * 0.7, Vector3.UP)
		scenery.follow(cam.global_position)
		return
	cam.global_position = cam.global_position.lerp(desired, 1.0 - exp(-10.0 * dt))
	if _shake > 0.0:
		_shake = maxf(0.0, _shake - dt * 2.0)
		cam.global_position += Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * _shake * 0.3
	cam.look_at(ground + fwd * (9.0 - _chase_cam * 5.0) + Vector3.UP * (0.9 + focus_y + _zip_cam * 0.6), Vector3.UP)
	# Roll a touch into each sidestep, like a camera operator running alongside.
	_cam_roll = lerpf(_cam_roll, clampf(-runner.side_velocity() * 0.006, -0.05, 0.05), 1.0 - exp(-8.0 * dt))
	cam.rotate_object_local(Vector3(0, 0, 1), _cam_roll)
	scenery.follow(cam.global_position)


# ---------------------------------------------------------------- effects

## One-shot burst of gold sparks where a coin was taken.
var _dust_pool: Array[CPUParticles3D] = []
var _spark_pool: Array[CPUParticles3D] = []
var _pool_i := {}


## Next emitter from a small ring pool (created on first use, then reused forever).
func _pooled(pool: Array[CPUParticles3D], size: int, key: int) -> CPUParticles3D:
	var i: int = _pool_i.get(key, 0)
	_pool_i[key] = (i + 1) % size
	if i < pool.size():
		return pool[i]
	var p := CPUParticles3D.new()
	add_child(p)
	pool.append(p)
	return p


func _sparkle(pos: Vector3) -> void:
	var p := _pooled(_spark_pool, 10, 1)
	if p.has_meta("ready"):
		p.global_position = pos
		p.restart()
		return
	p.set_meta("ready", true)
	p.one_shot = true
	p.emitting = false
	p.amount = 6
	p.lifetime = 0.28
	p.explosiveness = 1.0
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = 1.5
	p.initial_velocity_max = 3.5
	p.gravity = Vector3(0, -3, 0)
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.0
	var curve := Curve.new()
	curve.add_point(Vector2(0, 1))
	curve.add_point(Vector2(1, 0))
	p.scale_amount_curve = curve
	p.mesh = _spark_mesh()
	p.global_position = pos
	p.emitting = true


var _spark: Mesh
func _spark_mesh() -> Mesh:
	if _spark == null:
		var q := QuadMesh.new()
		q.size = Vector2(0.12, 0.12)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		m.albedo_color = Color(1.0, 0.85, 0.35)
		m.emission_enabled = true
		m.emission = Color(1.0, 0.75, 0.2)
		m.emission_energy_multiplier = 3.0
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		var grad := Gradient.new()
		grad.set_color(0, Color(1, 1, 1, 1))
		grad.set_color(1, Color(1, 1, 1, 0))
		var gt := GradientTexture2D.new()
		gt.gradient = grad
		gt.fill = GradientTexture2D.FILL_RADIAL
		gt.fill_from = Vector2(0.5, 0.5)
		gt.fill_to = Vector2(1.0, 0.5)
		gt.width = 32
		gt.height = 32
		m.albedo_texture = gt
		q.material = m
		_spark = q
	return _spark


var _dust_mesh: Mesh
## Puff of dust (landing, smashing an obstacle, crashing).
func _dust(pos: Vector3, amount: int, color: Color = Color(0.82, 0.74, 0.62)) -> void:
	if _dust_mesh == null:
		var q := QuadMesh.new()
		q.size = Vector2(0.7, 0.7)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.vertex_color_use_as_albedo = true
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		var grad := Gradient.new()
		grad.set_color(0, Color(1, 1, 1, 0.55))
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
		_dust_mesh = q
	# Pooled: the same few emitters are reused instead of a new node per landing or crash.
	var p := _pooled(_dust_pool, 6, 0)
	if p.has_meta("ready"):
		if p.amount != amount:
			p.amount = amount
		(p.color_ramp as Gradient).set_color(0, color)
		(p.color_ramp as Gradient).set_color(1, Color(color.r, color.g, color.b, 0.0))
		p.global_position = pos
		p.restart()
		return
	p.set_meta("ready", true)
	p.one_shot = true
	p.emitting = false
	p.amount = amount
	p.lifetime = 0.7
	p.explosiveness = 0.95
	p.direction = Vector3.UP
	p.spread = 80.0
	p.initial_velocity_min = 0.8
	p.initial_velocity_max = 2.2
	p.gravity = Vector3(0, 0.6, 0)
	p.damping_min = 2.0
	p.damping_max = 3.0
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.4
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.5))
	curve.add_point(Vector2(1, 1.6))
	p.scale_amount_curve = curve
	var cr := Gradient.new()
	cr.set_color(0, color)
	cr.set_color(1, Color(color.r, color.g, color.b, 0.0))
	p.color_ramp = cr
	p.mesh = _dust_mesh
	p.global_position = pos
	p.emitting = true


# ---------------------------------------------------------------- autoplay bot (for testing)

## Test hook: --death-test=trip|hit|fall|beast|stumble forces that outcome 4 s into the run.
var _dt_done := 0
func _death_test() -> void:
	if not autoplay or run_time < 4.0:
		return
	for arg in OS.get_cmdline_user_args():
		if String(arg).begins_with("--die-every="):
			var every := float(String(arg).substr(12))
			if int(run_time / every) > _dt_done:
				_dt_done = int(run_time / every)
				_die(false, "Tripped on a root")
			return
	var kind := ""
	for arg in OS.get_cmdline_user_args():
		if String(arg).begins_with("--death-test="):
			kind = String(arg).substr(13)
	if kind == "" or _dt_done >= 2 or (kind != "beast" and _dt_done >= 1):
		return
	if kind == "beast" and _dt_done == 1 and run_time < 4.6:
		return
	_dt_done += 1
	match kind:
		"trip": _die(false, "Tripped on a root")
		"hit": _die(false, "Hit the stone gate")
		"fall": _die(true, "Fell into the chasm")
		"beast", "stumble": _stumble()

func _autoplay_think() -> void:
	if "--over-shot" in OS.get_cmdline_user_args() and run_time > 9.0:
		return
	if tour_end > 0.0 and run_time > tour_end:
		return
	var s := runner.seg
	var pa := runner.a
	var look := 8.0 + _speed * 0.7
	# Corners.
	if runner.queued_turn == 0 and pa > s.length - 9.0:
		var dir := s.end_turn if s.end_turn != 0 else (1 if randf() < 0.5 else -1)
		try_turn(dir)
	# Pick the safest lane over the next stretch.
	var danger := {-1: 999.0, 0: 999.0, 1: 999.0}
	for lane in [-1, 0, 1]:
		var lx := float(lane) * Cfg.LANE_WIDTH
		for o in s.obstacles:
			var od: Dictionary = o
			if str(od.kind) != "boulder" and str(od.kind) != "blade" and str(od.get("bot", "")) != "lane":
				continue
			var d := float(od.get("ba0", od.a0)) - pa
			var d_end := float(od.get("ba1", od.a1)) - pa
			if d_end > -1.5 and d < look and lx + 0.6 > float(od.x0) and lx - 0.6 < float(od.x1):
				danger[lane] = minf(float(danger[lane]), d)
		var k := 0.0
		while k < look:
			if s.is_hole(pa + k, lx) and _side_hole(s, pa + k):
				danger[lane] = minf(float(danger[lane]), k)
				break
			k += 0.7
	var cur := runner.lane
	if float(danger[cur]) < look:
		var best := cur
		for lane in [0, -1, 1]:
			if float(danger[lane]) > float(danger[best]) + 0.5 and absi(lane - cur) <= 1:
				best = lane
		if best == cur:
			for lane in [-1, 0, 1]:
				if float(danger[lane]) > float(danger[best]):
					best = lane
		if best != cur:
			_horizontal(1 if best > cur else -1)
	# Jumps and slides.
	var react := 1.6 + _speed * 0.09
	for o in s.obstacles:
		var od: Dictionary = o
		var d := float(od.a0) - pa
		if d < 0.0 or d > react + 1.0:
			continue
		var need := str(od.get("bot", ""))
		if (str(od.kind) == "root" or need == "jump") and d < react:
			runner.jump()
		elif (str(od.kind) == "arch" or str(od.kind) == "fire" or need == "slide") and d < react + 0.6 and not runner.is_sliding():
			runner.slide()
	var k2 := 0.0
	while k2 < react:
		if s.is_hole(pa + k2, runner.x) and not _side_hole(s, pa + k2):
			runner.jump()
			break
		k2 += 0.5


func _side_hole(s: Seg, a: float) -> bool:
	# True if some lane at this distance is still solid (so it is a lane-change gap, not a jump gap).
	for lane in [-1, 0, 1]:
		if not s.is_hole(a, float(lane) * Cfg.LANE_WIDTH):
			return true
	return false


## Music and ambience of the world the runner is in.
func _world_audio() -> void:
	var w := Worlds.get_world(Worlds.index_at(runner.travelled + _biome_offset))
	Sfx.music(str(w.music))
	Sfx.ambience(str(w.amb_loop), -16.0)


# ---------------------------------------------------------------- set pieces (M6)

## Start, drive and end the set piece the runner is in. Returns a speed multiplier.
func _update_event(dt: float, speed: float) -> float:
	var s := runner.seg
	var ev: Dictionary = {}
	for e in s.events:
		if runner.a >= float(e.a0) and runner.a <= float(e.a1):
			ev = e
			break
	var key := "" if ev.is_empty() else "%d:%d" % [s.index, int(float(ev.a0))]
	if key != _event_key:
		_end_event()
		_event_key = key
		_event = ev
		if not ev.is_empty():
			_start_event(str(ev.kind))
	if _event.is_empty():
		return 1.0
	_event_fx_t -= dt
	match str(_event.kind):
		"temple":
			_shake = maxf(_shake, 0.07)
			if _event_fx_t <= 0.0:
				_event_fx_t = 0.35
				_dust(s.point(runner.a + randf_range(4.0, 14.0), randf_range(-3.0, 3.0), 4.5), 10, Color(0.7, 0.64, 0.55))
		"chase":
			_shake = maxf(_shake, 0.06)
			_giant_gap = move_toward(_giant_gap, 2.7 if stumble_t > 0.0 else 4.5, 2.5 * dt)
			if _giant != null:
				_giant.global_position = s.point(maxf(runner.a - _giant_gap, 0.5), 0.0, 2.0)
				_giant.global_rotate(s.right, -speed * dt / 2.0)
			if _giant_gap <= 2.9:
				_die(false, "Crushed by the giant boulder")
		"zip":
			if runner.a > float(_event.a0) + 4.0 and runner.a < float(_event.a1) - 4.0:
				if runner.hang_y < 0.0:
					Sfx.play("whoosh")
					Profile.vibrate(30)
				runner.hang_y = track.zip_hang_y(_event, runner.a)
			elif runner.hang_y >= 0.0:
				runner.hang_y = -1.0
		"cart":
			if runner.cart != null and runner.grounded:
				runner.cart.position.y = sin(run_time * 40.0) * 0.015
			return 1.15
	return 1.0


## Show the run's one-off effects for a few frames at start (behind the countdown) so their
## shaders and meshes are ready before they are first needed.
func _prewarm_effects() -> void:
	_make_giant()
	# Drawn tiny or nearly transparent: enough for the GPU to prepare them, invisible to the eye.
	_giant.visible = true
	_giant.scale = Vector3.ONE * 0.01
	_giant.global_position = runner.global_position + Vector3(0, 1.0, -8.0)
	runner.set_cart(true)
	runner.cart.scale = Vector3.ONE * 0.01
	_fx.set_levels(5.0, 5.0, 5.0, 0.016)
	_fx.dim()
	for i in 4:
		await get_tree().process_frame
	if not is_instance_valid(runner):
		return
	_giant.visible = false
	_giant.scale = Vector3.ONE
	runner.set_cart(false)
	_fx.set_levels(magnet_t, shield_t, boost_t, 0.0)


func _make_giant() -> void:
	if _giant != null:
		return
	_giant = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 2.0
	sm.height = 4.0
	sm.radial_segments = 14
	sm.rings = 8
	sm.material = Lib.pbr("cliff_side", 0.6, Color(0.8, 0.76, 0.7), true)
	(_giant as MeshInstance3D).mesh = sm
	add_child(_giant)


func _start_event(kind: String) -> void:
	_event_fx_t = 0.0
	if autoplay:
		print("EVENT_START %s d=%d t=%.1f" % [kind, int(runner.travelled), run_time])
	match kind:
		"temple":
			hud.toast("THE TEMPLE IS COLLAPSING!")
			Sfx.play("smash")
			_shake = 0.45
		"chase":
			hud.toast("RUN! BOULDER!")
			_make_giant()
			_giant_gap = 9.0
			_giant.visible = true
			_giant.global_position = runner.seg.point(maxf(runner.a - _giant_gap, 0.5), 0.0, 2.3)
			chaser.visible = false
			Sfx.play("smash")
		"zip":
			hud.toast("ZIP-LINE!")
		"cart":
			hud.toast("MINE CART!")
			runner.set_cart(true)
			Sfx.play("land")


func _end_event() -> void:
	if _event.is_empty():
		return
	match str(_event.kind):
		"chase":
			if _giant != null and _giant.visible:
				if state == State.RUNNING:
					_dust(_giant.global_position, 30, Color(0.7, 0.64, 0.55))
					Sfx.play("smash")
					_shake = 0.4
				_giant.visible = false
			chaser.visible = true
		"zip":
			runner.hang_y = -1.0
		"cart":
			runner.set_cart(false)
	if state == State.RUNNING and runner.a >= float(_event.a1) - 1.0:
		var k := str(_event.kind)
		if autoplay:
			print("EVENT_CLEAR %s d=%d" % [k, int(runner.travelled)])
		_run["ev_" + k] = int(_run.get("ev_" + k, 0)) + 1
		_run["events"] = int(_run.get("events", 0)) + 1
		var reward := 25
		coins_run += reward
		hud.popup({"temple": "ESCAPED THE TEMPLE", "chase": "OUTRAN THE BOULDER", "zip": "ZIP-LINE CLEAR",
			"cart": "CART RIDE CLEAR"}.get(k, "CLEAR") + "  +%d coins" % reward, Color(0.55, 1.0, 0.6))
		Sfx.play("powerup")
		_progress_tick()
	_event = {}
	_event_key = ""


## A few frames of near-freeze to sell a heavy impact.
func _hit_stop(secs: float) -> void:
	if Engine.time_scale < 0.99:
		return
	Engine.time_scale = 0.05
	get_tree().create_timer(secs, true, false, true).timeout.connect(func():
		if state == State.RUNNING:
			Engine.time_scale = 1.0)


## Refresh this run's numbers and award any achievement or daily challenge now reached.
func _progress_tick() -> void:
	_run["distance"] = int(runner.travelled)
	_run["coins"] = coins_run
	var w := Worlds.index_at(runner.travelled + _biome_offset)
	_run["world"] = maxi(int(_run.get("world", 0)), w)
	if _tutorial:
		return
	for msg in Progress.check(_run):
		hud.mission_banner(msg)
		Sfx.play("newbest")
		Profile.vibrate(60)


# ---------------------------------------------------------------- mystery box

## weight, kind, amount
const BOX_REWARDS := [
	[34, "coins", 150], [14, "coins", 300], [16, "gems", 3], [6, "gems", 6],
	[8, "magnet", 0], [8, "shield", 0], [6, "boost", 0], [5, "score", 2500], [2, "head_start", 1],
	[1, "jackpot", 0],
]


func _open_box() -> void:
	_fx.burst("box")
	_shake = maxf(_shake, 0.2)
	Sfx.play("purchase")
	Profile.vibrate(80)
	_run["boxes"] = int(_run.get("boxes", 0)) + 1
	var total := 0
	for r in BOX_REWARDS:
		total += int(r[0])
	var roll := randi() % total
	var pick: Array = BOX_REWARDS[0]
	for r in BOX_REWARDS:
		roll -= int(r[0])
		if roll < 0:
			pick = r
			break
	var kind := str(pick[1])
	var n := int(pick[2])
	var text := ""
	var col := Color(1.0, 0.85, 0.35)
	var icon := "star"
	match kind:
		"coins":
			coins_run += n
			text = "+%d COINS" % n
			icon = "coin"
		"gems":
			gems_run += n
			Profile.gems += n
			hud.set_gems(gems_run)
			text = "+%d GEMS" % n
			col = Color(0.35, 1.0, 0.9)
			icon = "gem"
		"magnet", "shield", "boost":
			_activate_power(kind)
			text = kind.to_upper() + "!"
			icon = "star"
			col = {"magnet": PowerFx.MAGNET_COL, "shield": PowerFx.SHIELD_COL, "boost": PowerFx.BOOST_COL}[kind]
		"score":
			_bonus += n
			text = "+%d SCORE" % (n * _mult)
			col = Color(1.0, 1.0, 1.0)
		"head_start":
			Profile.head_starts += n
			Profile.save()
			text = "FREE HEAD START"
			col = Color(0.6, 1.0, 0.5)
		"jackpot":
			coins_run += 1000
			gems_run += 10
			Profile.gems += 10
			hud.set_gems(gems_run)
			text = "JACKPOT!  +1000 COINS  +10 GEMS"
			icon = "coin"
			col = Color(1.0, 0.6, 0.2)
			Sfx.play("newbest")
	hud.reward_card("MYSTERY BOX", text, col, icon)
	Sfx.play("powerup")


func _count_tree(n: Node) -> int:
	var t := 1
	for c in n.get_children():
		t += _count_tree(c)
	return t
