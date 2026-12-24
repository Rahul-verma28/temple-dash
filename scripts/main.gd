extends Node
## Switches between the menu and the run with a short fade. Entry point (scenes/main.tscn).
## Run with "-- --autoplay" to start a run driven by the test bot, "-- --menu-shot=<file>"
## to save a picture of the menu and quit.

var _screen: Node = null
var _fade: ColorRect
var _busy := false


func _ready() -> void:
	randomize()
	if OS.has_feature("mobile"):
		# Many phones run their screens at 90-120 Hz; 60 fps is smooth and halves GPU work and heat.
		Engine.max_fps = 60
	var layer := CanvasLayer.new()
	layer.layer = 50
	add_child(layer)
	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 1)
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_fade)
	var args := OS.get_cmdline_user_args()
	if "--tour" in args:
		var menu := _make_menu()
		_swap(menu)
		_tour(menu)
	elif "--autoplay" in args or "--autoplay" in OS.get_cmdline_args():
		_swap(_make_run(true))
	else:
		_swap(_make_menu())
	for a in args:
		if String(a).begins_with("--menu-shot="):
			_menu_shot(String(a).substr(12))


## "-- --tour": walks through the whole app on its own for a screen recording (Movie Maker):
## home screen, runners, every panel, then a bot-played run that ends on the real game-over card.
func _tour(menu: Node) -> void:
	var t := get_tree()
	var panels: Node = menu.get("_panels")
	await t.create_timer(2.5).timeout
	if not panels.call("is_open"):
		panels.call("open_daily")
	await t.create_timer(2.5).timeout
	panels.call("close")
	await t.create_timer(1.0).timeout
	for i in 3:
		menu.call("_step", 1)
		await t.create_timer(1.4).timeout
	menu.call("_step", -3)
	await t.create_timer(1.0).timeout
	for which in ["missions", "spin", "shop", "leaderboard", "settings", "stats"]:
		panels.call("open_" + which)
		await t.create_timer(2.4).timeout
		panels.call("close")
		await t.create_timer(0.5).timeout
	_go(func():
		var run: Node = _make_run(true)
		run.set("tour_end", float(_arg_value("--tour-run=", "34")))
		return run)


func _arg_value(prefix: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with(prefix):
			return String(a).substr(prefix.length())
	return fallback


func _menu_shot(path: String) -> void:
	await get_tree().create_timer(3.0).timeout
	get_viewport().get_texture().get_image().save_png(path)
	get_tree().quit()


func _make_menu() -> Node:
	var menu := MenuScreen.new()
	menu.play_requested.connect(func(): _go(_make_run.bind(false)))
	return menu


func _make_run(autoplay: bool) -> Node:
	var run := RunScreen.new()
	run.autoplay = autoplay
	run.go_menu.connect(func(): _go(_make_menu))
	run.go_restart.connect(func(): _go(_make_run.bind(false)))
	return run


func _go(factory: Callable) -> void:
	if _busy:
		return
	_busy = true
	_fade.mouse_filter = Control.MOUSE_FILTER_STOP
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", 1.0, 0.22)
	await tw.finished
	_swap(factory.call())
	_busy = false


func _swap(n: Node) -> void:
	if _screen != null:
		_screen.queue_free()
	_screen = n
	add_child(n)
	move_child(n, 0)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tw := create_tween()
	tw.tween_interval(0.08)
	tw.tween_property(_fade, "color:a", 0.0, 0.35)
