extends Control
## Menú de inicio. También admite argumentos: `-- --host`, `-- --join=IP`, `--lag=100`.

const Duel := preload("res://client/duel.gd")
const UiTheme := preload("res://client/ui/ui_theme.gd")
const Backdrop := preload("res://client/ui/menu_backdrop.gd")

var _address := LineEdit.new()
var _lag := SpinBox.new()
static var _args_used := false


func _ready() -> void:
	theme = UiTheme.get_theme()
	var backdrop := Backdrop.new()
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 18)
	center.add_child(column)
	_title(column)

	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 420
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)

	var play := _button(box, "Jugar", 58, 24, func() -> void:
		get_tree().change_scene_to_file("res://client/city.tscn" if CharacterSave.exists() else "res://client/creator.tscn"))
	play.theme_type_variation = "PrimaryButton"
	var character := _button(box, "Personaje", 48, 19, func() -> void:
		get_tree().change_scene_to_file("res://client/creator.tscn"))
	character.add_theme_stylebox_override("normal", UiTheme.box(UiTheme.NAVY_LIGHT, UiTheme.GOLD, 10, 2))
	play.grab_focus.call_deferred()
	box.add_child(HSeparator.new())
	_button(box, "Practicar contra el bot", 38, 15, func() -> void:
		get_tree().change_scene_to_file("res://client/arena.tscn"))
	box.add_child(HSeparator.new())

	var heading := Label.new()
	heading.text = "Duelo 1 contra 1"
	heading.add_theme_color_override("font_color", UiTheme.GOLD.lightened(0.2))
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(heading)
	_button(box, "Duelo: crear partida", 38, 15, func() -> void: _duel(""))
	var join := HBoxContainer.new()
	join.add_theme_constant_override("separation", 8)
	box.add_child(join)
	_address.placeholder_text = "IP del anfitrión"
	_address.tooltip_text = "IP del anfitrión"
	_address.text = "127.0.0.1"
	_address.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_address.text_submitted.connect(func(_text: String) -> void: _duel(_address.text.strip_edges()))
	join.add_child(_address)
	var button := _button(join, "Duelo: unirse", 38, 15, func() -> void: _duel(_address.text.strip_edges()))
	button.custom_minimum_size.x = 150
	_lag.max_value = 400
	_lag.step = 10
	_lag.prefix = "Retraso simulado:"
	_lag.suffix = "ms"
	_lag.get_line_edit().add_theme_font_size_override("font_size", 13)
	box.add_child(_lag)
	if not _args_used:
		_args_used = true
		_from_args.call_deferred()


func _title(column: VBoxContainer) -> void:
	var title := Label.new()
	title.text = "PixelCombat 3D"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 58)
	title.add_theme_color_override("font_color", Color(0.97, 0.83, 0.48))
	title.add_theme_color_override("font_outline_color", Color(0.10, 0.06, 0.02))
	title.add_theme_constant_override("outline_size", 12)
	title.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	title.add_theme_constant_override("shadow_offset_y", 5)
	var bold := FontVariation.new()
	bold.base_font = UiTheme.font()
	bold.variation_embolden = 0.9
	title.add_theme_font_override("font", bold)
	column.add_child(title)


func _button(box: BoxContainer, text: String, height: int, font_size: int, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = height
	button.add_theme_font_size_override("font_size", font_size)
	button.pressed.connect(action)
	box.add_child(button)
	return button


func _duel(address: String) -> void:
	Duel.options = {"join": address, "lag": int(_lag.value)}
	get_tree().change_scene_to_file("res://client/duel.tscn")


func _from_args() -> void:
	var target: Variant = null
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--lag="):
			_lag.value = float(arg.trim_prefix("--lag="))
		elif arg == "--host":
			target = ""
		elif arg.begins_with("--join="):
			target = arg.trim_prefix("--join=")
	if target != null:
		_duel(target)
