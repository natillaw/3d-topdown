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
const Props := preload("res://client/world/mission_props.gd")
## Acompañantes: a partir de esta velocidad (m/s) trotan en vez de andar.
const JOG_FROM := 2.6
const CHOICE_BOTTOM := 590.0  # donde acaba la pregunta: justo encima de las barras
## Qué se hace con un objeto sin nombre, según su `look`.
const LOOK_VERBS := {"cage": "Abrir la jaula", "cage_open": "Examinar la jaula", "cart": "Registrar la carreta", "cloth": "Coger el jirón",
		"embers": "Revolver las brasas", "tools": "Coger las herramientas", "planks": "Coger los tablones", "stash": "Registrar el escondite",
		"footprints": "Mirar las huellas", "rope": "Atar la cuerda", "horn": "Coger el cuerno", "waterskin": "Coger el odre",
		"medicine": "Coger la medicina", "herbs": "Coger las hierbas", "smelter": "Apagar el crisol", "note": "Leer la nota",
		"letter": "Leer la carta", "whistle": "Coger el silbato", "keys": "Coger las llaves", "pouch": "Coger la bolsa",
		"trap": "Desarmar el cepo", "deer": "Examinar el ciervo", "grave": "Examinar la tumba", "reins": "Examinar las riendas",
		"marker": "Examinar el mojón", "compass": "Coger la brújula", "sick_tent": "Ver al enfermo"}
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
var _goal_title: Label
var _goal_box: PanelContainer
var _goal_back: StyleBoxFlat
var _goal_shape := ""   # el objetivo sin cifras: si cambia, destello
var _flash := 0.0
var _needle := Props.Needle.new()
var _talk: PanelContainer
var _talk_name: Label
var _talk_line: Label
var _lines: Array = []
var level_ui := LevelUi.new()  # aviso de nivel y talentos (T, solo junto a una hoguera)
var _people := {}  # id de objeto -> {node, kneel: Fighter|null, captain}
var _followers := {}  # who -> {node: Fighter, to: Vector3, crouch}
var _crouch := Props.Crouch.new()
var _sneak_held := false
var _sneak_ring: MeshInstance3D
var _key_before := false
var _talk_time := 0.0  # peleando, las líneas pasan solas
var _choice: PanelContainer
var _choice_prompt: Label
var _choice_buttons: Array[Button] = []
var _chosen := -1       # respuesta elegida, pendiente de mandar
var _choice_count := 0
var _quick := QuickBar.new()
var _numbers_taken := false  # el número que eligió una respuesta no bebe mientras siga pulsado
var _captain: Fighter   # el capitán de rodillas, mientras se decide (misión de siempre)
var _completed := 0.0   # piso terminado: segundos que faltan para volver a Albor


func _ready() -> void:
	var options := {"class": KitPanel.hero_class, "save_path": "" if scripted_input.is_valid() else ProgressStore.client_path()}
	# Solo desarrollo: PIXELCOMBAT_MISSION=<id> fuerza una misión (rastro, fiebre, trato, fuga, sombra, clasico). Con
	# partida se queda guardada: úsalo con PIXELCOMBAT_PROGRESS.
	var forced := OS.get_environment("PIXELCOMBAT_MISSION")
	if OS.is_debug_build() and not forced.is_empty():
		options["mission"] = forced
	floor_server = FloorServer.new(1, options)
	server = floor_server
	view = floor_server.floor_view()
	super()
	_spare = foe
	_spare.visible = false
	_spare.process_mode = Node.PROCESS_MODE_DISABLED
	foes.resize(view["enemies"].size())  # cada uno se crea al verlo por primera vez
	_make_ui()
	for object: Dictionary in view["objects"]:
		_add_person(object)
	hero.skeleton.add_child(_crouch)
	_make_sneak_ring()


static func _can_sneak(id: String) -> bool:
	return bool(ClassCatalog.class_def(id).get("can_sneak", false))


