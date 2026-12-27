extends Node3D
## Selector de apariencia del personaje low poly. Arrastra con el ratón para girarlo, rueda = zoom.
## Con CAPTURE_DIR=... guarda hojas de revisión y sale. CAPTURE_SET=hombre,mujer,caras,poses,juego,piezas elige cuáles;
## CAPTURE_TAG=antes_ antepone un prefijo. Si existe client/art (estilo pintado), se ve con él.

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
# Se dibujan en un SubViewport de tamaño fijo, así no dependen de la ventana.

const ART := "res://client/art/art_kit.gd"
const VIEWS := [0.0, 40.0, 90.0, 180.0]
## [animación, fracción del clip, piezas]
const POSES := [
	["ual1/Idle", 0.0], ["ual1/Jog_Fwd", 0.25], ["ual1/Sprint", 0.55], ["ual2/ClimbUp_1m", 0.20],
	["ual1/Sword_Attack", 0.47], ["ual2/Sword_Dash", 0.30], ["ual1/Crouch_Idle", 0.0], ["ual1/Roll", 0.30],
	["ual2/Sword_Heavy_Combo", 0.71], ["class/standing_melee_run_jump_attack", 0.56], ["ual2/Sword_Block", 0.5],
	["arriba", 0.0],
]

var _view: SubViewport
var _cam: Camera3D


func _capture(dir: String) -> void:
	hero.queue_free()
	_stage()
	var tag := OS.get_environment("CAPTURE_TAG")
	var sets := OS.get_environment("CAPTURE_SET")
	var wanted: PackedStringArray = (sets if sets else "hombre,mujer,caras,poses,juego").split(",")
	for sex: String in ["male", "female"]:
		var name := "hombre" if sex == "male" else "mujer"
		if name in wanted:
			var cells: Array = []
			for gear: Array in [[], LowpolyCharacter.SLOTS]:
				for turn: float in VIEWS:
					cells.append({"sex": sex, "gear": gear, "turn": turn, "sword": not gear.is_empty()})
			await _sheet("%s/%s%s.png" % [dir, tag, name], cells, 4, Vector2i(360, 600), "body")
	if "caras" in wanted:
		var cells: Array = []
		for sex: String in ["male", "female"]:
			for face: String in LowpolyCharacter.FACES:
				for turn: float in [0.0, 40.0]:
					cells.append({"sex": sex, "face": face, "hair": "calvo" if sex == "male" else "mono", "turn": turn})
		for sex: String in ["male", "female"]:
			for i in range(1, LowpolyCharacter.HAIRS.size()):
				cells.append({"sex": sex, "hair": LowpolyCharacter.HAIRS[i], "turn": 40.0, "hair_color": HAIR_COLORS.values()[i % 5]})
			cells.append({"sex": sex, "hair": "calvo", "turn": 40.0})
		for beard: String in ["bigote", "corta", "larga"]:
			cells.append({"sex": "male", "beard": beard, "turn": 40.0})
			cells.append({"sex": "male", "beard": beard, "turn": 0.0, "hair": "peinado"})
		await _sheet("%s/%scaras_y_pelos.png" % [dir, tag], cells, 8, Vector2i(240, 270), "head")
	if "poses" in wanted:
		for sex: String in ["male", "female"]:
			var cells: Array = []
			for gear: Array in [[], LowpolyCharacter.SLOTS]:
				for pose: Array in POSES:
					cells.append({"sex": sex, "gear": gear, "turn": 40.0, "sword": true, "anim": pose[0], "at": pose[1]})
			await _sheet("%s/%sposes_%s.png" % [dir, tag, "h" if sex == "male" else "m"], cells, 6, Vector2i(320, 360), "pose")
	if "piezas" in wanted:  # cada pieza sola sobre el cuerpo, y el set sin una de ellas
		var cells: Array = []
		for sex: String in ["male", "female"]:
			for slot: String in LowpolyCharacter.SLOTS:
				cells.append({"sex": sex, "gear": [slot], "turn": 30.0})
			for slot: String in LowpolyCharacter.SLOTS:
				var rest: Array = LowpolyCharacter.SLOTS.duplicate()
				rest.erase(slot)
				cells.append({"sex": sex, "gear": rest, "turn": 30.0})
		await _sheet("%s/%spiezas.png" % [dir, tag], cells, 6, Vector2i(300, 500), "body")
	if "cerca" in wanted:  # primeros planos de torso, espalda, manos y pies, para ambos sexos
		var cells: Array = []
		for sex: String in ["male", "female"]:
			for gear: Array in [[], ["chest"], LowpolyCharacter.SLOTS]:
				for turn: float in [0.0, 180.0, 40.0]:
					cells.append({"sex": sex, "gear": gear, "turn": turn, "sword": true, "anim": "ual1/Sword_Idle"})
		await _sheet("%s/%scerca.png" % [dir, tag], cells, 9, Vector2i(320, 420), "torso")
		await _sheet("%s/%smanos.png" % [dir, tag], cells, 9, Vector2i(320, 320), "hand")
		await _sheet("%s/%spies.png" % [dir, tag], cells, 9, Vector2i(320, 240), "feet")
	if "guerrero" in wanted:  # las posturas más forzadas del guerrero, desnudo y con armadura
		var cells: Array = []
		var moves := [["war/basic_3", 0.1], ["war/basic_1", 0.14], ["war/heavy_hold", 0.0], ["war/heavy_release", 0.3],
				["war/charge_hit", 0.3], ["war/whirl_loop", 0.3], ["war/jump_fall", 0.5], ["war/block", 0.0]]
		for sex: String in ["male", "female"]:
			for gear: Array in [[], LowpolyCharacter.SLOTS]:
				for move: Array in moves:
					cells.append({"sex": sex, "gear": gear, "anim": move[0], "at": move[1], "turn": 35.0})
			for move: Array in moves:
				cells.append({"sex": sex, "gear": LowpolyCharacter.SLOTS, "anim": move[0], "at": move[1], "turn": 200.0})
		await _sheet("%s/%sguerrero.png" % [dir, tag], cells, 8, Vector2i(360, 440), "pose")
	if "melena" in wanted:  # pelo largo contra las hombreras, sin casco
		var cells: Array = []
		for sex: String in ["male", "female"]:
			for turn: float in [20.0, 160.0]:
				for move: Array in [["war/idle", 0.0], ["war/basic_1", 0.14], ["war/block", 0.0], ["war/whirl_loop", 0.3]]:
					cells.append({"sex": sex, "gear": ["shoulders", "chest", "legs"], "hair": "largo", "anim": move[0],
							"at": move[1], "turn": turn})
		await _sheet("%s/%smelena.png" % [dir, tag], cells, 8, Vector2i(360, 440), "torso")
	if "diag" in wanted:
		var cells: Array = []
		for sex: String in ["male", "female"]:
			for turn: float in [90.0, 0.0, -45.0]:
				cells.append({"sex": sex, "anim": "ual1/A_TPose", "turn": turn})
		await _sheet("%s/%sdiag.png" % [dir, tag], cells, 3, Vector2i(640, 360), "diag")
	if "espada" in wanted:  # la espada larga sola, en la mano junto a sword.glb y a tamaño de juego
		await _swords("%s/%sespada.png" % [dir, tag])
	if "juego" in wanted:
		await _game("%s/%sjuego.png" % [dir, tag])
	get_tree().quit()


