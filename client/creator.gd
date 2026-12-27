extends "res://tools/preview_lowpoly.gd"
## Creador de personaje: nombre y aspecto (se empieza sin armadura). Guarda y entra en la ciudad.
## Reutiliza la escena, el giro y el zoom del visor de modelos.

const CITY := "res://client/city.tscn"
const MENU := "res://client/menu.tscn"
const UiTheme := preload("res://client/ui/ui_theme.gd")
## Nombres en pantalla de las opciones que no basta con poner en mayúscula.
const LABELS := {"sin": "Sin barba", "mono": "Moño", "media": "Media melena"}

var _name := LineEdit.new()
var _sex: Dictionary = {}
var _beard_arrows: Array[Button] = []


func _ready() -> void:
	_scene()
	var data := CharacterSave.load_character()
	hero = _spawn(data["sex"])
	CharacterSave.apply(hero, data)
	_aim()
	_build_panel(data)


func _build_panel(data: Dictionary) -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var panel := PanelContainer.new()
	panel.theme = UiTheme.get_theme()
	panel.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.offset_left = 24
	panel.offset_right = 394
	layer.add_child(panel)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 12)
	panel.add_child(list)

	var title := Label.new()
	title.text = "Tu personaje"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", UiTheme.GOLD.lightened(0.25))
	list.add_child(title)
	list.add_child(HSeparator.new())

	_name.text = data["name"]
	_name.max_length = 18
	_name.placeholder_text = "Nombre"
	_name.custom_minimum_size.x = 234
	_row(list, "Nombre").add_child(_name)
	_sex_buttons(_row(list, "Género"), data["sex"])
	_selector(list, "Cara", LowpolyCharacter.FACES, hero.face, func(v: String) -> void: hero.face = v)
	_selector(list, "Pelo", LowpolyCharacter.HAIRS, hero.hair, func(v: String) -> void: hero.hair = v)
	beard_option = _selector(list, "Barba", LowpolyCharacter.BEARDS, hero.beard, func(v: String) -> void: hero.beard = v)
	_update_beard()
	_color_choice(list, "Piel", SKINS, hero.skin, func(c: Color) -> void: hero.skin = c)
	_color_choice(list, "Color de pelo", HAIR_COLORS, hero.hair_color, func(c: Color) -> void: hero.hair_color = c)
	_color_choice(list, "Ojos", EYES, hero.eye_color, func(c: Color) -> void: hero.eye_color = c)

	list.add_child(HSeparator.new())
	var enter := _button(list, "Guardar y entrar a la ciudad", func() -> void:
		save()
		get_tree().change_scene_to_file(CITY))
	enter.theme_type_variation = "PrimaryButton"
	enter.custom_minimum_size.y = 48
	enter.add_theme_font_size_override("font_size", 18)
	_button(list, "Volver", func() -> void: get_tree().change_scene_to_file(MENU))

	var hint := PanelContainer.new()
	hint.add_theme_stylebox_override("panel", UiTheme.box(Color(UiTheme.NAVY, 0.8), UiTheme.GOLD_DIM, 14, 1, 14.0))
	hint.theme = UiTheme.get_theme()
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint.position = Vector2(996, 674)
	hint.custom_minimum_size.x = 260
	layer.add_child(hint)
	var text := Label.new()
	text.text = "Arrastra para girar · Rueda: acercar"
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.add_theme_font_size_override("font_size", 13)
	hint.add_child(text)