## Arriba, los controles de combate de la clase; debajo, los del piso. El sigilo solo se anuncia a quien puede.
static func _help_text(id: String) -> String:
	var combat := String(ClassCatalog.class_def(id).get("help_es", "WASD moverse · cursor apuntar · clic atacar (mantener: golpe pesado) · clic der. defensa"))
	return "%s\nQ E R habilidades%s · F (mantener) usar, abrir, recoger y hablar · 1 2 3 pociones y comida · Esc volver a la ciudad" % [
			combat.get_slice("\n", 0), " · Ctrl sigilo" if _can_sneak(id) else ""]


## Gente de un objeto: personas, Ivo y quien esté dentro de una jaula. El dibujo de lo demás lo pone el escenario.
func _add_person(object: Dictionary) -> void:
	var id := int(object["id"])
	var kind := String(object["kind"])
	var look := String(object.get("look", ""))
	var who := String(object.get("who", ""))
	var record := {"kneel": null, "captain": kind == "captain"}
	var at := _at(object["pos"], 0.0)
	if kind == "captain" and look.is_empty():  # la de siempre: de rodillas
		if _captain == null:
			var made := _make_foe("crow_captain")
			_captain = made["fighter"]
		record["node"] = _captain
		record["kneel"] = _captain
	elif kind == "captain":
		record["node"] = Props.captain(self, "colgado" if look == "captain_hanging" else "sentado")
	elif kind == "npc" or (look == "cage" and not who.is_empty()):
		var person := Props.person(self, who)
		record["node"] = person
		person.rotation.y = PI / 4  # mirando a la cámara
		if who == "guide":  # herido: rodilla en tierra
			person.player.stop()  # su pose la compone el combatiente, no un clip
			person.set_process(true)
			person.face_to(Vector2(1, 1), true)
			record["kneel"] = person
		elif who in ["boy", "deserter"]:
			Props.play(person, "ual1/Crouch_Idle")
	else:
		return
	(record["node"] as Node3D).position = at
	_people[id] = record


## Lo que aparece y desaparece a media partida.
func _on_objects(add: Array, gone: Array) -> void:
	for raw: Variant in gone:
		var id := int(raw)
		scenery.remove_object(id)
		if _people.has(id):
			var node: Node3D = _people[id]["node"]
			_people.erase(id)
			if node == _captain:
				_captain.visible = false
				_captain.process_mode = Node.PROCESS_MODE_DISABLED
			else:
				node.queue_free()
	for object: Dictionary in add:
		scenery.add_object(object)
		_add_person(object)
		var id := int(object["id"])
		if _people.has(id):
			var node: Node3D = _people[id]["node"]
			var size := node.scale
			node.scale = size * 0.05
			node.visible = true
			node.process_mode = Node.PROCESS_MODE_INHERIT
			node.create_tween().tween_property(node, "scale", size, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		var at := _at(object["pos"], 0.0)
		if at.distance_to(hero.position) < 14.0:
			fx.art.dust(at, 0.9, "gold", 7)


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
			"_fury_ring": null, "_fury_next": 0.0, "cone": null, "tag": null, "calm": false, "idle": true}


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
		var number := [KEY_1, KEY_2, KEY_3].find(event.physical_keycode)
		if number < 0:
			number = [KEY_KP_1, KEY_KP_2, KEY_KP_3].find(event.physical_keycode)
		if number >= 0 and number < _choice_count:
			_choose(number)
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


## La gente y el capitán: dónde están y si se ven.
func _show_people(delta: float) -> void:
	var captain_here := false
	for object: Dictionary in state["objects"]:
		var record: Dictionary = _people.get(int(object["id"]), {})
		if record.is_empty():
			continue
		var node: Node3D = record["node"]
		node.position = _at(object["pos"], node.position.y if node != _captain else 0.0)
		node.visible = node.position.distance_to(hero.position) < 20.0 and (not record["captain"] or object["on"] or not object["done"])
		if node == _captain:
			node.visible = object["on"]
		node.process_mode = Node.PROCESS_MODE_INHERIT if node.visible else Node.PROCESS_MODE_DISABLED
		captain_here = captain_here or (record["captain"] and node.visible)
		var kneel: Fighter = record["kneel"]
		if node.visible and kneel != null:
			kneel.face_to(Vector2(0, 1) if kneel == _captain else Vector2(1, 1), true)
			kneel.pose(delta, Vector3.ZERO, false, false, true, "opened")
	if captain_here:  # su cuerpo no se queda tirado al lado
		for uid: int in _shown:
			if _shown[uid]["kind"] == "crow_captain" and not _shown[uid]["alive"]:
				foes[uid]["fighter"].visible = false


