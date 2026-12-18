extends RefCounted
## The voice that tells you what is going on: "Our base is under attack!",
## "Construction complete." and so on. The lines are plain WAV files in voice/,
## read straight from the file so they need no importing.
##   const Voice := preload("res://voice.gd")
##   Voice.say("under_attack")

const Sfx := preload("res://sfx.gd")
const FOLDER := "res://voice/"
const AGAIN := 4.0 ## Seconds before the same line can be said again.
## These may cut off whatever is being said. The rest wait their turn or are skipped.
const URGENT := ["under_attack", "ally_attacked", "you_win", "enemy_destroyed", "ally_lost"]

static var _lines := {}
static var _said_at := {}
static var _player: AudioStreamPlayer
static var _speaking := ""


static func say(line: String) -> void:
	if not Sfx.on:
		return
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	var now := Time.get_ticks_msec() / 1000.0
	if now - float(_said_at.get(line, -100.0)) < AGAIN:
		return
	if not is_instance_valid(_player) or not _player.is_inside_tree():
		_player = AudioStreamPlayer.new()
		_player.process_mode = Node.PROCESS_MODE_ALWAYS
		_player.volume_db = 2.0
		tree.root.add_child(_player)
	if _player.playing and not URGENT.has(line) and URGENT.has(_speaking):
		return # never talk over a warning
	var sound := _load(line)
	if sound == null:
		return
	_said_at[line] = now
	_speaking = line
	_player.stream = sound
	_player.play()


static func _load(line: String) -> AudioStreamWAV:
	if _lines.has(line):
		return _lines[line]
	var bytes := FileAccess.get_file_as_bytes(FOLDER + line + ".wav")
	var sound: AudioStreamWAV = null
	var at := 12
	while at + 8 <= bytes.size():
		var tag := bytes.slice(at, at + 4).get_string_from_ascii()
		var length := bytes.decode_u32(at + 4)
		if tag == "fmt ":
			sound = AudioStreamWAV.new()
			sound.format = AudioStreamWAV.FORMAT_16_BITS
			sound.stereo = bytes.decode_u16(at + 10) == 2
			sound.mix_rate = bytes.decode_u32(at + 12)
		elif tag == "data" and sound:
			sound.data = bytes.slice(at + 8, at + 8 + length)
			break
		at += 8 + length + (length & 1)
	_lines[line] = sound
	return sound