## Fila con el título a la izquierda; el control se añade a la fila devuelta.
func _row(list: VBoxContainer, title: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	list.add_child(row)
	var label := Label.new()
	label.text = title
	label.custom_minimum_size.x = 100
	label.add_theme_color_override("font_color", UiTheme.MUTED)
	row.add_child(label)
	return row


func _sex_buttons(row: HBoxContainer, current: String) -> void:
	var group := ButtonGroup.new()
	for spec: Array in [["male", "Hombre"], ["female", "Mujer"]]:
		var button := Button.new()
		button.text = spec[1]
		button.toggle_mode = true
		button.button_group = group
		button.button_pressed = spec[0] == current
		button.custom_minimum_size = Vector2(104, 36)
		button.pressed.connect(func() -> void:
			if hero.sex != spec[0]:
				_set_sex(spec[0]))
		row.add_child(button)
		_sex[spec[0]] = button


## La mujer no lleva barba: además de la lista se apagan sus flechas.
func _set_sex(sex: String) -> void:
	super(sex)
	_update_beard()
	if _sex.has(sex):
		(_sex[sex] as Button).set_pressed_no_signal(true)
		(_sex["male" if sex == "female" else "female"] as Button).set_pressed_no_signal(false)


func _update_beard() -> void:
	beard_option.disabled = hero.sex == "female"
	for arrow: Button in _beard_arrows:
		arrow.disabled = beard_option.disabled


## Lista con flechas para pasar de una opción a otra.
func _selector(list: VBoxContainer, title: String, values: Array, current: String, apply: Callable) -> OptionButton:
	var row := _row(list, title)
	var option := OptionButton.new()
	for v: String in values:
		option.add_item(String(LABELS.get(v, v.capitalize())))
	option.selected = values.find(current)
	option.alignment = HORIZONTAL_ALIGNMENT_CENTER
	option.custom_minimum_size = Vector2(150, 36)
	option.fit_to_longest_item = false
	option.item_selected.connect(func(i: int) -> void:
		apply.call(values[i])
		hero.refresh())
	for step: int in [-1, 1]:
		var arrow := Button.new()
		arrow.text = "‹" if step < 0 else "›"
		arrow.custom_minimum_size = Vector2(36, 36)
		arrow.add_theme_font_size_override("font_size", 20)
		for state: String in ["normal", "hover", "pressed", "disabled"]:
			var style := (UiTheme.get_theme().get_stylebox(state, "Button") as StyleBoxFlat).duplicate() as StyleBoxFlat
			style.content_margin_left = 4
			style.content_margin_right = 4
			style.content_margin_top = 0
			style.content_margin_bottom = 3
			arrow.add_theme_stylebox_override(state, style)
		arrow.pressed.connect(func() -> void:
			var next := posmod(option.selected + step, values.size())
			option.select(next)
			option.item_selected.emit(next))
		row.add_child(arrow)
		if title == "Barba":
			_beard_arrows.append(arrow)
		if step < 0:
			row.add_child(option)
	return option


## Muestras de color; marca la más parecida al color guardado.
func _color_choice(list: VBoxContainer, title: String, colors: Dictionary, current: Color, apply: Callable) -> void:
	var best := ""
	var distance := INF
	for key: String in colors:
		var c: Color = colors[key]
		var d := Vector3(c.r - current.r, c.g - current.g, c.b - current.b).length()
		if d < distance:
			distance = d
			best = key
	var row := _row(list, title)
	var group := ButtonGroup.new()
	for key: String in colors:
		var color: Color = colors[key]
		var swatch := Button.new()
		swatch.toggle_mode = true
		swatch.button_group = group
		swatch.button_pressed = key == best
		swatch.tooltip_text = key
		swatch.custom_minimum_size = Vector2(38, 36)
		var plain := UiTheme.box(color, Color(0, 0, 0, 0.7), 9, 2)
		var chosen := UiTheme.box(color, Color(1.0, 0.90, 0.55), 9, 4)
		swatch.add_theme_stylebox_override("normal", plain)
		swatch.add_theme_stylebox_override("hover", UiTheme.box(color, UiTheme.TEXT, 9, 2))
		swatch.add_theme_stylebox_override("pressed", chosen)
		swatch.add_theme_stylebox_override("hover_pressed", chosen)
		swatch.pressed.connect(func() -> void:
			apply.call(color)
			hero.refresh())
		row.add_child(swatch)


func _button(list: VBoxContainer, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = 38
	button.pressed.connect(action)
	list.add_child(button)
	return button


func save() -> void:
	var called := _name.text.strip_edges()
	CharacterSave.save_character({
		"name": called if not called.is_empty() else CharacterSave.DEFAULT["name"],
		"sex": hero.sex, "face": hero.face, "hair": hero.hair, "beard": hero.beard,
		"skin": hero.skin.to_html(false), "hair_color": hero.hair_color.to_html(false),
		"eye_color": hero.eye_color.to_html(false), "gear": hero.gear.keys(),
	})
