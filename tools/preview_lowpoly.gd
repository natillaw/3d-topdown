extends Node3D
## Selector de apariencia del personaje low poly. Arrastra con el ratón para girarlo, rueda = zoom.
## Con CAPTURE_DIR=... guarda hojas de caras, pelos y piezas, y sale.

const SKINS := {"Clara": Color(0.91, 0.75, 0.64), "Media": Color(0.81, 0.63, 0.51),
	"Morena": Color(0.62, 0.43, 0.30), "Oscura": Color(0.38, 0.25, 0.18)}
const HAIR_COLORS := {"Castaño": Color(0.30, 0.20, 0.12), "Negro": Color(0.09, 0.08, 0.08),
	"Rubio": Color(0.76, 0.60, 0.30), "Pelirrojo": Color(0.55, 0.22, 0.08), "Gris": Color(0.62, 0.62, 0.64)}
const EYES := {"Azul": Color(0.25, 0.37, 0.55), "Verde": Color(0.24, 0.45, 0.26), "Marrón": Color(0.30, 0.17, 0.08)}
const SLOT_NAMES := {"head": "Casco", "shoulders": "Hombreras", "chest": "Peto", "hands": "Guanteletes",
	"legs": "Piernas", "boots": "Botas"}
const ANIMS := {"Reposo": "ual1/Idle", "Guardia": "ual1/Sword_Idle", "Trote": "ual1/Jog_Fwd",
	"Carrera": "ual1/Sprint", "Ataque": "ual1/Sword_Attack", "Rodar": "ual1/Roll"}

var hero: LowpolyCharacter
var cam: Camera3D
var boxes: Dictionary = {}
var zoom := 0.0  # 0 = cuerpo entero, 1 = cara
var anim := "Reposo"
var beard_option: OptionButton


func _ready() -> void:
	_scene()
	hero = _spawn()
	_aim()
	var dir := OS.get_environment("CAPTURE_DIR")
	if dir.is_empty():
		_panel()
	else:
		_capture(dir)


func _spawn(sex := "male") -> LowpolyCharacter:
	var c := LowpolyCharacter.new()
	c.sex = sex
	add_child(c)
	c.build()
	c.rotation_degrees.y = 20
	_play(c, "ual1/Idle")
	return c


func _play(c: LowpolyCharacter, anim: String) -> void:
	c.player.get_animation(anim).loop_mode = Animation.LOOP_LINEAR
	c.player.play(anim, 0.2)


## Cambia de cuerpo conservando apariencia, piezas y giro.
func _set_sex(sex: String) -> void:
	var old := hero
	hero = _spawn(sex)
	for key: String in ["face", "hair", "beard", "skin", "hair_color", "eye_color"]:
		hero.set(key, old.get(key))
	hero.rotation = old.rotation
	for slot: String in old.gear:
		hero.equip(slot, old.gear[slot])
	hero.refresh()
	_play(hero, ANIMS[anim])
	beard_option.disabled = sex == "female"
	old.queue_free()


func _scene() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.45, 0.5, 0.56)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.75, 0.8, 0.9)
	env.environment.ambient_light_energy = 0.55
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 25, 0)
	sun.shadow_enabled = true
	add_child(sun)
	var ground := MeshInstance3D.new()
	ground.mesh = PlaneMesh.new()
	(ground.mesh as PlaneMesh).size = Vector2(40, 40)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.22, 0.27, 0.18)
	ground.material_override = mat
	add_child(ground)
	cam = Camera3D.new()
	cam.fov = 32
	add_child(cam)


func _aim() -> void:
	var from := Vector3(0, 1.35, 3.9).lerp(Vector3(0, 1.69, 1.20), zoom)
	var to := Vector3(0, 0.98, 0).lerp(Vector3(0, 1.66, 0), zoom)
	cam.look_at_from_position(from, to)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		hero.rotation.y += event.relative.x * 0.01
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom = minf(zoom + 0.2, 1.0)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom = maxf(zoom - 0.2, 0.0)
		_aim()


