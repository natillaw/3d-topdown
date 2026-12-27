extends Control
## Barra con número y, opcionalmente, estela del daño recibido. Solo se redibuja cuando cambia.

const UiTheme := preload("res://client/ui/ui_theme.gd")
const TRAIL_DELAY := 0.45

var color := UiTheme.HEALTH
var trail := false
var caption := ""  # texto fijo a la izquierda
var suffix := ""  # p. ej. "%"
var show_max := true

var _value := 0.0
var _max := 1.0
var _shown := -1.0  # fracción de la estela
var _hold := 0.0
var _back := UiTheme.box(Color(0.015, 0.022, 0.045, 0.95), Color(0, 0, 0, 0.9), 5)


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(false)


func set_value(value: float, maximum: float) -> void:
	maximum = maxf(maximum, 1.0)
	value = clampf(value, 0.0, maximum)
	if is_equal_approx(value, _value) and is_equal_approx(maximum, _max) and _shown >= 0.0:
		return
	var ratio := value / maximum
	if trail and _shown >= 0.0 and value < _value:
		_hold = TRAIL_DELAY
		set_process(true)
	elif not trail or _shown < 0.0 or ratio > _shown:
		_shown = ratio
	_value = value
	_max = maximum
	queue_redraw()


## Olvida la estela (cambio de objetivo).
func reset() -> void:
	_shown = -1.0
	set_process(false)


func _process(delta: float) -> void:
	_hold -= delta
	if _hold > 0.0:
		return
	_shown = move_toward(_shown, _value / _max, delta * 0.55)
	queue_redraw()
	if is_equal_approx(_shown, _value / _max):
		set_process(false)


func _draw() -> void:
	draw_style_box(_back, Rect2(Vector2.ZERO, size))
	var inner := Rect2(Vector2.ONE * 2.0, size - Vector2.ONE * 4.0)
	if trail and _shown > _value / _max:
		draw_rect(Rect2(inner.position, Vector2(inner.size.x * _shown, inner.size.y)), Color(1.0, 0.86, 0.55, 0.9))
	var width := inner.size.x * _value / _max
	if width > 0.0:
		draw_rect(Rect2(inner.position, Vector2(width, inner.size.y)), color)
		draw_rect(Rect2(inner.position, Vector2(width, inner.size.y * 0.42)), Color(1, 1, 1, 0.14))
		draw_rect(Rect2(inner.position + Vector2(0, inner.size.y * 0.78), Vector2(width, inner.size.y * 0.22)), Color(0, 0, 0, 0.22))
	var baseline := size.y / 2.0 + 4.5
	var number := "%d" % ceili(_value)
	if show_max:
		number += " / %d" % ceili(_max)
	number += suffix
	if caption.is_empty():
		UiTheme.text(self, Vector2(0, baseline), number, 13, UiTheme.TEXT, HORIZONTAL_ALIGNMENT_CENTER, size.x)
	else:
		UiTheme.text(self, Vector2(8, baseline), caption)
		UiTheme.text(self, Vector2(0, baseline), number, 13, UiTheme.TEXT, HORIZONTAL_ALIGNMENT_RIGHT, size.x - 8)
