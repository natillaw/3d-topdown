extends "res://client/arena.gd"
## Cliente de un piso de la torre: la arena (héroe, controles, efectos) sobre un bosque y con muchos bandidos.
## Manda la entrada a net/floor_server.gd y dibuja lo que devuelve. Para usar el código de la arena, que habla de
## un solo rival (`foe`), antes de cada cosa se "pone delante" al bandido del que se trata.

const LevelUi := preload("res://client/level_ui.gd")
const QuickBar := preload("res://client/quick_bar.gd")
## Teclas rápidas: acción que entiende el servidor -> [tecla, la del teclado numérico].
const QUICK_KEYS := {"quick_health": [KEY_1, KEY_KP_1], "quick_resource": [KEY_2, KEY_KP_2], "quick_food": [KEY_3, KEY_KP_3]}
const FloorServer := preload("res://net/floor_server.gd")
const Forest := preload("res://client/world/forest_scenery.gd")
const Loading := preload("res://client/art/loading.gd")
## Lo que la arena recuerda de su rival y aquí se guarda por bandido.
const FOE_VARS := ["_foe_kind", "_foe_velocity", "_foe_slide", "_foe_spot", "_warning", "_foe_state", "_feint_time",
		"_foe_dash", "_fury_ring", "_fury_next"]
const RARITY_COLORS := {"common": "cfd3da", "uncommon": "6fce5a", "rare": "4aa3ff", "epic": "c06bff", "legendary": "ffb340", "mythic": "ff5a5a"}

var floor_server: FloorServer
var scenery := Forest.new()
var view: Dictionary = {}
var foes: Array = []      # por uid: {fighter, y las FOE_VARS}
var _spare: Fighter       # el `foe` de la arena: no se ve
var _shown := {}          # uid -> estado de este tick
var _near := -1           # el bandido que se enseña arriba
var _leaving := false
var _drops: Array[MeshInstance3D] = []
var _drop_meshes := {}
var _prompt: Label
var _progress: ProgressBar
var _bag: Label
var _note: PanelContainer
var _note_text: Label
var _veil: ColorRect
var _goal: Label
var _arrow: Label
var _talk: PanelContainer
var _talk_name: Label
var _talk_line: Label
var _lines: Array = []
var level_ui := LevelUi.new()  # aviso de nivel y talentos (T, solo junto a una hoguera)
var _people: Array[Fighter] = []  # quien habla en el piso (el guía herido)
var _key_before := false
var _talk_time := 0.0  # peleando, las líneas pasan solas
var _choice: PanelContainer
var _choice_prompt: Label
var _choice_buttons: Array[Button] = []
var _chosen := -1       # respuesta elegida, pendiente de mandar
var _quick := QuickBar.new()
var _numbers_taken := false  # el número que eligió una respuesta no bebe mientras siga pulsado
var _captain: Fighter   # el capitán de rodillas, mientras se decide
var _captain_id := -1
var _completed := 0.0   # piso terminado: segundos que faltan para volver a Albor


func _ready() -> void:
	floor_server = FloorServer.new(1, {"class": KitPanel.hero_class,
			"save_path": "" if scripted_input.is_valid() else ProgressStore.client_path()})
	server = floor_server
	view = floor_server.floor_view()
	super()
	_spare = foe
	_spare.visible = false
	_spare.process_mode = Node.PROCESS_MODE_DISABLED
	foes.resize(view["enemies"].size())  # cada uno se crea al verlo por primera vez
	_make_ui()
	for object: Dictionary in view["objects"]:
		if object["kind"] == "npc":
			var person := _fighter("male", "veterano", "corto", "larga", ["chest", "legs", "boots"])
			person.repaint({"tela": "#7a6a48", "acero": "#8a7a5a", "acero_osc": "#5a4a36", "cuero": "#6a4a32", "rojo": "#7a6a48", "legs.tela": "#4a4238"})
			person.sword.visible = false
			person.position = _at(object["pos"], 0.0)
			person.face_to(Vector2(1, 1), true)
			_people.append(person)
		elif object["kind"] == "captain":
			_captain_id = int(object["id"])
			var made := _make_foe("crow_captain")
			_captain = made["fighter"]
	hud._help.text = "WASD moverse · cursor apuntar · clic atacar (mantener: golpe pesado) · clic der. defensa\nQ E R habilidades · F (mantener) usar, abrir, recoger y hablar · 1 2 3 pociones y comida · Esc volver a la ciudad"