## Acompañantes: caminan suave entre las posiciones que manda el servidor y se agachan si hay pelea.
func _tick_followers(list: Array) -> void:
	var here := {}
	for follower: Dictionary in list:
		var who := String(follower["who"])
		here[who] = true
		if not _followers.has(who):
			var node := Props.person(self, who)
			node.position = _at(follower["pos"], 0.0)
			node.rotation.y = PI / 4
			_followers[who] = {"node": node, "to": node.position, "crouch": false}
		_followers[who]["to"] = _at(follower["pos"], 0.0)
		_followers[who]["crouch"] = follower["crouch"]
	for who: String in _followers.keys():
		if not here.has(who):
			fx.art.dust((_followers[who]["node"] as Node3D).position, 0.8)
			_followers[who]["node"].queue_free()
			_followers.erase(who)


func _move_followers(delta: float) -> void:
	for record: Dictionary in _followers.values():
		var node: Fighter = record["node"]
		var to: Vector3 = record["to"]
		var before := node.position
		node.position = to if before.distance_to(to) > 5.0 else before.lerp(to, 1.0 - exp(-14.0 * delta))
		var step := node.position - before
		var speed := Vector2(step.x, step.z).length() / maxf(delta, 0.001)
		if speed > 0.35:
			node.rotation.y = lerp_angle(node.rotation.y, atan2(step.x, step.z), minf(1.0, 12.0 * delta))
		if record["crouch"]:
			Props.play(node, "ual1/Crouch_Idle")
		elif speed > JOG_FROM:
			Props.play(node, "ual1/Jog_Fwd")
		else:
			Props.play(node, "ual1/Walk" if speed > 0.35 else "ual1/Idle")


## Quien vigila enseña hacia dónde mira (más corto si vas en sigilo); quien está en calma, el arma guardada y un aviso.
func _tick_watch(uid: int, enemy: Dictionary, sneaking: bool) -> void:
	var record: Dictionary = foes[uid]
	var fighter: Fighter = record["fighter"]
	var idle: bool = enemy["alive"] and enemy["state"] == EnemySim.State.IDLE
	var watching: bool = idle and enemy.get("watch", false)
	var cone: Node3D = record["cone"]
	if watching and cone == null:
		cone = Props.watch_cone()
		add_child(cone)
		record["cone"] = cone
	if cone != null:
		cone.visible = watching
		if watching:
			var definition := EnemyCatalog.enemy(StringName(enemy["kind"]))
			var reach: float = float(definition["ai"]["aggro_range"]) * float(enemy.get("notice", 0.55)) * PX
			if sneaking:
				reach *= PlayerSim.SNEAK_NOTICE
			cone.position = Vector3(fighter.position.x, 0.04, fighter.position.z)
			cone.rotation.y = atan2(enemy["facing"][0], enemy["facing"][1])
			(cone.get_node("cone") as Node3D).scale = Vector3(reach, 1.0, reach)
	# Te han visto.
	if record["idle"] and not idle and enemy["alive"] and enemy.get("watch", false):
		fx._number(fighter.position + Vector3.UP * 2.3, "¡!", ArtKit.PALETTE.flower_yellow, 1.6)
	record["idle"] = idle
	var calm: bool = enemy["alive"] and enemy.get("calm", false)
	if calm and record["tag"] == null:
		var tag := Label3D.new()
		tag.text = "en calma"
		tag.font_size = 30
		tag.outline_size = 10
		tag.pixel_size = 0.006
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag.modulate = ArtKit.PALETTE.holy
		tag.outline_modulate = ArtKit.PALETTE.pupil
		tag.position.y = 2.15
		tag.scale = Vector3.ONE / fighter.scale  # un solo tamaño, sea cual sea la talla del bandido
		fighter.add_child(tag)
		record["tag"] = tag
	if record["tag"] != null and calm != record["calm"]:
		(record["tag"] as Label3D).visible = calm
		if fighter.sword != null:
			fighter.sword.visible = not calm
		record["calm"] = calm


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
		if _can_sneak(String(state["player"]["class"])):
			message["actions"]["sneak"] = Input.is_physical_key_pressed(KEY_CTRL)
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
	_sneak_held = bool(message["actions"].get("sneak", false))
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
	_tick_followers(state.get("followers", []))


