extends CenterContainer
## First thing after the loading screen: One Player or Online. Online lets you open a
## game for a friend, or join theirs. game_menu.gd shows it and lends its button style.

signal ready_to_set_up ## Go on to choosing your country and the bots.

const Online := preload("res://online.gd")
const Mods := preload("res://mods.gd")
const ModsScreen := preload("res://mods_screen.gd")

var menu: Node
var solo_button: Button
var online_button: Button
var mods_button: Button
var mods_page: ModsScreen
var host_button: Button
var join_button: Button
var address: LineEdit

var _hint: Label
var _front: Control
var _online_page: Control


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", menu._style(Color("1b232b"), Color("1f7a78"), 28))
	add_child(card)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	card.add_child(column)
	menu._label(column, menu.TITLE, 42, Color("f2a07e"))
	_hint = menu._label(column, "", 16, Color("f3e3c3"))
	_hint.custom_minimum_size = Vector2(460, 0)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	_front = _page(column)
	solo_button = _big(_front, "One Player\nJust you against the bots")
	solo_button.pressed.connect(func(): ready_to_set_up.emit())
	online_button = _big(_front, "Online\nTeam up with friends against the bots")
	online_button.pressed.connect(_show_online)

	mods_button = _big(_front, "")
	mods_button.pressed.connect(_show_mods)
	mods_page = ModsScreen.new()
	mods_page.menu = menu
	mods_page.closed.connect(_show_front)
	column.add_child(mods_page)

	_online_page = _page(column)
	host_button = _big(_online_page, "Open a game\nUp to %d friends join you" % Online.MAX_FRIENDS)
	host_button.pressed.connect(_host)
	menu._label(_online_page, "or type your friend's address:", 15, Color("a9bac4"))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_online_page.add_child(row)
	address = LineEdit.new()
	address.placeholder_text = "192.168.1.20"
	address.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	address.add_theme_font_size_override("font_size", 20)
	address.text_submitted.connect(func(_text): _join())
	row.add_child(address)
	join_button = menu._button("Join")
	join_button.custom_minimum_size = Vector2(110, 46)
	join_button.pressed.connect(_join)
	row.add_child(join_button)
	var back: Button = menu._button("Back")
	back.custom_minimum_size.y = 40
	back.pressed.connect(_back)
	_online_page.add_child(back)
	_show_front()


func _show_front() -> void:
	mods_page.visible = false
	var on := Mods.count_on()
	mods_button.text = "Mods\n" + ("Add new countries, units and more" if on == 0 else "%d turned on" % on)
	_front.visible = true
	_online_page.visible = false
	var note: String = get_tree().root.get_meta("online_note", "")
	get_tree().root.set_meta("online_note", "")
	_hint.text = note if note != "" else "How do you want to play?"


func _show_mods() -> void:
	_front.visible = false
	mods_page.visible = true
	_hint.text = "Switch a mod on, or paste a link to download one."


func _show_online() -> void:
	_front.visible = false
	_online_page.visible = true
	_hint.text = "Every computer needs this game and the same Wi-Fi."


func _host() -> void:
	var online := Online.open(get_tree())
	var problem: String = online.host()
	if problem != "":
		_close(online, problem)
		return
	ready_to_set_up.emit()


func _join() -> void:
	if join_button.disabled:
		return
	var online := Online.open(get_tree())
	var problem: String = online.join(address.text.strip_edges())
	if problem != "":
		_close(online, problem)
		return
	host_button.disabled = true
	join_button.disabled = true
	_hint.text = "Looking for your friend's game..."
	online.changed.connect(func(): _hint.text = "Connected! Waiting for your friend to start the game...")


func _close(online: Node, problem: String) -> void:
	online.name = "OldOnline"
	online.queue_free()
	_hint.text = problem


func _back() -> void:
	var online := Online.find(get_tree())
	if online:
		online.leave()
	else:
		_show_front()


func _page(parent: Node) -> VBoxContainer:
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 12)
	parent.add_child(page)
	return page


func _big(parent: Node, text: String) -> Button:
	var button: Button = menu._button(text)
	button.custom_minimum_size = Vector2(460, 84)
	button.add_theme_font_size_override("font_size", 20)
	parent.add_child(button)
	return button
