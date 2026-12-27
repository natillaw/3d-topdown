extends Control
## Aviso en forma de píldora, centrado en su posición. Con `arrow` -1/1 apunta a un lado.

const UiTheme := preload("res://client/ui/ui_theme.gd")

var font_size := 20
var fill := UiTheme.NAVY
var border := UiTheme.GOLD_DIM
var arrow := 0

var _text := ""


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func show_text(what: String, side := 0) -> void:
	visible = not what.is_empty()
	if what == _text and side == arrow:
		return
	_text = what
	arrow = side
	queue_redraw()


func _draw() -> void:
	var width := UiTheme.font().get_string_size(_text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x + 40.0
	var height := font_size + 18.0
	var rect := Rect2(-width / 2.0, -height / 2.0, width, height)
	draw_style_box(UiTheme.box(fill, border, int(height / 2.0), 2 if arrow != 0 else 1), rect)
	UiTheme.text(self, Vector2(rect.position.x, font_size * 0.36), _text, font_size, UiTheme.TEXT,
			HORIZONTAL_ALIGNMENT_CENTER, width)
	if arrow != 0:
		var base := arrow * (width / 2.0 + 8.0)
		var points := PackedVector2Array([Vector2(base, -height / 2.0), Vector2(base + arrow * 22.0, 0), Vector2(base, height / 2.0)])
		draw_colored_polygon(points, border)