func _on_floor_event(event: Dictionary) -> void:
	match String(event["t"]):
		"choice":
			_choice_prompt.text = String(event["prompt"])
			_choice_count = mini((event["options"] as Array).size(), _choice_buttons.size())
			for i in _choice_buttons.size():
				_choice_buttons[i].visible = i < _choice_count
				if i < _choice_count:
					_choice_buttons[i].text = "%d.  %s" % [i + 1, event["options"][i]]
			_choice.visible = true
		"objects":
			_on_objects(event["add"], event["gone"])
		"bridge":
			scenery.mend_bridge()
			for bridge: Dictionary in view["bridges"]:
				var rect: Array = bridge["rect"]
				for i in 4:
					fx.art.dust(Vector3(rect[0] + rect[2] * (i + 0.5) / 4.0, 0.05, rect[1] + rect[3] * 0.5) * Vector3(Forest.CELL, 1.0, Forest.CELL), 1.6)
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
	# Agachado: solo quien puede, y sin atacar ni defenderse.
	var sneaking: bool = _sneak_held and me["alive"] and int(me["state"]) == PlayerSim.AttackState.IDLE and not me["blocking"]
	_crouch.wanted = sneaking
	_sneak_ring.visible = sneaking
	_sneak_ring.position = hero.position + Vector3.UP * 0.03
	for uid: int in foes.size():
		if foes[uid] != null and foes[uid]["cone"] != null:
			(foes[uid]["cone"] as Node3D).visible = false
	for uid: int in _shown:
		_tick_watch(uid, _shown[uid], sneaking)
	_move_followers(delta)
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
	hud._help.text = _help_text(String(me["class"]))  # el HUD pone la de la arena al cambiar de clase
	_show_people(delta)
	if _completed > 0.0 and not _talk.visible:
		_completed -= delta
		if _completed <= 0.0:
			floor_server.save_progress()
			_go("res://client/city.tscn")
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


## Sombra suave bajo el héroe mientras va en sigilo.
func _make_sneak_ring() -> void:
	var disc := CylinderMesh.new()
	disc.top_radius = 0.6
	disc.bottom_radius = 0.6
	disc.height = 0.01
	disc.radial_segments = 24
	disc.rings = 0
	var shade := _flat_material(Color(ArtKit.PALETTE.pupil, 0.42))
	shade.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	disc.material = shade
	_sneak_ring = MeshInstance3D.new()
	_sneak_ring.mesh = disc
	_sneak_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sneak_ring.visible = false
	add_child(_sneak_ring)


