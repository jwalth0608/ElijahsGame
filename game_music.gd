extends AudioStreamPlayer
## The music during a match. You can pick a song, or let your country choose: one track
## for Russia, one for every other country. game_menu.gd starts it when the match begins.

const RUSSIA := "res://music/russia.wav"
const OTHERS := "res://music/allies.wav"
const COUNTRY := "My country"
## The songs to pick from. To add one, put a .wav (16 bit, mono) in the music folder
## and add a line here.
const SONGS := {
	COUNTRY: "",
	"Allies": OTHERS,
	"Russia": RUSSIA,
	"Sunny Harbor": "res://music/sunny_harbor.wav",
	"Moonlit Shore": "res://music/moonlit_shore.wav",
	"Pixel Rush": "res://music/pixel_rush.wav",
	"Storm Drums": "res://music/storm_drums.wav",
	"Iron Stampede": "res://music/iron_stampede.wav",
}
const VOLUME := -10.0 ## In decibels: closer to 0 is louder.

static var on := true ## Stays the way you left it when a new game starts.
static var song := COUNTRY ## Stays too.

var _country := ""


func _ready() -> void:
	volume_db = VOLUME


func play_for(country: String) -> void:
	if playing: # the match only changed how the bots play
		return
	_country = country
	_start()


## Goes to the next song in the list, or with -1 to the one before. Turns the music on.
func change_song(by: int) -> void:
	var names := SONGS.keys()
	song = names[posmod(names.find(song) + by, names.size())]
	on = true
	_start()


func _start() -> void:
	var path: String = SONGS[song]
	if path == "":
		path = RUSSIA if _country in ["Russia", "Soviet Union"] else OTHERS
	stream = _load_track(path)
	if stream:
		play()
		stream_paused = not on


func toggle() -> void:
	on = not on
	stream_paused = not on


## Uses the version the Godot editor prepared, or else reads the file directly,
## so the music also plays before the editor has seen it.
func _load_track(path: String) -> AudioStreamWAV:
	var track: AudioStreamWAV
	if ResourceLoader.exists(path):
		track = load(path)
	elif FileAccess.file_exists(path):
		var bytes := FileAccess.get_file_as_bytes(path)
		track = AudioStreamWAV.new()
		track.format = AudioStreamWAV.FORMAT_16_BITS
		track.mix_rate = bytes.decode_u32(24)
		track.data = bytes.slice(44) # the sound comes after a 44 byte header
	if track == null:
		push_warning("Music file is missing: " + path)
		return null
	track.loop_mode = AudioStreamWAV.LOOP_FORWARD
	track.loop_end = track.data.size() / 2
	return track
