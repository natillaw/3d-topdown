extends PanelContainer
## El cuadro de diálogo de la ciudad: quién habla, qué dice y, si hay algo que decidir, sus 2 o 3 respuestas
## (clic o teclas 1, 2 y 3). Solo dibuja lo que manda el servidor y avisa de la respuesta elegida.

signal chosen(index: int)

const WIDTH := 700.0
const GOLD := Color(1.0, 0.82, 0.4)

var _speaker := Label.new()
var _line := Label.new()
var _answers := VBoxContainer.new()


func _init() -> void:
	visible = false
	custom_minimum_size = Vector2(WIDTH, 100)
	# Pegado abajo y centrado: crece hacia arriba según las respuestas.
	set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	offset_left = -WIDTH * 0.5
	offset_right = WIDTH * 0.5
	offset_top = -16.0
	offset_bottom = -16.0
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_theme_stylebox_override("panel", _box(Color(0.09, 0.07, 0.06, 0.94), Color(0.55, 0.42, 0.22), 14.0))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	add_child(box)
	_speaker.add_theme_color_override("font_color", GOLD)
	_speaker.add_theme_font_size_override("font_size", 18)
	box.add_child(_speaker)
	_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_line.custom_minimum_size.x = WIDTH - 30.0
	_line.add_theme_font_size_override("font_size", 18)
	box.add_child(_line)
	_answers.add_theme_constant_override("separation", 4)
	box.add_child(_answers)


func show_talk(who: String, line: String, options: Array) -> void:
	_speaker.text = who
	_line.text = line
	for old in _answers.get_children():
		_answers.remove_child(old)
		old.queue_free()
	for i in options.size():
		var button := Button.new()
		button.text = "%d · %s" % [i + 1, options[i]]
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.focus_mode = Control.FOCUS_NONE  # las teclas de moverse no deben pulsarlo
		button.add_theme_font_size_override("font_size", 16)
		button.add_theme_stylebox_override("normal", _box(Color(0.2, 0.16, 0.12), Color(0.35, 0.28, 0.18), 6.0))
		button.add_theme_stylebox_override("hover", _box(Color(0.34, 0.26, 0.15), GOLD, 6.0))
		button.add_theme_stylebox_override("pressed", _box(Color(0.45, 0.33, 0.16), GOLD, 6.0))
		button.pressed.connect(_pick.bind(i))
		_answers.add_child(button)
	visible = true
	reset_size()


func _pick(index: int) -> void:
	for button: Button in _answers.get_children():
		button.disabled = true  # una sola respuesta por pregunta
	chosen.emit(index)


func _unhandled_key_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not event.is_pressed() or event.is_echo():
		return
	var index := (event as InputEventKey).physical_keycode - KEY_1
	if index >= 0 and index < _answers.get_child_count() and not (_answers.get_child(index) as Button).disabled:
		_pick(index)
		get_viewport().set_input_as_handled()


static func _box(fill: Color, edge: Color, margin: float) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = edge
	box.set_border_width_all(2)
	box.set_corner_radius_all(8)
	box.set_content_margin_all(margin)
	return box
