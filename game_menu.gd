extends CanvasLayer
## Start menu. Picks how many bots there are and how they play. Press M during a game
## to change it: a new mode applies at once, a new number of bots starts a new game.

const TITLE := "BLOOMTIDE"
const EnemyBase := preload("res://enemy_base.gd")
const Setup := preload("res://match_setup.gd")
const Team := preload("res://team_style.gd")
const FlagIcon := preload("res://flag_icon.gd")
const Online := preload("res://online.gd")
const StartScreen := preload("res://start_screen.gd")
const Music := preload("res://game_music.gd")
const Commander := preload("res://commander.gd")
const PadControls := preload("res://pad_controls.gd")
const Sfx := preload("res://sfx.gd")

@export var scatter_path: NodePath
@export var loading_path: NodePath
@export var panel_path: NodePath

var started := false
var bots := 1
var allies := 0 ## How many of the bots are on your side.
var _allies_playing := 0
var _ally_row: HBoxContainer
var _ally_count: Label
var island := 0 ## Where you start: 0 is the big island.
var _island_playing := 0
var _island_row: HBoxContainer
var _island_name: Label
var ally_start := 0 ## Where allies start, see Setup.ally_start.
var _ally_start_playing := 0
var _ally_start_row: HBoxContainer
var _ally_start_name: Label
var chosen_mode := "Normal"

var _playing_with := 1
var _screen: Control
var _hint: Label
var _count: Label
var _corner: Button
var _restart: Button
var _buttons := {}
var _countries := {}
var _swatches := {}
var _perk: Label
var _looking_at := ""
var _start: StartScreen
var _settings: Control
var _back: Button
var _music: Music
var _music_button: Button
var _music_row: HBoxContainer
var _song: Label
var _zoom: HBoxContainer
var _you: Button
var _pad: PadControls


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS # keeps working while the game is paused
	layer = 10
	get_window().title = TITLE.capitalize()
	var choice := Setup.chosen(get_tree())
	bots = choice.bots
	_playing_with = bots
	allies = mini(Setup.allies(get_tree()), bots - 1)
	_allies_playing = allies
	island = Setup.island(get_tree())
	_island_playing = island
	ally_start = Setup.ally_start(get_tree())
	_ally_start_playing = ally_start
	Sfx.watch_buttons(get_tree())
	_build_ui()
	_pad = PadControls.new()
	_pad.menu = self
	add_child(_pad)
	# Let the map finish building before freezing it behind the menu.
	var scatter := get_node(scatter_path)
	while not scatter.finished or not EnemyBase.all_ready(get_tree()):
		await get_tree().process_frame
	get_tree().paused = true
	for mode in _buttons:
		_buttons[mode].disabled = false
	for country in _countries:
		_countries[country].disabled = false
	_refresh()
	var online := Online.find(get_tree())
	if online:
		online.changed.connect(_refresh)
	_start.visible = online == null and choice.mode == ""
	_settings.visible = not _start.visible
	if choice.mode != "": # already picked, the map only had to be rebuilt
		Setup.choose(get_tree(), bots, "")
		var loading := get_node_or_null(loading_path)
		if loading:
			await loading.finished
		_begin(choice.mode)


func _unhandled_key_input(event: InputEvent) -> void:
	if started and not Team.guest and event.pressed and not event.echo and event.physical_keycode == KEY_M:
		toggle()
		get_viewport().set_input_as_handled()


func _set_up() -> void:
	var online := Online.find(get_tree())
	if online:
		online.changed.connect(_refresh)
	_start.visible = false
	_settings.visible = true
	_refresh()


func _go_back() -> void:
	var online := Online.find(get_tree())
	if online:
		online.leave()
		return
	_settings.visible = false
	_start.visible = true


func _on_corner() -> void:
	if Team.guest:
		Online.find(get_tree()).leave("You left the game.")
	else:
		toggle()


