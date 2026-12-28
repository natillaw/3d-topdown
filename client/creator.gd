extends "res://tools/preview_lowpoly.gd"
## Creador de personaje: nombre y aspecto (se empieza sin armadura). Guarda y entra en la ciudad.
## Reutiliza la escena, el giro y el zoom del visor de modelos.

const Scenery := preload("res://client/city_scenery.gd")
const Loading := preload("res://client/art/loading.gd")
const CITY := "res://client/city.tscn"
const MENU := "res://client/menu.tscn"
const GearLook := preload("res://client/gear_look.gd")
const CLASSES := ["warrior", "rogue", "mage", "archer"]
const UiTheme := preload("res://client/ui/ui_theme.gd")
const BUTTONS := {"M1": "Clic", "M2": "Clic der.", "S1": "Q", "S2": "E", "S3": "R"}

## Dónde se guarda el progreso; "" = la ruta del juego.
var save_path := ""
var class_id := "warrior"

var _name := LineEdit.new()
var _class_buttons := {}
var _gender: OptionButton
var _phrase := Label.new()
var _skills := VBoxContainer.new()


func _ready() -> void:
	_scene()
	var data := CharacterSave.load_character()
	hero = _spawn(data["sex"])
	CharacterSave.apply(hero, data)
	_aim()
	_build_panel(data)
	if save_path.is_empty():
		save_path = ProgressStore.client_path()
	_build_classes()
	set_class(ProgressStore.saved_class(save_path))


func _set_sex(sex: String) -> void:
	super(sex)
	_gender.selected = 1 if sex == "female" else 0  # el menú sigue al personaje venga de donde venga el cambio
	set_class(class_id)


## Las cuatro clases, con su frase y sus cinco botones.
func _build_classes() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var panel := PanelContainer.new()
	panel.position = Vector2(884, 16)
	panel.custom_minimum_size.x = 340
	panel.theme = UiTheme.get_theme()
	layer.add_child(panel)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 8)
	panel.add_child(list)
	var title := Label.new()
	title.text = "Clase"
	title.add_theme_font_size_override("font_size", 20)
	list.add_child(title)
	var row := HBoxContainer.new()
	list.add_child(row)
	var group := ButtonGroup.new()
	for id: String in CLASSES:
		var button := Button.new()
		button.text = String(ClassCatalog.class_def(id).get("display_name", id))
		button.toggle_mode = true
		button.button_group = group
		button.custom_minimum_size = Vector2(76, 36)
		button.pressed.connect(set_class.bind(id))
		row.add_child(button)
		_class_buttons[id] = button
	_phrase.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_phrase.custom_minimum_size = Vector2(332, 70)
	list.add_child(_phrase)
	list.add_child(HSeparator.new())
	list.add_child(_skills)


## Muestra una clase: la ropa y el arma con las que empieza, en guardia. La cabeza se deja libre para ver el pelo.
func set_class(id: String) -> void:
	class_id = id
	var spec := ClassCatalog.class_def(id)
	for other: String in _class_buttons:
		(_class_buttons[other] as Button).set_pressed_no_signal(other == id)
		(_class_buttons[other] as Button).theme_type_variation = &"PrimaryButton" if other == id else &""
	_phrase.text = String(spec.get("description", ""))
	for child in _skills.get_children():
		_skills.remove_child(child)
		child.queue_free()
	for slot: String in BUTTONS:
		var skill := SkillCatalog.skill(StringName(String(spec["default_loadout"][slot])))
		var label := Label.new()
		label.text = "%s  —  %s" % [BUTTONS[slot], skill.get("display_name", skill.get("name", ""))]
		_skills.add_child(label)

	var starter: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ProgressStore.STARTER))
	var equipment := {}
	for item_id: String in starter.get(id, []):
		equipment[String(ItemCatalog.item(item_id)["slot"])] = {"id": item_id}
	GearLook.dress(hero, equipment, false, id)
	for child in hero.skeleton.get_children():
		if child is BoneAttachment3D and child.has_meta("weapon"):
			hero.skeleton.remove_child(child)
			child.queue_free()
	for held: Array in Fighter.WEAPONS[id]:
		var weapon := (load(Wearables.MODELS % held[0]) as PackedScene).instantiate() as Node3D
		var attach := hero.attach_to_hand(weapon, held[1])
		attach.set_meta("weapon", true)
		weapon.transform.basis = weapon.transform.basis * Basis(Vector3.BACK, deg_to_rad(held[2]))
	WarriorAnims.install(hero)
	var idle := "war/%sidle" % Fighter.PREFIXES.get(id, "")
	_play(hero, idle if hero.player.has_animation(idle) else "war/idle")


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
	panel.theme = UiTheme.get_theme()
	layer.add_child(panel)
	var list := VBoxContainer.new()
	panel.add_child(list)

	_name.text = data["name"]
	_name.max_length = 18
	_name.select_all_on_focus = true  # escribir encima de «Aventurero», sin borrarlo a mano
	_name.placeholder_text = "Nombre"
	list.add_child(_name)
	_gender = _choice(list, "Género", ["Hombre", "Mujer"], "Mujer" if data["sex"] == "female" else "Hombre",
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
	ProgressStore.choose_class(class_id, save_path)
	var called := _name.text.strip_edges()
	CharacterSave.save_character({
		"name": called if not called.is_empty() else CharacterSave.DEFAULT["name"],
		"sex": hero.sex, "face": hero.face, "hair": hero.hair, "beard": hero.beard,
		"skin": hero.skin.to_html(false), "hair_color": hero.hair_color.to_html(false),
		"eye_color": hero.eye_color.to_html(false), "gear": [],  # la ropa sale del equipo del progreso
	})