func _make_ui() -> void:
	_goal_box = PanelContainer.new()
	_goal_back = StyleBoxFlat.new()
	_goal_back.bg_color = Color(ArenaHud.PANEL, 0.82)
	_goal_back.set_corner_radius_all(8)
	_goal_back.set_content_margin_all(8)
	_goal_back.set_border_width_all(2)
	_goal_back.border_color = Color(ArenaHud.GOLD, 0.25)
	_goal_box.add_theme_stylebox_override("panel", _goal_back)
	_goal_box.position = Vector2(14, 60)
	_goal_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(_goal_box)
	var goal_rows := VBoxContainer.new()
	goal_rows.add_theme_constant_override("separation", 0)
	_goal_box.add_child(goal_rows)
	_goal_title = _label(13, goal_rows)
	_goal_title.add_theme_color_override("font_color", ArenaHud.DIM)
	_goal = _label(21, goal_rows)
	_goal.custom_minimum_size = Vector2(390, 0)
	_goal.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_bag = _label(14, hud)
	_needle.visible = false
	hud.add_child(_needle)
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
	_choice.position = Vector2(340, CHOICE_BOTTOM)
	_choice.custom_minimum_size = Vector2(600, 0)
	_choice.visible = false
	hud.add_child(_choice)
	var options := VBoxContainer.new()
	options.add_theme_constant_override("separation", 10)
	_choice.add_child(options)
	_choice_prompt = _label(19, options)
	_choice_prompt.custom_minimum_size = Vector2(570, 0)
	_choice_prompt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for i in 3:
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
	_show_goal(goal)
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
				"bonfire": "Encender la hoguera", "npc": "Hablar con", "clue": "Examinar", "captain": "Decidir sobre", "choice": "Decidir sobre",
				"entrance": "Volver a la ciudad"}.get(focus["kind"], "Usar")
		var name := String(focus["name"])
		if focus["kind"] == "clue" and name.is_empty():
			verb = LOOK_VERBS.get(scenery.look_near(_at(focus["pos"], 0.0)), verb)
		if focus["kind"] == "clue" and not name.is_empty():
			_prompt.text = "[F]  " + name  # el nombre de una pista ya dice qué se hace
		else:
			_prompt.text = "[F]  %s%s" % [verb, "" if name.is_empty() or focus["kind"] in ["bonfire", "entrance"] else ": " + name]
		_prompt.reset_size()
		var spot := camera.unproject_position(_at(focus["pos"], 0.0) + Vector3.UP * 2.2)
		_prompt.position = spot - Vector2(_prompt.size.x * 0.5, 24)
		_progress.position = spot + Vector2(-60, 4)
		_progress.value = focus.get("progress", 0.0)
	_prompt.visible = _prompt.visible and not _talk.visible and not _choice.visible
	if _choice.visible:  # ceñido a su contenido y por encima de la vida y las habilidades
		_choice.reset_size()
		_choice.position.y = CHOICE_BOTTOM - _choice.size.y
	_veil.color.a = move_toward(_veil.color.a, 0.0 if me["alive"] else 0.65, 0.02)


## El objetivo de arriba. Sin flecha, el texto es la guía: destella fuerte al cambiar y poco al avanzar la cuenta.
func _show_goal(goal: Dictionary) -> void:
	var text := String(goal["text"])
	_goal_title.text = "Bosque del Cuervo" if text.is_empty() else "Bosque del Cuervo  ·  %s" % goal["act"]
	if text != _goal.text:
		var shape := text.get_slice(" (", 0)
		_flash = maxf(_flash, 1.0 if shape != _goal_shape else 0.45)
		_goal_shape = shape
		_goal.text = text
		_goal.visible = not text.is_empty()
		_goal_box.reset_size()
	_flash = move_toward(_flash, 0.0, get_process_delta_time() / 2.2)
	var glow := _flash * (0.7 + 0.3 * sin(_flash * 22.0))
	_goal_back.border_color = Color(ArenaHud.GOLD, 0.25 + 0.75 * glow)
	_goal_back.bg_color = Color(ArenaHud.PANEL, 0.82).lerp(Color(ArtKit.PALETTE.leather, 0.95), glow)
	_goal_back.set_border_width_all(2 + roundi(2.0 * glow))
	_goal.add_theme_color_override("font_color", ArenaHud.TEXT.lerp(ArenaHud.GOLD, glow))
	var under := _goal_box.position.y + _goal_box.size.y + 6.0
	level_ui.hint.position = Vector2(14, under)
	_bag.position = Vector2(14, under + 24.0)


## Solo con la brújula encontrada llega el sitio: una aguja junto al objetivo, no una flecha de guía.
func _point(at: Array) -> void:
	_needle.visible = not at.is_empty()
	if at.is_empty():
		return
	_needle.position = Vector2(_goal_box.position.x + _goal_box.size.x + 12.0, _goal_box.position.y)
	var to := _at(at, 0.0)
	if hero.position.distance_to(to) > 0.5:
		_needle.angle = (camera.unproject_position(to) - camera.unproject_position(Vector3(hero.position.x, 0.0, hero.position.z))).angle()