func toggle() -> void:
	_screen.visible = not _screen.visible
	# Playing with a friend, the game goes on behind the menu.
	get_tree().paused = _screen.visible and Online.find(get_tree()) == null
	_corner.visible = not _screen.visible
	_zoom.visible = _corner.visible
	_you.visible = _corner.visible
	bots = _playing_with
	allies = _allies_playing
	island = _island_playing
	ally_start = _ally_start_playing
	_refresh()


func change_bots(by: int) -> void:
	bots = clampi(bots + by, 1, Setup.MAX_BOTS)
	allies = mini(allies, bots - 1)
	_refresh()


func change_island(by: int) -> void:
	island = posmod(island + by, Setup.islands(get_tree()).size() + 1)
	_refresh()


func _island_text() -> String:
	var isles := Setup.islands(get_tree())
	if island < 1 or island > isles.size():
		return "Start: big island"
	return "Start: island %d %s" % [island, "(ore)" if isles[island - 1].has_ore else "(no ore)"]


## Goes through: usual spot, next to you, then each small island.
func change_ally_start(by: int) -> void:
	var choices := [0, Setup.NEXT_TO_YOU]
	choices.append_array(range(1, Setup.islands(get_tree()).size() + 1))
	var at := maxi(choices.find(ally_start), 0)
	ally_start = choices[posmod(at + by, choices.size())]
	_refresh()


func _ally_start_text() -> String:
	if ally_start == Setup.NEXT_TO_YOU:
		return "Ally start: next to you"
	if ally_start > 0 and ally_start <= Setup.islands(get_tree()).size():
		return "Ally start: island %d" % ally_start
	return "Ally start: usual spot"


func change_allies(by: int) -> void:
	allies = clampi(allies + by, 0, bots - 1)
	_refresh()


## True when the bots picked in the menu are the ones in this game.
func _same_bots() -> bool:
	return bots == _playing_with and allies == _allies_playing and island == _island_playing \
			and ally_start == _ally_start_playing


func pick(mode: String) -> void:
	chosen_mode = mode
	if not started: # the game starts when you click a country
		_refresh()
		return
	if _same_bots():
		_begin(mode)
	else:
		_new_game(mode)


func _begin(mode: String) -> void:
	for base in get_tree().get_nodes_in_group("bots"):
		base.set_mode(mode)
	if not started:
		get_node(panel_path).credits += Team.start_bonus()
		if not Team.guest: # in a friend's game, the host makes yours
			get_node(panel_path).play_as_commander(Commander.wanted)
	started = true
	_music.play_for(Team.country)
	_music_row.visible = true
	_zoom.visible = true
	_you.visible = true
	_pad.show_help()
	chosen_mode = mode
	var scatter := get_node(scatter_path)
	Team.dress_land(scatter.ground_material, scatter.grass_material)
	_restart.visible = true
	_back.visible = false
	_screen.visible = false
	_corner.visible = true
	_corner.text = "%s: %s  (M)" % [_bots_text(bots), mode]
	if Team.guest:
		_corner.text = "Leave online game"
	get_tree().paused = false
	var online := Online.find(get_tree())
	if online:
		online.game_started(mode)


func _new_game(mode: String) -> void:
	var online := Online.find(get_tree())
	if online:
		online.game_stopped()
	Setup.choose(get_tree(), bots, mode)
	Setup.set_allies(get_tree(), allies)
	Setup.set_island(get_tree(), island)
	Setup.set_ally_start(get_tree(), ally_start)
	get_tree().paused = false
	get_tree().reload_current_scene()


## Takes you into the game as this country.
func pick_country(country: String) -> void:
	if started:
		return
	Team.set_country(country)
	if _same_bots():
		_begin(chosen_mode)
	else:
		_new_game(chosen_mode)


func _look_at(country: String) -> void:
	_looking_at = country
	_refresh()


func pick_color(color: String) -> void:
	Team.set_color(color)
	_refresh()


