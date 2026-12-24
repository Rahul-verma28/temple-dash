extends Node
## Sound effects and music (autoload "Sfx").
## Effects: Kenney audio packs (CC0). Music: "Blackmoor Ninjas" and "Woodland Fantasy"
## by Matthew Pablo (CC-BY 3.0, see CREDITS.md). The coin chime is generated in code.

const SFX_DIR := "res://assets/audio/sfx/"
const FILES := {
	"jump": "jump.ogg", "slide": "slide.ogg", "turn": "turn.ogg", "hit": "hit.ogg",
	"crash": "crash.ogg", "stumble": "stumble.ogg", "smash": "smash.ogg", "power": "powerup.ogg",
	"click": "click.ogg", "back": "back.ogg", "denied": "denied.ogg", "purchase": "purchase.ogg",
	"gameover": "gameover.ogg", "newbest": "newbest.ogg", "land": "land.ogg",
}
const STEPS := ["footstep_concrete_000.ogg", "footstep_concrete_001.ogg", "footstep_concrete_002.ogg",
	"footstep_concrete_003.ogg", "footstep_concrete_004.ogg"]
const VOLUME := {"jump": -4.0, "slide": -2.0, "turn": -6.0, "click": -6.0, "land": -8.0, "power": -3.0,
	"gameover": -4.0, "newbest": -3.0, "coin": -7.0, "whoosh": -5.0, "growl": -2.0}
const MUSIC := {"menu": "res://assets/audio/music/menu.ogg", "run": "res://assets/audio/music/run.ogg",
	"frozen": "res://assets/audio/music/frozen.ogg", "desert": "res://assets/audio/music/desert.ogg",
	"inferno": "res://assets/audio/music/inferno.ogg", "sunken": "res://assets/audio/music/sunken.ogg"}
const MUSIC_DB := {"menu": -9.0, "run": -11.0, "frozen": -9.0, "desert": -10.0, "inferno": -7.0, "sunken": -9.0}

var _streams: Dictionary = {}
var _steps: Array = []
var _players: Array[AudioStreamPlayer] = []
var _next := 0
var _music: AudioStreamPlayer
var _music_name := ""
var _coin_pitch := 1.0
var _coin_t := 0.0
var _wind: AudioStreamPlayer
var _amb: AudioStreamPlayer          # world ambience loop (Frozen and Desert wind)
var _amb_path := ""
var _music_tw: Tween


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for k in FILES:
		_streams[k] = load(SFX_DIR + str(FILES[k]))
	for f in STEPS:
		_steps.append(load(SFX_DIR + str(f)))
	_streams["coin"] = _make_chime()
	_streams["whoosh"] = _make_whoosh()
	_streams["growl"] = _make_growl()
	_wind = AudioStreamPlayer.new()
	_wind.stream = _make_wind()
	_wind.volume_db = -60.0
	add_child(_wind)
	for i in 10:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	_music = AudioStreamPlayer.new()
	_music.volume_db = -10.0
	add_child(_music)
	_amb = AudioStreamPlayer.new()
	_amb.volume_db = -40.0
	add_child(_amb)


func _process(delta: float) -> void:
	_coin_t = maxf(0.0, _coin_t - delta)
	if _coin_t <= 0.0:
		_coin_pitch = 1.0


func play(sound: String, pitch: float = 1.0) -> void:
	if not Profile.sound_on or not _streams.has(sound):
		return
	var p := _players[_next]
	_next = (_next + 1) % _players.size()
	p.stream = _streams[sound]
	p.volume_db = float(VOLUME.get(sound, 0.0))
	p.pitch_scale = pitch
	p.play()


## Coins in a quick row climb in pitch, like a scale.
func coin() -> void:
	play("coin", _coin_pitch)
	_coin_pitch = minf(_coin_pitch * 1.03, 1.5)
	_coin_t = 0.45


func step() -> void:
	if not Profile.sound_on:
		return
	var p := _players[_next]
	_next = (_next + 1) % _players.size()
	p.stream = _steps[randi() % _steps.size()]
	p.volume_db = -15.0
	p.pitch_scale = randf_range(0.9, 1.08)
	p.play()


## Switch music. If another track is playing it fades out first (a world crossing), then the new
## one fades in.
func music(track_name: String) -> void:
	if not MUSIC.has(track_name):
		track_name = "run"
	if track_name == _music_name and _music.playing:
		return
	var was_playing := _music.playing and _music_name != ""
	_music_name = track_name
	if _music_tw != null and _music_tw.is_valid():
		_music_tw.kill()
	_music_tw = create_tween()
	if was_playing:
		_music_tw.tween_property(_music, "volume_db", -40.0, 0.9)
	_music_tw.tween_callback(func():
		var stream: AudioStream = load(MUSIC[track_name])
		if stream is AudioStreamOggVorbis:
			(stream as AudioStreamOggVorbis).loop = true
		elif stream is AudioStreamMP3:
			(stream as AudioStreamMP3).loop = true
		_music.stream = stream
		_music.volume_db = -40.0
		if Profile.music_on:
			_music.play())
	_music_tw.tween_property(_music, "volume_db", float(MUSIC_DB.get(track_name, -9.0)), 1.2)


