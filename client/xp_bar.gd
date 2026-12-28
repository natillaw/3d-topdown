extends Control
## Barra de nivel y experiencia, para el HUD y la pantalla de inventario. `show_xp(nivel, xp, xp_siguiente)`.

const UiTheme := preload("res://client/ui/ui_theme.gd")

var _level := 1
var _xp := 0
var _next := 0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(260, 20)
	size = custom_minimum_size


func show_xp(level: int, xp: int, next: int) -> void:
	if level == _level and xp == _xp and next == _next:
		return
	_level = level
	_xp = xp
	_next = next
	queue_redraw()


func _draw() -> void:
	var label := "Nivel %d" % _level
	UiTheme.text(self, Vector2(0, size.y - 5), label, 16, UiTheme.GOLD)
	var bar := Rect2(78, 3, size.x - 78, size.y - 6)
	draw_style_box(UiTheme.box(UiTheme.NAVY_DARK, UiTheme.GOLD_DIM, 5), bar)
	var part := 1.0 if _next <= 0 else clampf(float(_xp) / _next, 0.0, 1.0)
	if part > 0.0:
		draw_rect(Rect2(bar.position + Vector2(2, 2), Vector2((bar.size.x - 4) * part, bar.size.y - 4)), UiTheme.GOLD.darkened(0.25))
	var amount := "Nivel máximo" if _next <= 0 else "%d / %d XP" % [_xp, _next]
	UiTheme.text(self, Vector2(bar.position.x, size.y - 6), amount, 11, UiTheme.TEXT, HORIZONTAL_ALIGNMENT_CENTER, bar.size.x)