func _stage() -> void:
	_view = SubViewport.new()
	_view.own_world_3d = true
	_view.msaa_3d = Viewport.MSAA_4X
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_view)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.45, 0.5, 0.56)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.75, 0.8, 0.9)
	env.environment.ambient_light_energy = 0.55
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 30, 0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 30.0
	if ResourceLoader.exists(ART):
		_view.add_child(load(ART).environment(1.0))
	else:
		_view.add_child(env)
		_view.add_child(sun)
	var ground := MeshInstance3D.new()
	ground.mesh = PlaneMesh.new()
	(ground.mesh as PlaneMesh).size = Vector2(60, 60)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.25, 0.32, 0.2)
	ground.material_override = mat
	_view.add_child(ground)
	_cam = Camera3D.new()
	_view.add_child(_cam)


func _make(config: Dictionary) -> LowpolyCharacter:
	var c := LowpolyCharacter.new()
	c.sex = config.get("sex", "male")
	c.hair = "corto" if c.sex == "male" else "largo"
	for key: String in ["face", "hair", "beard", "hair_color", "skin"]:
		if config.has(key):
			c.set(key, config[key])
	_view.add_child(c)
	c.build()
	for slot: String in config.get("gear", []):
		c.equip(slot, "knight")
	if config.get("sword", false):
		c.attach_to_hand((load("res://assets/models/lowpoly/sword.glb") as PackedScene).instantiate() as Node3D, "r")
	c.rotation_degrees.y = config.get("turn", 0.0)
	var anim: String = config.get("anim", "ual1/Idle")
	var overhead := anim == "arriba"  # brazos en alto a mano: ningún clip los sube del todo
	if overhead:
		anim = "ual1/A_TPose"
	if anim.begins_with("war/"):  # clips del guerrero: trae su propia espada
		WarriorAnims.install(c)
		WarriorAnims.arm(c, "")
	c.player.play(anim, 0.0)
	c.player.seek(c.length_of(anim) * float(config.get("at", 0.0)), true)
	c.player.speed_scale = 0.0
	if overhead:
		c.player.stop(true)
		var bones := c.skeleton
		for side: String in ["l", "r"]:
			var arm := bones.find_bone("upperarm_" + side)
			var parent := bones.get_bone_global_pose(bones.get_bone_parent(arm)).basis.get_rotation_quaternion()
			var turn := Quaternion(Vector3.BACK, deg_to_rad(75.0 if side == "l" else -75.0))
			var now := bones.get_bone_global_pose(arm).basis.get_rotation_quaternion()
			bones.set_bone_pose_rotation(arm, parent.inverse() * turn * now)
	if ResourceLoader.exists(ART):
		load(ART).apply_character(c)
	return c


