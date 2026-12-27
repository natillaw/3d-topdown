extends PanelContainer
## Cuadro de diálogo abajo y centrado: nombre de quien habla y texto.
## say(nombre, texto) lo muestra; close() lo oculta; emite `advanced` al hacer clic encima.
## El padre decide con qué tecla se avanza. Añadirlo dentro de un CanvasLayer.

signal advanced

const UiTheme := preload("res://client/ui/ui_theme.gd")
const WIDTH := 720.0

var hint := "E o clic para continuar":
	set(v):
		hint = v
		_hint.text = v

var _speaker := Label.new()
var _text := Label.new()
var _hint := Label.new()


func _init() -> void:
	theme = UiTheme.get_theme()
	visible = false
	custom_minimum_size = Vector2(WIDTH, 0)
	set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	offset_left = -WIDTH / 2.0
	offset_right = WIDTH / 2.0
	offset_top = -28
	offset_bottom = -28
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 6)
	add_child(list)
	_speaker.add_theme_font_size_override("font_size", 19)
	_speaker.add_theme_color_override("font_color", UiTheme.GOLD.lightened(0.15))
	list.add_child(_speaker)
	list.add_child(HSeparator.new())
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.add_theme_font_size_override("font_size", 17)
	_text.custom_minimum_size = Vector2(WIDTH - 40, 52)
	list.add_child(_text)
	_hint.text = hint
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hint.add_theme_font_size_override("font_size", 13)
	_hint.add_theme_color_override("font_color", UiTheme.MUTED)
	list.add_child(_hint)


func say(speaker: String, text: String) -> void:
	_speaker.text = speaker
	_text.text = text
	visible = true
	reset_size.call_deferred()


func close() -> void:
	visible = false


func is_open() -> bool:
	return visible


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		advanced.emit()
