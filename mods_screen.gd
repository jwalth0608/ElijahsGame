extends VBoxContainer
## The Mods page of the start screen: download a mod from a link, switch mods on and
## off, or remove them. start_screen.gd shows it.

signal closed

const Mods := preload("res://mods.gd")

var menu: Node
var link: LineEdit
var download_button: Button
var status: Label
var done_button: Button
var rows := {} ## file name -> its On/Off button

var _list: VBoxContainer
var _web: HTTPRequest
var _changed := false


func _ready() -> void:
	add_theme_constant_override("separation", 10)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	add_child(row)
	link = LineEdit.new()
	link.placeholder_text = "Paste a mod link: https://..."
	link.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	link.add_theme_font_size_override("font_size", 16)
	link.text_submitted.connect(func(_text): download())
	row.add_child(link)
	download_button = menu._button("Download")
	download_button.custom_minimum_size = Vector2(120, 44)
	download_button.pressed.connect(download)
	row.add_child(download_button)
	status = menu._label(self, "", 15, Color("8fe3d0"))
	status.custom_minimum_size = Vector2(540, 0)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(540, 226)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 8)
	scroll.add_child(_list)

	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 10)
	add_child(bottom)
	var folder: Button = menu._button("Open mods folder")
	folder.pressed.connect(func(): OS.shell_open(ProjectSettings.globalize_path(Mods.FOLDER)))
	bottom.add_child(folder)
	done_button = menu._button("Done")
	done_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	done_button.custom_minimum_size.y = 42
	done_button.pressed.connect(_finish)
	bottom.add_child(done_button)

	_web = HTTPRequest.new()
	_web.body_size_limit = Mods.MAX_BYTES
	_web.timeout = 15.0
	_web.max_redirects = 4
	_web.request_completed.connect(_on_downloaded)
	add_child(_web)
	refresh()


func refresh() -> void:
	for child in _list.get_children():
		child.queue_free()
	rows.clear()
	for mod in Mods.list():
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		_list.add_child(row)
		var switch: Button = menu._button("On" if mod.on else "Off")
		switch.custom_minimum_size = Vector2(64, 46)
		switch.toggle_mode = true
		switch.button_pressed = mod.on
		switch.disabled = mod.problem != ""
		switch.toggled.connect(_switch.bind(mod.file))
		row.add_child(switch)
		rows[mod.file] = switch
		var words := VBoxContainer.new()
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		words.add_theme_constant_override("separation", 0)
		row.add_child(words)
		var about: String = mod.about if mod.problem == "" else mod.problem
		for line in [[mod.name, 17, Color.WHITE], [about, 13, Color("a9bac4") if mod.problem == "" else Color("ff9a8a")]]:
			var label: Label = menu._label(words, line[0], line[1], line[2])
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			label.clip_text = true
		var trash: Button = menu._button("Remove")
		trash.pressed.connect(_remove.bind(mod.file, mod.name))
		row.add_child(trash)


func download() -> void:
	if download_button.disabled:
		return
	var address := link.text.strip_edges()
	# A page on GitHub shows the file inside a website, so ask for the plain file.
	if address.begins_with("https://github.com/"):
		address = address.replace("https://github.com/", "https://raw.githubusercontent.com/").replace("/blob/", "/")
	var local := address.begins_with("http://127.0.0.1:") # only for testing on this computer
	if not address.begins_with("https://") and not local:
		_tell("A mod link starts with https://", true)
		return
	if _web.request(address) != OK:
		_tell("That link does not work.", true)
		return
	download_button.disabled = true
	_tell("Downloading...")


func _on_downloaded(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	download_button.disabled = false
	if result == HTTPRequest.RESULT_BODY_SIZE_LIMIT_EXCEEDED:
		_tell("That file is too big to be a mod.", true)
		return
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		_tell("Could not download that. Check the link and your internet.", true)
		return
	var text := body.get_string_from_utf8()
	var problem := Mods.add(text)
	if problem != "":
		_tell(problem, true)
		return
	_changed = true
	link.text = ""
	_tell("Got it! %s is on." % Mods.read(text).name)
	refresh()


func _switch(on: bool, file: String) -> void:
	if on and Mods.count_on() >= Mods.MAX_ON:
		_tell("You can have %d mods on at once." % Mods.MAX_ON, true)
		refresh()
		return
	Mods.turn(file, on)
	_changed = true
	rows[file].text = "On" if on else "Off"


func _remove(file: String, title: String) -> void:
	Mods.remove(file)
	_changed = true
	_tell("%s is in your recycle bin." % title)
	refresh()


func _finish() -> void:
	if _changed: # load the island again with the new mods
		get_tree().paused = false
		get_tree().reload_current_scene()
	else:
		closed.emit()


func _tell(text: String, bad := false) -> void:
	status.text = text
	status.add_theme_color_override("font_color", Color("ff9a8a") if bad else Color("8fe3d0"))