## World ambience loop ("" = none), faded.
func ambience(path: String, db: float = -14.0) -> void:
	if path == _amb_path:
		return
	_amb_path = path
	var tw := create_tween()
	tw.tween_property(_amb, "volume_db", -40.0, 0.8)
	if path == "" or not Profile.sound_on:
		tw.tween_callback(_amb.stop)
		return
	tw.tween_callback(func():
		var st: AudioStream = load(path)
		if st is AudioStreamOggVorbis:
			(st as AudioStreamOggVorbis).loop = true
		_amb.stream = st
		_amb.play())
	tw.tween_property(_amb, "volume_db", db, 1.5)


func stop_music(fade: float = 0.6) -> void:
	_music_name = ""
	if _music_tw != null and _music_tw.is_valid():
		_music_tw.kill()
	ambience("")
	var tw := create_tween()
	tw.tween_property(_music, "volume_db", -40.0, fade)
	tw.tween_callback(_music.stop)


## Call after the sound setting changes.
func apply_volume() -> void:
	if Profile.music_on:
		if _music.stream != null and not _music.playing and _music_name != "":
			_music.play()
	else:
		_music.stop()


## Speed up the run music a touch as the runner gets faster (1.0 .. 1.08).
func music_pitch(p: float) -> void:
	_music.pitch_scale = p


## Rushing air that rises with speed. level 0 = silent, 1 = loud.
func wind(level: float) -> void:
	if not Profile.sound_on or level <= 0.01:
		if _wind.playing:
			_wind.stop()
		return
	if not _wind.playing:
		_wind.play()
	_wind.volume_db = lerpf(-34.0, -13.0, clampf(level, 0.0, 1.0))
	_wind.pitch_scale = lerpf(0.85, 1.25, clampf(level, 0.0, 1.0))


static func _wav(samples: PackedFloat32Array, rate: int, loop: bool) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = data
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = samples.size()
	return wav


## Two seconds of soft filtered noise with slow gusts; the ends are cross-faded so it loops.
func _make_wind() -> AudioStreamWAV:
	var rate := 22050
	var n := rate * 2
	var raw := PackedFloat32Array()
	raw.resize(n + rate / 4)
	var lp := 0.0
	var lp2 := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in raw.size():
		lp += (rng.randf_range(-1.0, 1.0) - lp) * 0.08
		lp2 += (lp - lp2) * 0.15
		var gust := 0.7 + 0.3 * sin(TAU * float(i) / float(n) * 2.0)
		raw[i] = lp2 * 2.6 * gust
	var fade := rate / 4
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		out[i] = raw[i]
		if i < fade:
			var t := float(i) / float(fade)
			out[i] = raw[i] * t + raw[n + i] * (1.0 - t)
	return _wav(out, rate, true)


## Short rushing sweep for near misses.
func _make_whoosh() -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * 0.42)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in n:
		var t := float(i) / float(n)
		var cut := lerpf(0.05, 0.45, sin(PI * t))
		lp += (rng.randf_range(-1.0, 1.0) - lp) * cut
		out[i] = lp * sin(PI * t) * sin(PI * t) * 1.6
	return _wav(out, rate, false)


## Low rattling growl for the beast: rough saw wave with a throaty flutter.
func _make_growl() -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * 1.1)
	var out := PackedFloat32Array()
	out.resize(n)
	var ph := 0.0
	var lp := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in n:
		var t := float(i) / float(rate)
		var f := 62.0 + 18.0 * sin(TAU * 1.3 * t) + rng.randf_range(-6.0, 6.0)
		ph = fmod(ph + f / float(rate), 1.0)
		var saw := ph * 2.0 - 1.0
		var flutter := 0.55 + 0.45 * sin(TAU * 23.0 * t + sin(TAU * 3.0 * t) * 2.0)
		var noise := rng.randf_range(-1.0, 1.0) * 0.35
		var v := (saw + noise) * flutter
		lp += (v - lp) * 0.18
		var env := minf(1.0, t / 0.12) * clampf((1.1 - t) / 0.45, 0.0, 1.0)
		out[i] = lp * env * 1.5
	return _wav(out, rate, false)


## Bright bell with two partials for coins.
func _make_chime() -> AudioStreamWAV:
	var rate := 44100
	var dur := 0.32
	var n := int(dur * rate)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var t := float(i) / float(rate)
		var env := exp(-t * 14.0) * minf(1.0, t * 400.0)
		var s := sin(TAU * 1975.0 * t) * 0.55 + sin(TAU * 2637.0 * t) * 0.35 * exp(-t * 10.0) \
			+ sin(TAU * 3951.0 * t) * 0.12 * exp(-t * 25.0)
		var v := int(clampf(s * env * 0.6, -1.0, 1.0) * 32767.0)
		data.encode_s16(i * 2, v)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = data
	return wav