func _panel() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var panel := PanelContainer.new()
	panel.position = Vector2(16, 16)
	layer.add_child(panel)
	var list := VBoxContainer.new()
	panel.add_child(list)
	_choice(list, "Género", ["Hombre", "Mujer"], "Hombre",
			func(v: String) -> void: _set_sex("female" if v == "Mujer" else "male"))
	_choice(list, "Cara", LowpolyCharacter.FACES, hero.face, func(v: String) -> void: hero.face = v)
	_choice(list, "Pelo", LowpolyCharacter.HAIRS, hero.hair, func(v: String) -> void: hero.hair = v)
	beard_option = _choice(list, "Barba", LowpolyCharacter.BEARDS, hero.beard, func(v: String) -> void: hero.beard = v)
	_choice(list, "Piel", SKINS.keys(), "Media", func(v: String) -> void: hero.skin = SKINS[v])
	_choice(list, "Color de pelo", HAIR_COLORS.keys(), "Castaño", func(v: String) -> void: hero.hair_color = HAIR_COLORS[v])
	_choice(list, "Ojos", EYES.keys(), "Azul", func(v: String) -> void: hero.eye_color = EYES[v])
	_choice(list, "Animación", ANIMS.keys(), "Reposo", func(v: String) -> void:
		anim = v
		_play(hero, ANIMS[v]))
	list.add_child(HSeparator.new())
	for slot: String in LowpolyCharacter.SLOTS:
		var box := CheckBox.new()
		box.text = SLOT_NAMES[slot]
		box.toggled.connect(func(on: bool) -> void: hero.equip(slot, "knight" if on else ""))
		list.add_child(box)
		boxes[slot] = box
	var all := Button.new()
	all.text = "Poner / quitar todo"
	all.pressed.connect(func() -> void:
		var on := hero.gear.size() < LowpolyCharacter.SLOTS.size()
		for box: CheckBox in boxes.values():
			box.button_pressed = on)
	list.add_child(all)


func _choice(list: VBoxContainer, title: String, values: Array, current: String, apply: Callable) -> OptionButton:
	var row := HBoxContainer.new()
	list.add_child(row)
	var label := Label.new()
	label.text = title
	label.custom_minimum_size.x = 110
	row.add_child(label)
	var option := OptionButton.new()
	option.custom_minimum_size.x = 140
	for v: String in values:
		option.add_item(v)
	option.selected = values.find(current)
	option.item_selected.connect(func(i: int) -> void:
		apply.call(values[i])
		hero.refresh())
	row.add_child(option)
	return option


# ── Hojas de captura ─────────────────────────────────────────────────────

func _capture(dir: String) -> void:
	hero.queue_free()
	var bodies: Array = []
	for sex: String in ["male", "female"]:
		var hair := "corto" if sex == "male" else "largo"
		for gear: Array in [[], ["chest"], ["legs", "boots"], LowpolyCharacter.SLOTS]:
			bodies.append({"sex": sex, "hair": hair, "gear": gear})
	await _sheet(dir + "/cuerpos.png", bodies, 4, false)
	var faces: Array = []
	for i in LowpolyCharacter.FACES.size():
		faces.append({"sex": "female", "face": LowpolyCharacter.FACES[i],
			"hair": ["largo", "coleta", "media", "mono"][i], "hair_color": HAIR_COLORS.values()[i]})
	await _sheet(dir + "/caras_mujer.png", faces, 4, true)
	get_tree().quit()


## Una casilla por configuración; se captura una a una y se montan en rejilla.
func _sheet(path: String, configs: Array, columns: int, close: bool) -> void:
	var cell := Vector2i(320, 360) if close else Vector2i(320, 500)
	var rows := ceili(configs.size() / float(columns))
	var sheet := Image.create_empty(cell.x * columns, cell.y * rows, false, Image.FORMAT_RGB8)
	zoom = 1.0 if close else 0.0
	_aim()
	for i in configs.size():
		var c := _spawn(configs[i].get("sex", "male"))
		for key: String in configs[i]:
			if key == "gear":
				for slot: String in configs[i][key]:
					c.equip(slot, "knight")
			elif key != "sex":
				c.set(key, configs[i][key])
		c.refresh()
		c.player.speed_scale = 0.0
		await get_tree().create_timer(0.3).timeout
		var shot := get_viewport().get_texture().get_image()
		shot.convert(Image.FORMAT_RGB8)
		var w := shot.get_height() * cell.x / cell.y
		var crop := shot.get_region(Rect2i((shot.get_width() - w) / 2, 0, w, shot.get_height()))
		crop.resize(cell.x, cell.y, Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(crop, Rect2i(Vector2i.ZERO, cell), Vector2i(i % columns, i / columns) * cell)
		c.free()
	sheet.save_png(path)
