extends "res://tools/preview_lowpoly.gd"
## Creador de personaje: nombre y aspecto (se empieza sin armadura). Guarda y entra en la ciudad.
## Reutiliza la escena, el giro y el zoom del visor de modelos.

const CITY := "res://client/city.tscn"
const MENU := "res://client/menu.tscn"

var _name := LineEdit.new()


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
	panel.position = Vector2(16, 16)
	layer.add_child(panel)
	var list := VBoxContainer.new()
	panel.add_child(list)

	_name.text = data["name"]
	_name.max_length = 18
	_name.placeholder_text = "Nombre"
	list.add_child(_name)
	_choice(list, "Género", ["Hombre", "Mujer"], "Mujer" if data["sex"] == "female" else "Hombre",
			func(v: String) -> void: _set_sex("female" if v == "Mujer" else "male"))
	_choice(list, "Cara", LowpolyCharacter.FACES, hero.face, func(v: String) -> void: hero.face = v)
	_choice(list, "Pelo", LowpolyCharacter.HAIRS, hero.hair, func(v: String) -> void: hero.hair = v)
	beard_option = _choice(list, "Barba", LowpolyCharacter.BEARDS, hero.beard, func(v: String) -> void: hero.beard = v)
	beard_option.disabled = data["sex"] == "female"
	_color_choice(list, "Piel", SKINS, hero.skin, func(c: Color) -> void: hero.skin = c)
	_color_choice(list, "Color de pelo", HAIR_COLORS, hero.hair_color, func(c: Color) -> void: hero.hair_color = c)
	_color_choice(list, "Ojos", EYES, hero.eye_color, func(c: Color) -> void: hero.eye_color = c)

	list.add_child(HSeparator.new())
	_button(list, "Guardar y entrar a la ciudad", func() -> void:
		save()
		get_tree().change_scene_to_file(CITY))
	_button(list, "Volver", func() -> void: get_tree().change_scene_to_file(MENU))


## Lista de colores con nombre; marca el más parecido al guardado.
func _color_choice(list: VBoxContainer, title: String, colors: Dictionary, current: Color, apply: Callable) -> void:
	var best := ""
	var distance := INF
	for key: String in colors:
		var c: Color = colors[key]
		var d := Vector3(c.r - current.r, c.g - current.g, c.b - current.b).length()
		if d < distance:
			distance = d
			best = key
	_choice(list, title, colors.keys(), best, func(v: String) -> void: apply.call(colors[v]))


func _button(list: VBoxContainer, text: String, action: Callable) -> void:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = 36
	button.pressed.connect(action)
	list.add_child(button)


func save() -> void:
	var called := _name.text.strip_edges()
	CharacterSave.save_character({
		"name": called if not called.is_empty() else CharacterSave.DEFAULT["name"],
		"sex": hero.sex, "face": hero.face, "hair": hero.hair, "beard": hero.beard,
		"skin": hero.skin.to_html(false), "hair_color": hero.hair_color.to_html(false),
		"eye_color": hero.eye_color.to_html(false), "gear": hero.gear.keys(),
	})
