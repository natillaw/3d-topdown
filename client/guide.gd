extends Control
## Para quien acaba de llegar: la flecha y el rótulo hacia la Torre mientras haya un objetivo, y la tarjeta
## de controles la primera vez. Solo dibuja; el objetivo lo manda el servidor (state["objective"]).

signal closed

const UiTheme := preload("res://client/ui/ui_theme.gd")
const PX := 1.0 / 40.0
const MARGIN := Rect2(90, 120, 1100, 500)  # por donde puede ir la flecha sin pisar el HUD ni el diálogo

var camera: Camera3D
var _goal: Dictionary = {}
var _card: PanelContainer
var _text: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/welcome.json"))


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2(1280, 720)


func show_objective(goal: Dictionary) -> void:
	_goal = goal
	queue_redraw()


func show_controls() -> void:
	_card = PanelContainer.new()
	_card.theme = UiTheme.get_theme()
	_card.position = Vector2(14, 148)
	add_child(_card)
	var list := VBoxContainer.new()
	_card.add_child(list)
	var title := Label.new()
	title.text = _text["controls_title"]
	title.add_theme_color_override("font_color", UiTheme.GOLD)
	list.add_child(title)
	for line: String in _text["controls"]:
		var label := Label.new()
		label.text = line
		label.add_theme_font_size_override("font_size", 14)
		list.add_child(label)
	var button := Button.new()
	button.text = _text["close"]
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(func() -> void:
		_card.queue_free()
		_card = null
		closed.emit())
	list.add_child(button)


func _draw() -> void:
	if _goal.is_empty() or camera == null:
		return
	var font := get_theme_default_font()
	_outlined(font, Vector2(14, 100), _goal["text"], 15)
	var foot := Vector3(_goal["at"][0] * PX, 2.6, _goal["at"][1] * PX)
	var at := camera.unproject_position(foot)
	var tip := at
	var way := Vector2.DOWN
	if not MARGIN.has_point(at):  # fuera de la vista: en el borde, señalando hacia allí
		var centre := MARGIN.get_center()
		way = (at - centre).normalized()
		var reach := minf(MARGIN.size.x * 0.5 / maxf(absf(way.x), 0.001), MARGIN.size.y * 0.5 / maxf(absf(way.y), 0.001))
		tip = centre + way * reach
	tip += way * 5.0 * sin(Time.get_ticks_msec() / 200.0)
	var side := way.orthogonal() * 13.0
	var points := PackedVector2Array([tip, tip - way * 24.0 + side, tip - way * 24.0 - side])
	draw_colored_polygon(points, UiTheme.GOLD)
	draw_polyline(PackedVector2Array([points[0], points[1], points[2], points[0]]), Color("101018"), 2.0, true)
	_outlined(font, tip - way * 46.0 + Vector2(-24, 6), "Torre", 18)


func _outlined(font: Font, at: Vector2, text: String, size_px: int) -> void:
	draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, 5, Color("101018"))
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, UiTheme.GOLD)