func _bots_text(number: int) -> String:
	var text := "1 bot" if number == 1 else "%d bots" % number
	if allies > 0 and number == bots:
		text += " (%d %s)" % [allies, "ally" if allies == 1 else "allies"]
	return text


func _refresh() -> void:
	_count.text = "1 bot" if bots == 1 else "%d bots" % bots
	_ally_count.text = "Allies: %d" % allies
	_ally_row.visible = not Team.guest # online, whoever starts the game picks
	_island_name.text = _island_text()
	_island_row.visible = _ally_row.visible
	_ally_start_name.text = _ally_start_text()
	_ally_start_row.visible = _ally_row.visible and allies > 0
	for button in _ally_row.get_children():
		if button is Button:
			button.disabled = bots < 2 and button.name == "More"
	for country in _countries:
		_countries[country].set_pressed_no_signal(country == Team.country)
		if started:
			_countries[country].disabled = true # your country is fixed once you play
	for mode in _buttons:
		_buttons[mode].set_pressed_no_signal(mode == chosen_mode)
	for color in _swatches:
		_swatches[color].text = "X" if color == Team.color else ""
	_perk.text = "Start over to change country" if started else Team.COUNTRIES[Team.country].perk if _looking_at == "" else Team.COUNTRIES[_looking_at].perk
	if started and not _same_bots():
		_hint.text = "Pick a mode to start a new game with %s" % _bots_text(bots)
	elif started:
		_hint.text = "Change how the bots play, or press M to go back"
	else:
		_hint.text = "Choose your bots and color, then click a country to play!"
		var online := Online.find(get_tree())
		if online and online.connected:
			var here: int = online.friends.size()
			_hint.text = "%s here! Wait for more, or click a country to start." % ("1 friend is" if here == 1 else "%d friends are" % here)
		elif online:
			_hint.text = "Your address: %s\nUp to %d friends type this to join, now or later." % ["  or  ".join(Online.my_addresses()), Online.MAX_FRIENDS]


func _build_ui() -> void:
	_screen = ColorRect.new()
	_screen.color = Color(0.05, 0.08, 0.1, 0.72)
	_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_screen)
	var middle := CenterContainer.new()
	middle.set_anchors_preset(Control.PRESET_FULL_RECT)
	_screen.add_child(middle)
	_settings = middle
	_start = StartScreen.new()
	_start.menu = self
	_start.ready_to_set_up.connect(_set_up)
	_screen.add_child(_start)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _style(Color("1b232b"), Color("1f7a78"), 22))
	middle.add_child(card)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 10)
	card.add_child(outer)
	_label(outer, TITLE, 42, Color("f2a07e"))
	_hint = _label(outer, "Preparing the island...", 16, Color("f3e3c3"))
	var halves := HBoxContainer.new()
	halves.add_theme_constant_override("separation", 28)
	outer.add_child(halves)
	halves.add_child(_make_side())
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	halves.add_child(column)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	column.add_child(row)
	for by in [-1, 1]:
		var button := _button("-" if by < 0 else "+")
		button.name = "Fewer" if by < 0 else "More"
		button.custom_minimum_size = Vector2(56, 46)
		button.add_theme_font_size_override("font_size", 24)
		button.pressed.connect(change_bots.bind(by))
		row.add_child(button)
		if by < 0:
			_count = _label(row, _bots_text(bots), 24, Color("8fe3d0"))
			_count.custom_minimum_size.x = 130

	_ally_row = HBoxContainer.new()
	_ally_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_ally_row.add_theme_constant_override("separation", 16)
	_ally_row.tooltip_text = "Allies are bots on your side. They attack the other bots."
	column.add_child(_ally_row)
	for by in [-1, 1]:
		var button := _button("-" if by < 0 else "+")
		button.name = "Fewer" if by < 0 else "More"
		button.custom_minimum_size = Vector2(46, 38)
		button.add_theme_font_size_override("font_size", 20)
		button.pressed.connect(change_allies.bind(by))
		_ally_row.add_child(button)
		if by < 0:
			_ally_count = _label(_ally_row, "Allies: 0", 20, Color("9be8a0"))
			_ally_count.custom_minimum_size.x = 130

	_island_row = HBoxContainer.new()
	_island_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_island_row.add_theme_constant_override("separation", 12)
	_island_row.tooltip_text = "Where your truck starts. Tanks cannot reach a small island,