func _build_arena() -> void:
	add_child(ArtKit.environment(float(view["theme"].get("day", 1.0))))
	add_child(scenery)
	scenery.build_floor(view)


func _initial_state() -> Dictionary:
	return floor_server.snapshot()


## En un piso no se abre el panel: la clase y el kit se eligen antes de entrar.
func open_panel() -> void:
	if _panel == null:
		_panel = KitPanel.new()
		hud.add_child(_panel)
	_panel.visible = false


func _make_foe(kind: String) -> Dictionary:
	var fighter := Fighter.new()
	fighter.sex = "male"
	fighter.face = "duro"
	fighter.hair = "calvo"
	fighter.beard = "corta"
	add_child(fighter)
	fighter.build()
	fighter.arm()
	# Sin subdividir: en un campamento hay cinco o seis a la vez y con detalle pesaban más que el bosque.
	ArtKit.apply_character(fighter, false)
	BanditLook.dress(fighter, kind)  # talla, silueta y color de cada oficio de bandido
	fighter.visible = false
	fighter.process_mode = Node.PROCESS_MODE_DISABLED
	return {"fighter": fighter, "_foe_kind": kind, "_foe_velocity": Vector3.ZERO, "_foe_slide": Vector3.ZERO,
			"_foe_spot": Vector3.INF, "_warning": 0, "_foe_state": -1, "_feint_time": 0.0, "_foe_dash": false,
			"_fury_ring": null, "_fury_next": 0.0}


## Pone delante al bandido `uid`: desde aquí, `foe` y compañía son los suyos.
func _take(uid: int) -> void:
	foe = foes[uid]["fighter"]
	for name: String in FOE_VARS:
		set(name, foes[uid][name])


func _keep(uid: int) -> void:
	for name: String in FOE_VARS:
		foes[uid][name] = get(name)


func _nearest(point: Vector3) -> int:
	var best := -1
	var distance := INF
	for uid: int in _shown:
		var at: Array = _shown[uid]["position"]
		var d := Vector2(at[0] * PX - point.x, at[1] * PX - point.z).length_squared()
		if d < distance and _shown[uid]["alive"]:
			distance = d
			best = uid
	return best


func _fighter_of(who: Dictionary) -> Node3D:
	if who.has("player"):
		return hero
	var uid := int(who.get("enemy", -1))
	return foes[uid]["fighter"] if uid >= 0 and uid < foes.size() and foes[uid] != null else null


func _unhandled_input(event: InputEvent) -> void:
	if _choice.visible and event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode in [KEY_1, KEY_KP_1]:
			_choose(0)
		elif event.physical_keycode in [KEY_2, KEY_KP_2]:
			_choose(1)
		elif event.physical_keycode == KEY_ESCAPE:
			_choice.visible = false
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE:
		if _talk.visible:
			_lines = []
			_next_line()
		elif _note.visible:
			_note.visible = false
		else:
			floor_server.save_progress()
			_go("res://client/city.tscn")


## La siguiente línea del diálogo (o se cierra).
func _next_line() -> void:
	_talk.visible = not _lines.is_empty()
	_talk_time = 4.5
	if _talk.visible:
		var line: Array = _lines.pop_front()
		_talk_name.text = String(line[0])
		_talk_line.text = String(line[1])


func _choose(option: int) -> void:
	_numbers_taken = true
	_chosen = option
	_choice.visible = false


## El capitán vencido espera de rodillas hasta que se decida.
func _show_captain(delta: float) -> void:
	if _captain == null:
		return
	var here := false
	for object: Dictionary in state["objects"]:
		if int(object["id"]) == _captain_id:
			here = object["on"]
			if here:
				_captain.position = _at(object["pos"], 0.0)
	_captain.visible = here
	_captain.process_mode = Node.PROCESS_MODE_INHERIT if here else Node.PROCESS_MODE_DISABLED
	if here:
		_captain.face_to(Vector2(0, 1), true)
		_captain.pose(delta, Vector3.ZERO, false, false, true, "opened")
	for uid: int in _shown:  # su cuerpo no se queda tirado al lado
		if _shown[uid]["kind"] == "crow_captain" and not _shown[uid]["alive"]:
			foes[uid]["fighter"].visible = false


