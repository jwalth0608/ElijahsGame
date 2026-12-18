extends RefCounted
## Sound effects, made by code, so there are no sound files to look after.
## Sfx.play("shot", position) plays one where something happens; leave the position
## out for sounds that are everywhere, like button clicks.
##
## To add a sound: give it a name in _make() and build its wave there.

const RATE := 22050
const MOST_AT_ONCE := 24
## Smallest gap between two plays of the same sound, in milliseconds.
const GAPS := {"shot": 45, "hit": 45, "coin": 1500, "alarm": 1200, "bark": 120, "click": 30}
const VOLUMES := {"shot": -9.0, "hit": -8.0, "click": -12.0, "coin": -10.0, "alarm": -4.0,
		"boom": 0.0, "siren": -3.0, "win": -3.0, "down": -4.0, "crash": -4.0}

static var on := true ## Stays the way you left it when a new game starts.
static var _sounds := {}
static var _last := {}
static var _playing := 0


static func play(sound: String, at = null) -> void:
	if not on or Engine.is_editor_hint() or _playing >= MOST_AT_ONCE:
		return
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.current_scene == null:
		return
	var now := Time.get_ticks_msec()
	if now - int(_last.get(sound, -100000)) < int(GAPS.get(sound, 60)):
		return
	_last[sound] = now
	var player: Node
	if at is Vector3:
		var spot := AudioStreamPlayer3D.new()
		spot.unit_size = 28.0
		spot.max_distance = 300.0
		spot.volume_db = VOLUMES.get(sound, -6.0)
		spot.stream = _sound(sound)
		player = spot
	else:
		var flat := AudioStreamPlayer.new()
		flat.volume_db = VOLUMES.get(sound, -6.0)
		flat.stream = _sound(sound)
		player = flat
	player.process_mode = Node.PROCESS_MODE_ALWAYS # menu clicks happen while paused
	_playing += 1
	player.tree_exited.connect(func(): _playing -= 1)
	player.finished.connect(player.queue_free)
	tree.current_scene.add_child(player)
	if at is Vector3:
		player.global_position = at
	player.play()


## Makes every button click: the ones there now, and all that come later.
static func watch_buttons(tree: SceneTree) -> void:
	if tree.has_meta("sfx_clicks"):
		return
	tree.set_meta("sfx_clicks", true)
	for button in tree.root.find_children("*", "BaseButton", true, false):
		_click_on_press(button)
	tree.node_added.connect(func(node: Node):
		if node is BaseButton:
			_click_on_press(node))


static func _click_on_press(button: BaseButton) -> void:
	button.pressed.connect(func(): play("click"))


static func _sound(sound: String) -> AudioStreamWAV:
	if not _sounds.has(sound):
		_sounds[sound] = _wave(_make(sound))
	return _sounds[sound]