but you need boats to leave it."
	halves.get_child(0).add_child(_island_row) # under the colors, where there is room
	for by in [-1, 1]:
		var button := _button("<" if by < 0 else ">")
		button.custom_minimum_size = Vector2(46, 34)
		button.add_theme_font_size_override("font_size", 18)
		button.pressed.connect(change_island.bind(by))
		_island_row.add_child(button)
		if by < 0:
			_island_name = _label(_island_row, "", 18, Color("f2c88e"))
			_island_name.custom_minimum_size.x = 230

	_ally_start_row = HBoxContainer.new()
	_ally_start_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_ally_start_row.add_theme_constant_override("separation", 12)
	_ally_start_row.tooltip_text = "Where your allies build their base."
	column.add_child(_ally_start_row)
	for by in [-1, 1]:
		var button := _button("<" if by < 0 else ">")
		button.custom_minimum_size = Vector2(46, 34)
		button.add_theme_font_size_override("font_size", 18)
		button.pressed.connect(change_ally_start.bind(by))
		_ally_start_row.add_child(button)
		if by < 0:
			_ally_start_name = _label(_ally_start_row, "", 18, Color("9be8a0"))
			_ally_start_name.custom_minimum_size.x = 230

	var mode_list := VBoxContainer.new()
	mode_list.add_theme_constant_override("separation", 7)
	column.add_child(_scrolling(mode_list, 233, EnemyBase.MODES.size() > 4))
	for mode in EnemyBase.MODES:
		var button := _button("%s\n%s" % [mode, EnemyBase.MODES[mode].about])
		button.custom_minimum_size = Vector2(380, 53)
		button.disabled = true
		button.pressed.connect(pick.bind(mode))
		button.toggle_mode = true
		mode_list.add_child(button)
		_buttons[mode] = button
	_back = _button("Back")
	_back.custom_minimum_size.y = 40
	_back.pressed.connect(_go_back)
	column.add_child(_back)
	_restart = _button("Start over")
	_restart.custom_minimum_size.y = 40
	_restart.visible = false
	_restart.pressed.connect(_new_game.bind(""))
	column.add_child(_restart)

	_corner = _button("")
	_corner.position = Vector2(14, 14)
	_corner.visible = false
	_corner.pressed.connect(_on_corner)
	add_child(_corner)

	_music = Music.new()
	add_child(_music)
	_music_row = HBoxContainer.new()
	_music_row.position = Vector2(14, 62)
	_music_row.visible = false
	add_child(_music_row)
	_music_button = _button("")
	_music_button.pressed.connect(_toggle_music)
	_music_row.add_child(_music_button)
	for by in [-1, 1]:
		var button := _button("<" if by < 0 else ">")
		button.tooltip_text = "Song before" if by < 0 else "Next song"
		button.custom_minimum_size.x = 38
		button.pressed.connect(_change_song.bind(by))
		_music_row.add_child(button)
		if by < 0:
			_song = _label(_music_row, "", 16, Color("f3e3c3"))
			_song.custom_minimum_size.x = 126 # the arrows stay put when the name changes
			_song.add_theme_color_override("font_outline_color", Color("12181d"))
			_song.add_theme_constant_override("outline_size", 6)
	_show_music_state()

	_zoom = HBoxContainer.new()
	_zoom.position = Vector2(14, 110)
	_zoom.visible = false
	add_child(_zoom)
	for amount in [0.8, 1.25]:
		var button := _button("Zoom +" if amount < 1.0 else "Zoom -")
		button.pressed.connect(_zoom_by.bind(amount))
		_zoom.add_child(button)

	_you = _button("")
	_you.position = Vector2(14, 158)
	_you.visible = false
	_you.pressed.connect(_switch_you)
	add_child(_you)
	_show_you()


