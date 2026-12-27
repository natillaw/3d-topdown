extends "res://tools/preview_lowpoly.gd"
## Creador de personaje: nombre y aspecto (se empieza sin armadura). Guarda y entra en la ciudad.
## Reutiliza la escena, el giro y el zoom del visor de modelos.

const Scenery := preload("res://client/city_scenery.gd")
const Loading := preload("res://client/art/loading.gd")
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


## Escena propia en el estilo del juego (sustituye la del visor): luz cálida y jardín pintado.
func _scene() -> void:
	var art := ArtKit.environment(1.0)
	add_child(art)
	art.environment.background_color = Color("bfe3f2")
	art.environment.fog_enabled = true
	art.environment.fog_mode = Environment.FOG_MODE_DEPTH
	art.environment.fog_light_color = Color("cfe8ee")
	art.environment.fog_depth_begin = 7.0
	art.environment.fog_depth_end = 30.0
	art.environment.fog_density = 0.85
	art.sun.directional_shadow_max_distance = 20.0
	var rim := OmniLight3D.new()  # contraluz cálido que separa la figura del fondo
	rim.position = Vector3(1.3, 1.9, -1.1)
	rim.light_color = Color(1.0, 0.72, 0.4)
	rim.light_energy = 0.7
	rim.omni_range = 3.5
	add_child(rim)
	var scenery := Scenery.new()
	add_child(scenery)
	scenery.backdrop()
	cam = Camera3D.new()
	cam.fov = 32
	add_child(cam)


func _spawn(sex := "male") -> LowpolyCharacter:
	var character := super(sex)
	ArtKit.apply_character(character)
	return character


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
		Loading.change_scene(get_tree(), CITY))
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