static func _wave(samples: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	var wave := AudioStreamWAV.new()
	wave.format = AudioStreamWAV.FORMAT_16_BITS
	wave.mix_rate = RATE
	wave.data = bytes
	return wave


## Builds each sound from tones and noise. `t` is the time in seconds.
static func _make(sound: String) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = sound.hash()
	var length: float = {"shot": 0.2, "hit": 0.4, "boom": 1.6, "crash": 1.0, "build": 0.45,
			"ready": 0.35, "splash": 0.7, "unfold": 1.1, "bark": 0.3, "click": 0.05, "coin": 0.3,
			"alarm": 1.1, "siren": 2.0, "zap": 0.6, "wind": 1.6, "win": 1.2, "down": 1.0}.get(sound, 0.3)
	var out := PackedFloat32Array()
	out.resize(int(length * RATE))
	var low := 0.0 # noise with the hiss taken off, for rumbles
	var phase := 0.0
	for i in out.size():
		var t := float(i) / RATE
		var noise := rng.randf_range(-1.0, 1.0)
		var v := 0.0
		match sound:
			"shot": # a crack and a thump
				low += (noise - low) * 0.35
				v = low * exp(-t * 28.0) * 0.9 + sin(TAU * 95.0 * t) * exp(-t * 16.0) * 0.7
			"hit":
				low += (noise - low) * 0.15
				v = low * exp(-t * 9.0) * 1.3 + sin(TAU * 55.0 * t) * exp(-t * 10.0) * 0.6
			"boom":
				low += (noise - low) * 0.06
				v = low * exp(-t * 2.2) * 2.5 + sin(TAU * (45.0 - t * 15.0) * t) * exp(-t * 2.5) * 0.8
			"crash": # falling apart, with crackles
				low += (noise - low) * 0.18
				v = low * exp(-t * 3.5) * 1.6
				if rng.randf() < 0.004:
					v += rng.randf_range(-0.8, 0.8)
			"build": # two clacks and two rising beeps
				for at in [0.0, 0.2]:
					if t > at:
						v += noise * exp(-(t - at) * 70.0) * 0.6
				if t < 0.15:
					v += _beep(520.0, t) * 0.35
				elif t > 0.2 and t < 0.38:
					v += _beep(780.0, t) * 0.35
			"ready":
				phase += TAU * lerpf(420.0, 920.0, t / length) / RATE
				v = sin(phase) * sin(PI * t / length) * 0.5
			"splash":
				low += (noise - low) * 0.5
				v = (noise - low) * minf(t / 0.06, 1.0) * exp(-maxf(t - 0.06, 0.0) * 6.0) * 1.1
			"unfold": # a motor going up, with clunks
				phase += TAU * lerpf(60.0, 130.0, t / length) / RATE
				v = (fposmod(phase / TAU, 1.0) * 2.0 - 1.0) * 0.22
				for at in [0.0, 0.5, 0.95]:
					if t > at:
						v += noise * exp(-(t - at) * 40.0) * 0.5
			"bark":
				for at in [0.0, 0.16]:
					var s: float = t - at
					if s > 0.0 and s < 0.11:
						v += (sin(TAU * lerpf(560.0, 300.0, s / 0.11) * s) + noise * 0.35) * sin(PI * s / 0.11) * 0.6
			"click":
				v = sin(TAU * 1300.0 * t) * exp(-t * 90.0) * 0.6
			"coin":
				v = _beep(988.0 if t < 0.07 else 1319.0, t) * exp(-t * 7.0) * 0.4
			"alarm": # two tones, three times
				var high := int(t / 0.18) % 2 == 0
				v = signf(sin(TAU * (740.0 if high else 560.0) * t)) * 0.22 * minf(1.0, (length - t) * 20.0)
			"siren":
				phase += TAU * (350.0 + 500.0 * t / length) / RATE
				v = sin(phase) * 0.5 * minf(t * 8.0, 1.0) * minf((length - t) * 4.0, 1.0)
			"zap":
				phase += TAU * lerpf(1400.0, 180.0, t / length) / RATE
				v = signf(sin(phase)) * 0.2 * exp(-t * 3.0)
			"wind":
				low += (noise - low) * 0.03
				v = low * 4.0 * sin(PI * t / length)
			"win": # a short tune
				var notes := [523.0, 659.0, 784.0, 1047.0]
				var n := mini(int(t / 0.16), 3)
				var s: float = t - n * 0.16
				v = _beep(notes[n], t) * 0.35 * exp(-s * (1.5 if n == 3 else 6.0))
			"down": # the same, going down
				var notes := [784.0, 659.0, 523.0, 392.0]
				var n := mini(int(t / 0.2), 3)
				var s: float = t - n * 0.2
				v = _beep(notes[n], t) * 0.35 * exp(-s * (2.0 if n == 3 else 6.0))
			_:
				v = _beep(660.0, t) * exp(-t * 10.0) * 0.4
		out[i] = v
	return out


## A tone with a little buzz in it, like an old game.
static func _beep(pitch: float, t: float) -> float:
	return sin(TAU * pitch * t) + 0.3 * sin(TAU * pitch * 3.0 * t)