func _go(path: String) -> void:
	if _leaving:
		return
	_leaving = true
	Loading.change_scene(get_tree(), path)


func _read_input() -> Dictionary:
	var message := super()
	if state["player"]["class"] != KitPanel.hero_class:
		message["kit"] = {}  # el kit elegido es de otra clase: vale el que trae la partida
	if not scripted_input.is_valid():
		var key := Input.is_physical_key_pressed(KEY_F)
		if _talk.visible and key and not _key_before:  # F pasa las líneas, no usa lo que haya delante
			_next_line()
		message["actions"]["interact"] = key and not _talk.visible
		_key_before = key
		var any := false
		for action: String in QUICK_KEYS:
			var held: bool = QUICK_KEYS[action].any(func(code: Key) -> bool: return Input.is_physical_key_pressed(code))
			any = any or held
			message["actions"][action] = held and not _talk.visible and not _numbers_taken
		_numbers_taken = any and (_numbers_taken or _talk.visible or _choice.visible)
		if level_ui.is_open() or _choice.visible:  # eligiendo, el héroe se queda quieto
			message["move_dir"] = [0.0, 0.0]
			message["actions"] = {}
	if _chosen >= 0:
		message["actions"]["choose"] = _chosen
		_chosen = -1
	level_ui.put_order(message)
	return message


func _physics_process(delta: float) -> void:
	if _leaving:
		return
	state = floor_server.tick(_read_input(), delta / Engine.time_scale)  # el servidor aplica su ritmo
	_sync_class(hero, state["player"])
	var before := _shown
	_shown = {}
	for enemy: Dictionary in state["enemies"]:
		var uid := int(enemy["uid"])
		if uid >= foes.size():
			foes.resize(uid + 1)  # los que llama un jefe a media pelea
		if foes[uid] == null:
			foes[uid] = _make_foe(String(enemy["kind"]))
		_shown[int(enemy["uid"])] = enemy
	for uid: int in before.keys() + _shown.keys():
		var on := _shown.has(uid)
		var fighter: Fighter = foes[uid]["fighter"]
		if fighter.visible != on:
			fighter.visible = on
			fighter.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
			foes[uid]["_foe_spot"] = Vector3.INF
	level_ui.show_state({"events": state["events"]})
	for event: Dictionary in state["events"]:
		_on_floor_event(event)
	for uid: int in _shown:
		var enemy: Dictionary = _shown[uid]
		_take(uid)
		_track_foe(enemy, delta)
		if enemy["state"] != _foe_state and (enemy.has("attack") or enemy["state"] != EnemySim.State.TELEGRAPH):
			_on_foe_phase(enemy)
			_foe_state = enemy["state"]
		_tick_foe(enemy)
		_keep(uid)
	_near = _nearest(hero.position)
	if _near >= 0:
		_take(_near)
	_tick_class(hero, state["player"], _shown.get(_near, {}), delta)
	world_fx.apply(state, {0: _class_fx.get(hero)})
	scenery.update_objects(state["objects"])