func _shot() -> Image:
	for i in 3:
		await RenderingServer.frame_post_draw
	var shot := _view.get_texture().get_image()
	shot.convert(Image.FORMAT_RGB8)
	return shot


func _sheet(path: String, cells: Array, columns: int, cell: Vector2i, framing: String) -> void:
	_view.size = cell
	var sheet := Image.create_empty(cell.x * columns, cell.y * ceili(cells.size() / float(columns)), false, Image.FORMAT_RGB8)
	for i in cells.size():
		var c := _make(cells[i])
		await get_tree().process_frame
		match framing:
			"body":
				_cam.fov = 20
				_cam.look_at_from_position(Vector3(0, 1.55, 6.0), Vector3(0, 0.95, 0))
			"head":
				var head := c.bone_position("Head") + Vector3(0, 0.07, 0)
				_cam.fov = 18
				_cam.look_at_from_position(head + Vector3(0, 0.08, 1.7), head)
			"torso":
				_cam.fov = 14
				_cam.look_at_from_position(Vector3(0, 1.55, 4.2), Vector3(0, 1.15, 0))
			"hand":
				var hand := c.bone_position("middle_01_r")
				_cam.fov = 16
				_cam.look_at_from_position(hand + Vector3(-0.25, 0.35, 1.0), hand)
			"feet":
				_cam.fov = 16
				_cam.look_at_from_position(Vector3(0, 0.7, 2.2), Vector3(0, 0.07, 0))
			"diag":
				var toe := c.bone_position("ball_l")
				_cam.fov = 12
				_cam.look_at_from_position(toe + Vector3(0, 0.45, 1.5), toe)
			"pose":
				var hip := c.bone_position("pelvis")
				var at := Vector3(hip.x, 0.9, hip.z)
				_cam.fov = 19
				_cam.look_at_from_position(at + Vector3(0, 1.7, 5.8), at)
		sheet.blit_rect(await _shot(), Rect2i(Vector2i.ZERO, cell), Vector2i(i % columns, i / columns) * cell)
		c.free()
	sheet.save_png(path)


