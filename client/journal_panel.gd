extends PanelContainer
## Lo que tienes entre manos en el pueblo (tecla J): encargos aceptados o por contestar y el suceso de la plaza.

const UiTheme := preload("res://client/ui/ui_theme.gd")
const WIDTH := 420.0

var _list := VBoxContainer.new()
var _shown: Variant = null


func _ready() -> void:
	theme = UiTheme.get_theme()
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_TOP_RIGHT)
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	offset_left = -WIDTH - 14.0
	offset_right = -14.0
	offset_top = 14.0
	_list.add_theme_constant_override("separation", 8)
	add_child(_list)


## `entries` = state["town"]["jobs"]: [{title, note}].
func show_entries(entries: Array) -> void:
	if entries == _shown:
		return
	_shown = entries.duplicate(true)
	for child in _list.get_children():
		child.queue_free()
		_list.remove_child(child)
	_add("Entre manos", 18, UiTheme.GOLD)
	if entries.is_empty():
		_add("Nada pendiente. Quien tenga algo que pedirte lleva un «!».", 14, UiTheme.MUTED)
	for entry: Dictionary in entries:
		_list.add_child(HSeparator.new())
		_add(String(entry["title"]), 15, UiTheme.TEXT)
		_add(String(entry["note"]), 14, UiTheme.MUTED)
	reset_size.call_deferred()


func _add(text: String, size: int, color: Color) -> void:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = WIDTH - 40.0
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	_list.add_child(label)