func _on_floor_event(event: Dictionary) -> void:
	match String(event["t"]):
		"choice":
			_choice_prompt.text = String(event["prompt"])
			for i in 2:
				_choice_buttons[i].text = "%d.  %s" % [i + 1, event["options"][i]]
			_choice.visible = true
		"bridge":
			scenery.mend_bridge()
		"completed":
			_completed = 4.0
			hud.say("¡Piso 1 completado!", 4.0)
		"dialog":
			_lines = (event["lines"] as Array).duplicate()
			_next_line()
		"enemy_died":
			var uid := int(event["uid"])
			if uid >= foes.size() or foes[uid] == null:
				return
			_take(uid)
			foe.die(_at(event["from"], 0.0))
			fx.stop(_warning)
			_keep(uid)
		"material":
			hud.say("+%d %s" % [event["amount"], event["name"]], 1.6)
		"item":
			hud.say("Recogido: %s" % event["name"], 2.0)
		"notice":
			hud.say(String(event["text"]), 1.6)
		"bonfire":
			hud.say("%s encendida. Aquí volverás si caes." % event["name"], 3.0)
			fx.art.shockwave(_at(event["pos"], 0.0), 1.8, "knight", 0.6, false)
		"chest":
			fx.art.shockwave(_at(event["pos"], 0.0), 1.2, "gold", 0.4, false)
		"gathered":
			fx.art.dust(_at(event["pos"], 0.3 / PX), 0.6, "gold", 6)
		"note":
			_note_text.text = "%s\n\n%s\n\n(Esc para cerrar)" % [event["title"], event["text"]]
			_note.visible = true
		"drank":
			fx.art.shockwave(hero.position, 1.1, "knight", 0.5, false)
			if float(event["healed"]) >= 1.0:
				fx._number(hero.position + Vector3.UP * 2.0, "+%d" % roundi(event["healed"]), Color("6fdc5a"), 1.2)
		"respawn":
			hud.say("Te levantas junto a la hoguera. Se perdieron %d materiales." % event["lost"], 4.0)
		"goto":
			_go(event["scene"])
		_:
			# Lo del combate lo entiende la arena: se le pone delante al bandido más cercano a lo que pasó.
			var point: Array = event.get("pos", event.get("from", [hero.position.x / PX, hero.position.z / PX]))
			var uid := _nearest(_at(point, 0.0))
			if uid < 0:
				if event["t"] != "hit":
					_on_event(event)
				return
			_take(uid)
			_on_event(event)
			_keep(uid)


func _process(delta: float) -> void:
	if _leaving:
		return
	var me: Dictionary = state["player"]
	_pose_player(hero, me, delta)
	for uid: int in _shown:
		var enemy: Dictionary = _shown[uid]
		var record: Dictionary = foes[uid]
		var fighter: Fighter = record["fighter"]
		record["_foe_slide"] = (record["_foe_slide"] as Vector3).lerp(Vector3.ZERO, minf(1.0, 14.0 * delta))
		fighter.position = Vector3(enemy["position"][0] * PX, enemy["z"] * PX, enemy["position"][1] * PX) + record["_foe_slide"]
		var facing: Array = enemy["facing"]
		if enemy.has("attack") and enemy["state"] in [EnemySim.State.TELEGRAPH, EnemySim.State.ACTIVE, EnemySim.State.RECOVER]:
			facing = enemy["attack"]["dir"]
		fighter.face_to(Vector2(facing[0], facing[1]))
		# Un caído que ya estaba caído al verlo no repite la muerte: se esconde.
		if not enemy["alive"] and not fighter.is_dead():
			fighter.die()
		fighter.pose(delta, record["_foe_velocity"], enemy["z"] > 1.0, enemy.get("guard", false), enemy["alive"], enemy["reaction"], enemy.get("drag", []))
		fx.opened(fighter, enemy["opened"] if enemy["alive"] else 0.0)
	_update_camera()
	scenery.fade_occluders(hero.position + Vector3.UP, camera.global_transform.basis.z)
	var seen_foes: Array = []
	for uid: int in _shown:
		var at: Vector3 = foes[uid]["fighter"].position
		if _shown[uid]["alive"] and at.distance_to(hero.position) < 11.0:
			seen_foes.append(at + Vector3.UP)
	seen_foes.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.distance_squared_to(hero.position) < b.distance_squared_to(hero.position))
	scenery.reveal_foes(seen_foes)
	var seen: Dictionary = _shown.get(_near, {})
	if not seen.is_empty() and (seen["state"] == EnemySim.State.IDLE or not seen["alive"]):
		seen = {}
	var threat := ""
	if not seen.is_empty():
		_take(_near)
		threat = _threat(seen)
	var shown := me.duplicate()
	var skills: Dictionary = (me["skills"] as Dictionary).duplicate()
	for slot: Array in ArenaHud.SLOTS:  # a nivel bajo faltan habilidades por desbloquear
		if slot[0] != "defence" and not skills.has(slot[0]):
			skills[slot[0]] = {"name": "Nivel %d" % int(PlayerSim.SLOT_UNLOCK.get(slot[0], 1)), "cooldown": 0.0, "wait": 1.0, "cost": 0.0}
	shown["skills"] = skills
	hud.refresh(delta, shown, seen, threat)
	_show_captain(delta)
	if _completed > 0.0 and not _talk.visible:
		_completed -= delta
		if _completed <= 0.0:
			floor_server.save_progress()
			_go("res://client/city.tscn")
	for person in _people:  # herido: rodilla en tierra
		person.visible = person.position.distance_to(hero.position) < 20.0
		if person.visible:
			person.pose(delta, Vector3.ZERO, false, false, true, "opened")
	_refresh_drops()
	_refresh_ui(me)