## La cámara real del juego (ortogonal, 9.75 m de alto a 1280x720) y debajo un recorte ampliado x3.
func _game(path: String) -> void:
	_view.size = Vector2i(1280, 720)
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_cam.size = 9.75
	_cam.rotation_degrees = Vector3(-35.264, 45, 0)
	_cam.position = _cam.basis.z * 20.0 + Vector3(0, 0.9, 0)
	var right := _cam.basis.x
	var down := Vector3(1, 0, 1).normalized()
	var made: Array = []
	var configs := [
		{"sex": "male", "turn": 45.0}, {"sex": "female", "turn": 30.0, "hair": "coleta"},
		{"sex": "male", "turn": 70.0, "gear": LowpolyCharacter.SLOTS, "sword": true, "anim": "ual1/Sword_Idle"},
		{"sex": "female", "turn": 0.0, "gear": LowpolyCharacter.SLOTS, "sword": true, "anim": "ual1/Sword_Idle"},
		{"sex": "male", "turn": 135.0, "beard": "corta", "hair": "peinado", "sword": true, "anim": "ual1/Jog_Fwd", "at": 0.25},
		{"sex": "male", "turn": 20.0, "gear": ["chest", "legs", "boots"], "sword": true, "anim": "ual1/Sword_Attack", "at": 0.47},
	]
	for i in configs.size():
		var c := _make(configs[i])
		c.position = right * (i - 2.5) * 1.35 + down * (0.5 if i % 2 else -0.5)
		made.append(c)
	var shot := await _shot()
	var zoom_in := shot.get_region(Rect2i(320, 240, 640, 240))
	zoom_in.resize(1280, 480, Image.INTERPOLATE_NEAREST)
	var out := Image.create_empty(1280, 1200, false, Image.FORMAT_RGB8)
	out.blit_rect(shot, Rect2i(0, 0, 1280, 720), Vector2i.ZERO)
	out.blit_rect(zoom_in, Rect2i(0, 0, 1280, 480), Vector2i(0, 720))
	out.save_png(path)
	for c: Node in made:
		c.free()


const LONGSWORD := "res://assets/models/lowpoly/longsword.glb"
const SHORTSWORD := "res://assets/models/lowpoly/sword.glb"


## Personaje con un arma en la mano derecha, ya pintado.
func _armed(sex: String, gear: Array, weapon: String, turn: float) -> LowpolyCharacter:
	var c := _make({"sex": sex, "gear": gear, "turn": turn, "anim": "ual1/Sword_Idle"})
	c.attach_to_hand((load(weapon) as PackedScene).instantiate() as Node3D, "r")
	load(ART).apply_character(c)
	return c


func _swords(path: String) -> void:
	var sheet := Image.create_empty(1280, 1700, false, Image.FORMAT_RGB8)
	# 1) sola: de frente, de canto y a 3/4, con sword.glb al lado a la misma escala
	_view.size = Vector2i(1280, 600)
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_cam.size = 1.55
	_cam.rotation_degrees = Vector3.ZERO
	_cam.position = Vector3(0, 0.35, 5)
	var loose: Array[Node] = []
	for i in 4:
		var weapon := LONGSWORD if i < 3 else SHORTSWORD
		var c := _armed("male", [], weapon, 0.0)
		var blade := c.skeleton.get_node("Hand_r").get_child(0) as Node3D
		blade.reparent(_view, false)
		blade.transform = Transform3D(Basis(Vector3.UP, deg_to_rad([90.0, 0.0, 45.0, 90.0][i])),
				Vector3([-1.1, -0.55, 0.05, 0.85][i], 0, 0))
		loose.append(blade)
		c.free()
	sheet.blit_rect(await _shot(), Rect2i(0, 0, 1280, 600), Vector2i.ZERO)
	for node in loose:
		node.free()
	# 2) en la mano: desnudo y caballero, cada uno con la larga y con la corta
	_cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	_view.size = Vector2i(320, 420)
	var cell := 0
	for sex: String in ["male", "female"]:
		for gear: Array in [[], LowpolyCharacter.SLOTS]:
			for weapon: String in [LONGSWORD, SHORTSWORD]:
				var c := _armed(sex, gear, weapon, -15.0)
				await get_tree().process_frame
				_cam.fov = 30
				_cam.look_at_from_position(Vector3(-0.35, 1.7, 5.6), Vector3(-0.35, 1.0, 0))
				sheet.blit_rect(await _shot(), Rect2i(0, 0, 320, 420), Vector2i(cell % 4 * 320, 600 + cell / 4 * 420))
				c.free()
				cell += 1
	# 3) a tamaño de juego (recorte 1:1 de la cámara ortogonal a 1280x720)
	_view.size = Vector2i(1280, 720)
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_cam.size = 9.75
	_cam.rotation_degrees = Vector3(-35.264, 45, 0)
	_cam.position = _cam.basis.z * 20.0 + Vector3(0, 0.9, 0)
	var made: Array[Node] = []
	var right := _cam.basis.x
	for i in 4:
		var c := _armed("female" if i > 1 else "male", LowpolyCharacter.SLOTS if i % 2 else [],
				LONGSWORD, 40.0)
		c.position = right * (i - 1.5) * 2.0
		made.append(c)
	sheet.blit_rect(await _shot(), Rect2i(0, 230, 1280, 260), Vector2i(0, 1440))
	for c in made:
		c.free()
	sheet.save_png(path)