func _switch_you() -> void:
	get_node(panel_path).play_as_commander(not Commander.wanted)
	_show_you()


func _show_you() -> void:
	_you.text = "You: Commander" if Commander.wanted else "You: Builder"
	_you.tooltip_text = "Click to play without a character" if Commander.wanted else "Click to be a Commander who walks around"


func _zoom_by(amount: float) -> void:
	get_viewport().get_camera_3d().zoom_by(amount)


func _toggle_music() -> void:
	_music.toggle()
	_show_music_state()


func _change_song(by: int) -> void:
	_music.change_song(by)
	_show_music_state()


func _show_music_state() -> void:
	_song.text = Music.song
	_music_button.text = "Music: On" if Music.on else "Music: Off"


## The left half: your country and color.
func _make_side() -> Control:
	var side := VBoxContainer.new()
	side.add_theme_constant_override("separation", 10)
	_label(side, "Click a country to play", 20, Color("8fe3d0"))
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	side.add_child(_scrolling(grid, 202, Team.COUNTRIES.size() > 6))
	for country in Team.COUNTRIES:
		var button := _button("")
		button.toggle_mode = true
		button.custom_minimum_size = Vector2(130, 96)
		button.pressed.connect(pick_country.bind(country))
		button.disabled = true
		button.mouse_entered.connect(_look_at.bind(country))
		grid.add_child(button)
		_countries[country] = button
		var flag := FlagIcon.new()
		flag.country = country
		flag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		flag.position = Vector2(23, 9)
		flag.size = Vector2(84, 52)
		button.add_child(flag)
		var name_label := _label(button, country, 16 if country.length() < 14 else 13, Color.WHITE)
		name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		name_label.position = Vector2(0, 66)
		name_label.size = Vector2(130, 24)
	_perk = _label(side, "", 15, Color("f3e3c3"))
	_label(side, "Your color", 20, Color("8fe3d0"))
	var row := GridContainer.new()
	row.columns = 8
	row.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	row.add_theme_constant_override("h_separation", 8)
	row.add_theme_constant_override("v_separation", 8)
	side.add_child(row)
	for color in Team.COLORS:
		var swatch := _button("")
		swatch.tooltip_text = color
		swatch.custom_minimum_size = Vector2(38, 38)
		swatch.add_theme_color_override("font_color", Color("12181d"))
		swatch.add_theme_color_override("font_hover_color", Color("12181d"))
		swatch.add_theme_stylebox_override("normal", _style(Team.COLORS[color], Color("12181d"), 2))
		swatch.add_theme_stylebox_override("hover", _style(Team.COLORS[color].lightened(0.2), Color.WHITE, 2))
		swatch.add_theme_stylebox_override("pressed", _style(Team.COLORS[color], Color.WHITE, 2))
		swatch.pressed.connect(pick_color.bind(color))
		row.add_child(swatch)
		_swatches[color] = swatch
	return side


## Puts a list in a scrolling box of this height, when it is too long to show whole.
func _scrolling(list: Control, height: float, too_long: bool) -> Control:
	if not too_long:
		return list
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = height
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_ALWAYS
	scroll.add_child(list)
	return scroll


func _button(text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE # keys keep going to the game
	button.add_theme_font_size_override("font_size", 16)
	button.add_theme_stylebox_override("normal", _style(Color("2a3640"), Color("3d4d58"), 8))
	button.add_theme_stylebox_override("hover", _style(Color("1f5b5a"), Color("8fe3d0"), 8))
	button.add_theme_stylebox_override("pressed", _style(Color("17403f"), Color("f2a07e"), 8))
	button.add_theme_stylebox_override("disabled", _style(Color("20282f"), Color("2c3740"), 8))
	return button


func _label(parent: Node, text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label


func _style(fill: Color, border: Color, margin: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(2)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(margin)
	return style