# ── Botín en el suelo y avisos de pantalla ───────────────────────────────

func _refresh_drops() -> void:
	var drops: Array = state["drops"]
	while _drops.size() < drops.size():
		var node := MeshInstance3D.new()
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		_drops.append(node)
	var time := float(state["time"])
	for i in _drops.size():
		var node := _drops[i]
		node.visible = i < drops.size()
		if node.visible:
			node.mesh = _drop_mesh(String(drops[i]["rarity"]))
			node.position = _at(drops[i]["position"], 0.0) + Vector3.UP * (0.02 + 0.04 * sin(time * 4.0 + i))


## Bolsa con un haz del color de su rareza.
func _drop_mesh(rarity: String) -> Mesh:
	if not _drop_meshes.has(rarity):
		var color := Color(String(RARITY_COLORS.get(rarity, "cfd3da")))
		var kit := Forest.Kit.new()
		kit.ball(Vector3(0, 0.13, 0), Vector3(0.15, 0.13, 0.15), Color("9c6a3c"), 0.1, 1)
		kit.cyl(Vector3(0, 0.24, 0), 0.06, 0.09, 0.09, color, 8, Forest.Kit.Kind.GLOW)
		kit.cyl(Vector3(0, 0.34, 0), 0.035, 0.0, 0.8, color, 6, Forest.Kit.Kind.GLOW)
		var mesh := kit.commit()
		mesh.surface_set_material(0, ArtKit.scenery_material())
		_drop_meshes[rarity] = mesh
	return _drop_meshes[rarity]


func _label(size: int, parent: Node) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", ArenaHud.TEXT)
	label.add_theme_color_override("font_outline_color", ArenaHud.PANEL)
	label.add_theme_constant_override("outline_size", 6)
	parent.add_child(label)
	return label


func _make_ui() -> void:
	_goal = _label(19, hud)
	_goal.position = Vector2(14, 62)
	_bag = _label(14, hud)
	_bag.position = Vector2(14, 142)
	_arrow = _label(26, hud)
	_arrow.text = "➤"
	_arrow.add_theme_color_override("font_color", ArenaHud.GOLD)
	level_ui.hint.position = Vector2(14, 118)
	level_ui.toast.pick_text = "Talento por elegir: T junto a una hoguera"
	hud.add_child(_quick)
	hud.add_child(level_ui)
	_talk = PanelContainer.new()
	var back := StyleBoxFlat.new()
	back.bg_color = Color(ArenaHud.PANEL, 0.94)
	back.set_corner_radius_all(10)
	back.set_content_margin_all(14)
	_talk.add_theme_stylebox_override("panel", back)
	_talk.position = Vector2(290, 455)
	_talk.custom_minimum_size = Vector2(700, 110)
	_talk.visible = false
	hud.add_child(_talk)
	var rows := VBoxContainer.new()
	_talk.add_child(rows)
	_talk_name = _label(16, rows)
	_talk_name.add_theme_color_override("font_color", ArenaHud.GOLD)
	_talk_line = _label(19, rows)
	_talk_line.custom_minimum_size = Vector2(670, 0)
	_talk_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var hint := _label(12, rows)
	hint.text = "F seguir · Esc cerrar"
	hint.add_theme_color_override("font_color", ArenaHud.DIM)
	_choice = PanelContainer.new()
	_choice.add_theme_stylebox_override("panel", back)
	_choice.position = Vector2(340, 430)
	_choice.custom_minimum_size = Vector2(600, 0)
	_choice.visible = false
	hud.add_child(_choice)
	var options := VBoxContainer.new()
	options.add_theme_constant_override("separation", 10)
	_choice.add_child(options)
	_choice_prompt = _label(19, options)
	_choice_prompt.custom_minimum_size = Vector2(570, 0)
	_choice_prompt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for i in 2:
		var button := Button.new()
		button.add_theme_font_size_override("font_size", 18)
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(_choose.bind(i))
		options.add_child(button)
		_choice_buttons.append(button)
	_prompt = _label(17, hud)
	_progress = ProgressBar.new()
	_progress.show_percentage = false
	_progress.size = Vector2(120, 8)
	_progress.max_value = 1.0
	hud.add_child(_progress)
	_note = PanelContainer.new()
	_note.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_note.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_note.grow_vertical = Control.GROW_DIRECTION_BOTH
	_note.visible = false
	hud.add_child(_note)
	_note_text = _label(18, _note)
	_note_text.custom_minimum_size = Vector2(460, 0)
	_note_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_veil = ColorRect.new()
	_veil.color = Color(0.09, 0.08, 0.12, 0.0)
	_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud.add_child(_veil)


