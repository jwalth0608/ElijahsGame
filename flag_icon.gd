extends Control
## Draws the flag of one of the countries in team_style.gd.

const Team := preload("res://team_style.gd")

var country := "Marisol":
	set(value):
		country = value
		queue_redraw()


static var _pictures := {}


## A real flag from flags/, read straight from the file so it needs no importing.
static func picture(code: String) -> Texture2D:
	if not _pictures.has(code):
		var image := Image.new()
		var bytes := FileAccess.get_file_as_bytes("res://flags/%s.png" % code)
		if bytes.is_empty() or image.load_png_from_buffer(bytes) != OK:
			_pictures[code] = null
		else:
			image.generate_mipmaps()
			_pictures[code] = ImageTexture.create_from_image(image)
	return _pictures[code]


func _draw() -> void:
	var real: Texture2D = picture(Team.COUNTRIES[country].flag) if Team.COUNTRIES[country].has("flag") else null
	if real:
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		# As big as fits, without stretching it.
		var fit := real.get_size() * minf(size.x / real.get_width(), size.y / real.get_height())
		var box := Rect2((size - fit) / 2.0, fit)
		draw_texture_rect(real, box, false)
		if Team.COUNTRIES[country].flag != "np": # Nepal's is not a rectangle
			draw_rect(box, Color("12181d"), false, 1.0)
		return
	var main: Color = Team.COUNTRIES[country].main
	var second: Color = Team.COUNTRIES[country].second
	var w := size.x
	var h := size.y
	draw_rect(Rect2(Vector2.ZERO, size), main)
	match country:
		"Marisol": # two stepped waves
			for row in 2:
				for i in 6:
					var lift := 0.08 if i % 2 == 0 else 0.0
					draw_rect(Rect2(w * i / 6.0, h * (0.5 + row * 0.24 - lift), w / 6.0 + 0.5, h * 0.1), second)
			draw_rect(Rect2(w * 0.14, h * 0.14, w * 0.14, h * 0.2), second)
		"Brackenfell": # a blocky tree
			draw_rect(Rect2(w * 0.46, h * 0.6, w * 0.08, h * 0.26), second)
			for i in 3:
				var wide := w * (0.16 + i * 0.13)
				draw_rect(Rect2((w - wide) / 2.0, h * (0.14 + i * 0.17), wide, h * 0.13), second)
		"Ironmoor": # an anvil on stairs
			for i in 3:
				draw_rect(Rect2(0, h * (0.82 - i * 0.12), w * (0.5 - i * 0.16), h * (0.18 + i * 0.12)), main.darkened(0.35))
			draw_rect(Rect2(w * 0.42, h * 0.28, w * 0.42, h * 0.16), second)
			draw_rect(Rect2(w * 0.55, h * 0.44, w * 0.16, h * 0.16), second)
			draw_rect(Rect2(w * 0.48, h * 0.6, w * 0.3, h * 0.12), second)
		"Solvane": # half a sun with square rays
			for i in 5:
				var way := Vector2.LEFT.rotated(PI * i / 4.0)
				var at := Vector2(w / 2.0, h * 0.86) + way * h * 0.56
				draw_rect(Rect2(at - Vector2.ONE * h * 0.06, Vector2.ONE * h * 0.12), second)
			var half := PackedVector2Array()
			for i in 13:
				half.append(Vector2(w / 2.0, h * 0.86) + Vector2.LEFT.rotated(PI * i / 12.0) * h * 0.36)
			draw_colored_polygon(half, second)
		"Russia": # white, blue and red stripes
			draw_rect(Rect2(0, h / 3.0, w, h / 3.0), second)
			draw_rect(Rect2(0, h * 2.0 / 3.0, w, h / 3.0), Color("d0312d"))
		_: # from a mod: a band with a block on it
			draw_rect(Rect2(0, h * 0.38, w, h * 0.24), second)
			draw_rect(Rect2(w * 0.36, h * 0.2, w * 0.28, h * 0.6), second)
			draw_rect(Rect2(w * 0.43, h * 0.34, w * 0.14, h * 0.32), main)
	draw_rect(Rect2(Vector2.ZERO, size), Color("12181d"), false, 2.0)
