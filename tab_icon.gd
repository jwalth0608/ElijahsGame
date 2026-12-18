extends Control
## Draws the picture on a build panel tab: "build", "defend", "people" or "drive".

var kind := "build"
var color := Color("f3e3c3")


func _draw() -> void:
	var c := size / 2.0
	match kind:
		"build": # a house
			draw_colored_polygon([c + Vector2(-14, 0), c + Vector2(0, -13), c + Vector2(14, 0)], color)
			draw_rect(Rect2(c + Vector2(-10, 0), Vector2(7, 11)), color)
			draw_rect(Rect2(c + Vector2(3, 0), Vector2(7, 11)), color)
			draw_rect(Rect2(c + Vector2(-3, 0), Vector2(6, 4)), color)
		"defend": # a shield with a lighter half
			var left := [c + Vector2(0, -14), c + Vector2(-12, -9), c + Vector2(-11, 3), c + Vector2(0, 14)]
			var right := [c + Vector2(0, -14), c + Vector2(12, -9), c + Vector2(11, 3), c + Vector2(0, 14)]
			draw_colored_polygon(left, color)
			draw_colored_polygon(right, color.darkened(0.3))
		"people": # two people, one behind the other
			_person(c + Vector2(6, -2), color.darkened(0.35))
			_person(c + Vector2(-4, 1), color)
		"drive": # a tank from the side
			draw_rect(Rect2(c + Vector2(-14, 2), Vector2(28, 8)), color)
			draw_rect(Rect2(c + Vector2(-7, -6), Vector2(13, 7)), color)
			draw_rect(Rect2(c + Vector2(6, -4), Vector2(10, 3)), color)


func _person(at: Vector2, tone: Color) -> void:
	draw_circle(at + Vector2(0, -7), 4.5, tone)
	draw_colored_polygon([at + Vector2(-4, -1), at + Vector2(4, -1), at + Vector2(8, 11), at + Vector2(-8, 11)], tone)