func _refresh_ui(me: Dictionary) -> void:
	var goal: Dictionary = state["objective"]
	_goal.text = "Bosque del Cuervo  ·  %s\n%s" % [goal["act"], goal["text"]] if not String(goal["text"]).is_empty() else "Bosque del Cuervo"
	_point(goal["at"])
	if _talk.visible and state["enemies"].any(func(e: Dictionary) -> bool: return e["alive"] and e["state"] != EnemySim.State.IDLE):
		_talk_time -= get_process_delta_time()
		if _talk_time <= 0.0:
			_next_line()
	level_ui.show_state({"inventory": state["inventory"]})
	level_ui.blocked = not state["at_fire"]
	if level_ui.blocked and level_ui.is_open():
		level_ui.toggle()
	level_ui.hint.text = "Talento por elegir " + ("(T)" if state["at_fire"] else "(T, junto a una hoguera)")
	var lines := PackedStringArray()
	var materials: Dictionary = state["materials"]
	for name: String in materials:
		lines.append("%s  %d" % [name, materials[name]])
	_bag.text = "\n".join(lines)
	_quick.show_state(state["quick"])
	var focus: Dictionary = state["focus"]
	_prompt.visible = not focus.is_empty()
	_progress.visible = not focus.is_empty() and float(focus.get("progress", 0.0)) > 0.0
	if _prompt.visible:
		var verb: String = {"chest": "Abrir el cofre", "ore": "Picar", "herb": "Recoger", "wood": "Talar", "note": "Leer",
				"bonfire": "Encender la hoguera", "npc": "Hablar con", "clue": "Examinar", "captain": "Decidir sobre", "entrance": "Volver a la ciudad"}.get(focus["kind"], "Usar")
		var name := String(focus["name"])
		_prompt.text = "[F]  %s%s" % [verb, "" if name.is_empty() or focus["kind"] in ["bonfire", "entrance"] else ": " + name]
		var spot := camera.unproject_position(_at(focus["pos"], 0.0) + Vector3.UP * 2.2)
		_prompt.position = spot - Vector2(_prompt.size.x * 0.5, 24)
		_progress.position = spot + Vector2(-60, 4)
		_progress.value = focus.get("progress", 0.0)
	_prompt.visible = _prompt.visible and not _talk.visible and not _choice.visible
	_veil.color.a = move_toward(_veil.color.a, 0.0 if me["alive"] else 0.65, 0.02)


## Flecha en el borde de la pantalla hacia el objetivo, cuando no se ve.
func _point(at: Array) -> void:
	_arrow.visible = false
	if at.is_empty():
		return
	var size := get_viewport().get_visible_rect().size
	var spot := camera.unproject_position(_at(at, 0.0) + Vector3.UP * 0.8)
	if Rect2(Vector2.ZERO, size).grow(-60).has_point(spot):
		return
	var dir := (spot - size * 0.5).normalized()
	var reach := minf((size.x * 0.5 - 50.0) / maxf(absf(dir.x), 0.001), (size.y * 0.5 - 90.0) / maxf(absf(dir.y), 0.001))
	_arrow.visible = true
	_arrow.pivot_offset = _arrow.size * 0.5
	_arrow.position = size * 0.5 + dir * reach - _arrow.size * 0.5
	_arrow.rotation = dir.angle()
