extends LocalServer
## Servidor de un piso de la torre hecho a mano (data/floors/floor_NN.txt + .json). El cliente solo manda entradas
## (Dictionary) y recibe estado (Dictionary); para dibujar el mapa pide una vez `floor_view()`.
## El jugador, el kit, los eventos y los proyectiles son los de LocalServer.

## Los enemigos más lejos que esto (px) no viajan al cliente: no caben en pantalla.
const VIEW_RANGE := 800.0
const RESPAWN_DELAY := 2.6
const Acts := preload("res://net/floor_acts.gd")
const Steps := preload("res://net/floor_steps.gd")
## Distancia (px) a la que F usa un objeto.
const USE_RANGE := 56.0
const PICKUP_RANGE := 30.0
## Círculos de colisión de lo que hay en los campamentos (px).
const CAMP_RADIUS := {"tent": 26.0, "fire": 12.0, "banner": 7.0, "crate": 13.0, "sick": 90.0}

var floor_number := 1
var data: Dictionary = {}
var layout: FloorLayout
var checkpoint := 0
var time := 0.0
var acts: Acts
var steps: Steps
## La misión ({id, version, picks, flags}, la de TowerState.missions). `classic`: se juega floor_NN.json tal cual.
var mission: Dictionary = {}
var classic := true
var repeat := false     # se ha entrado a un piso ya completado: rinde menos y no hay premios
var inventory: InventoryApi
## Materiales ganados desde la última hoguera: la muerte se lleva una parte.
var since_fire: Dictionary = {}

var _objects: Array = []  # {id, key, kind, pos, name, use: Interactable|ResourceNode|null, spec, step?, extra?}
var _assembled: Dictionary = {}
var _groups: Array = []
var _sent := {}  # id de objeto -> true: los que el cliente conoce
var _pending: Array = []  # cambios de la torre para la próxima escritura: func(TowerState)
var _run_log: Object = null
var _focus: Dictionary = {}
var _known := 0  # bandidos ya vigilados
var _placed := 0  # bandidos del mapa; los que llegan después los ha llamado un jefe
var _interact_prev := false
var _drank := false  # en este tick se ha bebido o comido algo
var save_path := ""
var deed := ""          # lo que se decidió sobre el capitán en esta sesión
var choosing := false   # la pregunta sobre el capitán está en pantalla
var captain_defeats := 0 # veces que Ivo ha vencido: cada una le quita vida para el siguiente intento


## `options`: "save_path" = la partida (se lee al entrar y se escribe al salir y en las hogueras). Sin partida (pruebas y
## capturas) el héroe es de la clase "class", al nivel del piso. "kit" = habilidades elegidas en esta sesión.
## "mission" = id a forzar o misión guardada (sin él: la de la partida; sin partida, "clasico"). "assembled" = una misión ya
## montada (pruebas). "run_log" = objeto con record(tick, entrada) para anotar la partida.
func _init(seed_value := 1, options := {}) -> void:
	super(seed_value, false, false)
	data = AuthoredFloor.meta(floor_number)
	save_path = String(options.get("save_path", ""))
	_run_log = options.get("run_log")
	_load_mission(options)
	acts = Acts.new(floor_number, data, _assembled)
	acts.flags = mission["flags"]
	# La misión montada trae ya todos sus grupos.
	_groups = data.get("groups", []) if classic else _assembled.get("groups", [])
	steps = Steps.new(self, _groups)
	layout = _build_layout()
	world.load_layout(layout)
	_link_objects()
	var player := world.player
	player.safe_zone = true
	if not save_path.is_empty():
		ProgressStore.load_into(player, save_path)  # su clase, nivel y equipo, como en la ciudad
	else:
		var wanted := String(options.get("class", "warrior"))
		if wanted != player.class_id and class_ready(wanted):
			player.switch_class(wanted)
		player.set_level(int(data.get("level", 1)))
	player.safe_zone = false
	var kit: Dictionary = options.get("kit", {})
	if not kit.is_empty():
		player.choose_kit(kit)
	_kits[0] = kit
	player.reset(layout.player_spawn)
	_placed = world.enemies.size()
	_watch_enemies(0)
	steps.adopt_initial()
	player.material_gained.connect(_on_material)
	inventory = InventoryApi.new(player)
	player.flask_used.connect(func() -> void: _drank = true)
	player.consumable_used.connect(func(_id: String) -> void: _drank = true)
	player.consumable_failed.connect(_on_quick_failed)
	if not save_path.is_empty():
		restore(ProgressStore.load_floor(floor_number, save_path))
	world.interacted.connect(_on_used)
	world.resource_gathered.connect(func(node: ResourceNode, _id: String, _amount: int) -> void:
		_events.append({"t": "gathered", "pos": [node.position.x, node.position.y], "kind": node.look()}))
	world.notice.connect(func(text: String) -> void: _events.append({"t": "notice", "text": text}))
	_events.clear()
	for object: Dictionary in _objects:
		if _visible(object):
			_sent[object["id"]] = true


## Qué misión se juega. Con partida se sortea la primera vez (FloorMissions.ensure) y queda guardada.
func _load_mission(options: Dictionary) -> void:
	var wanted: Variant = options.get("mission")
	var given: Dictionary = options.get("assembled", {})
	var tower: TowerState = null if save_path.is_empty() else ProgressStore.load_tower(save_path)
	var key := str(floor_number)
	var saved: Dictionary = {} if tower == null else tower.missions.get(key, {})
	if not given.is_empty():
		var same := String(saved.get("id", "")) == String(given.get("id", ""))
		mission = saved if same else {"id": String(given.get("id", "")), "version": 1, "picks": {}, "flags": {}}
	elif wanted is Dictionary:
		mission = wanted
	elif wanted is String and not (wanted as String).is_empty():
		var player_seed := 0 if tower == null else tower.player_seed
		mission = saved if String(saved.get("id", "")) == wanted else FloorMissions.roll(floor_number, player_seed, wanted)
	elif tower != null:
		mission = FloorMissions.ensure(tower, floor_number, ProgressStore.load_floor(floor_number, save_path))
	if mission.is_empty():
		mission = {"id": "clasico", "version": 1, "picks": {}, "flags": {}}
	if not mission.has("flags"):
		mission["flags"] = {}
	if not given.is_empty():
		_assembled = given
	elif mission["id"] != "clasico":
		_assembled = FloorMissions.assemble(floor_number, mission)
		if _assembled.is_empty():
			push_warning("No se pudo montar la misión del piso %d: se juega la de siempre." % floor_number)
	classic = _assembled.is_empty()
	if tower != null:
		tower.missions[key] = mission
		ProgressStore.save_tower(tower, save_path)


## Guarda el personaje, el avance y lo que haya cambiado en la torre, todo en una sola escritura.
func save_progress() -> void:
	if save_path.is_empty():
		_pending.clear()
		return
	var parts := {"state": world.player.export_state(), "floor_%d" % floor_number: advance()}
	if not classic or not _pending.is_empty():
		var tower := ProgressStore.load_tower(save_path)
		for change: Callable in _pending:
			change.call(tower)
		if not classic:
			tower.missions[str(floor_number)] = mission
		parts["tower"] = tower.to_dict()
		_pending.clear()
	ProgressStore.save_parts(parts, save_path)


## El avance del piso, para volver a él: hogueras encendidas, enemigos caídos y cosas ya usadas. "clasico" guarda los
## enemigos y las cosas por número, como siempre; las demás misiones, por nombre.
func advance() -> Dictionary:
	var dead: Array = []
	if classic:
		for i in _placed:
			if not world.enemies[i].alive:
				dead.append(i)
	else:
		dead = steps.dead_keys()
	var used: Array = []
	for object: Dictionary in _objects:
		if _is_done(object):
			used.append(object["id"] if classic else object["key"])
	var out := {"floor": floor_number, "captain_defeats": captain_defeats, "checkpoint": checkpoint, "dead": dead, "used": used, "time": time}
	out.merge(acts.to_dict())
	if not classic:
		out.merge({"v": 2, "mission": mission["id"], "skipped": acts.skipped.keys(), "sides": acts.closed_sides.keys(),
				"alarmed": steps.alarmed.keys(), "joined": steps.joined.keys(), "mission_done": finished()})
	var boss := _boss_object()
	if classic and not boss.is_empty():
		out["captain_at"] = [boss["pos"].x, boss["pos"].y]
	elif not classic and steps.fell_at != Vector2.INF:
		out["captain_at"] = [steps.fell_at.x, steps.fell_at.y]
	return out


## El piso ya se completó: se puede volver a por materiales.
func finished() -> bool:
	return acts.index >= acts.acts.size()


func restore(saved: Dictionary) -> void:
	if int(saved.get("floor", 0)) != floor_number:
		return
	var named := int(saved.get("v", 1)) == 2
	if named == classic or (named and String(saved.get("mission", "")) != String(mission["id"])):
		return  # es el avance de otra misión
	acts.restore(saved)
	for id: String in acts.done:
		var step := steps.step_of(id)
		if not acts.skipped.has(id) and not step.is_empty() and bool(step.get("mends", step["type"] == "defend")):
			_mend()
	if saved.has("captain_at"):
		steps.fell_at = Vector2(saved["captain_at"][0], saved["captain_at"][1])
		steps.place_fallen()
	# Completado: bandidos y vetas vuelven; lo del relato se queda como está, y los cofres ya no dan nada.
	var again := finished()
	repeat = again
	world.yield_mult = float(data.get("repeat_yield", 1.0)) if again else 1.0
	for i: Variant in [] if again or named else saved.get("dead", []):
		if int(i) < world.enemies.size():
			Steps.kill(world.enemies[int(i)])
	var by_key := {}
	for object: Dictionary in _objects:
		by_key[object["key"]] = object
	for id: Variant in saved.get("used", []):
		var object: Dictionary = by_key.get(id, {}) if named else (_objects[int(id)] if int(id) < _objects.size() else {})
		var use: Object = object.get("use")
		if use is Interactable:
			use.done = true
		elif use is ResourceNode and not again:
			use.depleted = true
	if again:
		for object: Dictionary in _objects:
			if object["kind"] == "chest" and object["use"] != null:
				object["use"].done = true
	else:
		if named:
			for key: Variant in saved.get("dead", []):
				steps.dead[String(key)] = true
		for id: Variant in saved.get("alarmed", []):
			steps.alarmed[String(id)] = true
		for id: Variant in saved.get("joined", []):
			steps.joined[String(id)] = true
	captain_defeats = 0 if again else int(saved.get("captain_defeats", 0))
	steps.loaded()
	steps.ease()
	checkpoint = 0 if again else int(saved.get("checkpoint", 0))
	time = float(saved.get("time", 0.0))
	world.player.reset(_fire_spot(checkpoint))


# ── Carga ────────────────────────────────────────────────────────────────

func _build_layout() -> FloorLayout:
	var analysis := AuthoredFloor.build(floor_number)
	var grid := analysis.grid
	var out := FloorLayout.new()
	out.id = "tower_%d" % floor_number
	out.kind = FloorLayout.KIND_FLOOR
	out.floor_number = floor_number
	out.tier = TowerCatalog.tier_of_floor(floor_number)
	out.grid = grid
	out.size = grid.pixel_size()
	out.wall = 0.0
	out.play_area = Rect2(Vector2.ZERO, out.size)
	out.player_spawn = analysis.spawn_position()
	var health := float(data.get("enemy_health", 1.0))
	var damage := float(data.get("enemy_damage", 1.0))
	for group: Dictionary in _groups:
		if group.has("spawn_on"):
			continue
		var center := _cell(grid, group["at"])
		var kinds := Steps.kinds_of(group)
		for i in kinds.size():
			out.enemies.append({"id": StringName(kinds[i]), "position": Steps.placement(grid, center, i, kinds.size()), "group": String(group["id"]), "boost": [health, damage]})
	for spec: Dictionary in data.get("bonfires", []):
		var use := _add_object("bonfire", grid, spec, out)
		out.interactables.append({"kind": "bonfire", "position": use["pos"], "channel": 1.2, "label": spec["name"]})
		out.obstacles.append(FloorLayout.campfire_obstacle(use["pos"]))
	for spec: Dictionary in data.get("chests", []):
		var use := _add_object("chest", grid, spec, out)
		var hidden: Array = (_assembled.get("secret", {}) as Dictionary).get("chest", [])
		if not hidden.is_empty() and _cell(grid, hidden) == use["pos"]:
			use["secret_chest"] = true  # no existe a la vista hasta acabar la secreta
		out.interactables.append({"kind": "chest", "position": use["pos"], "channel": 0.8, "label": "Cofre"})
	for spec: Dictionary in data.get("notes", []):
		var use := _add_object("note", grid, spec, out)
		use["name"] = String(acts.entry("notes", String(spec["note"])).get("title", "Nota"))
		out.interactables.append({"kind": "note", "position": use["pos"], "channel": 0.3, "label": use["name"]})
	for spec: Dictionary in data.get("nodes", []):
		var node := ResourceNode.new(String(spec["kind"]), out.tier, _cell(grid, spec["at"]))
		var use := _add_object(node.look(), grid, spec)
		use["name"] = node.display_name()
		use["slot"] = out.resources.size()
		out.resources.append({"kind": spec["kind"], "position": use["pos"]})
	for camp: Dictionary in data.get("camps", []):
		out.obstacles.append({"position": _cell(grid, camp["fire"]), "radius": CAMP_RADIUS["fire"]})
		out.obstacles.append({"position": _cell(grid, camp["banner"]), "radius": CAMP_RADIUS["banner"]})
		for at: Array in camp["tents"]:
			out.obstacles.append({"position": _cell(grid, at), "radius": CAMP_RADIUS["tent"]})
		for at: Array in camp["crates"]:
			out.obstacles.append({"position": _cell(grid, at), "radius": CAMP_RADIUS["crate"]})
		if camp.has("sick"):
			out.obstacles.append({"position": _cell(grid, camp["sick"]), "radius": CAMP_RADIUS["sick"]})
	_add_step_objects(grid, out)
	_objects.append({"id": _objects.size(), "key": "entrance", "kind": "entrance", "pos": out.player_spawn + Vector2(-56, 16), "name": "Volver a la ciudad", "use": null, "spec": {}})
	return out


## Las cosas y la gente de los pasos, las preguntas y los extras.
func _add_step_objects(grid: TileGrid, out: FloorLayout) -> void:
	var list: Array = []
	for act: Dictionary in acts.acts:
		list.append_array(act["steps"])
	for side: Dictionary in acts.sides:
		list.append_array(side["steps"])
	for step: Dictionary in list:
		if step["type"] == "choice":
			continue
		var items: Array = (step.get("items", []) as Array).duplicate()
		if step["type"] == "talk":
			items = [{"at": step["at"], "look": step.get("look", "npc"), "who": step["who"]}]
		elif step["type"] == "search":
			# Por su sitio en el mapa: el orden de los datos delataría cuál es el bueno.
			items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				return int(a["at"][1]) * 1000 + int(a["at"][0]) < int(b["at"][1]) * 1000 + int(b["at"][0]))
		var names: Array = items.map(func(item: Dictionary) -> String: return String(acts.entry("clues", String(item.get("clue", ""))).get("name", "")))
		for i in items.size():
			var item: Dictionary = items[i]
			var talk: bool = step["type"] == "talk"
			var tail := "%d,%d" % [int(item["at"][0]), int(item["at"][1])] if step["type"] == "search" else String(item.get("id", str(i)))
			var use := _add_object(_step_kind(String(step["type"]), String(item["look"])), grid, item, out, "step:%s:%s" % [step["id"], tail])
			var who := String(item.get("who", ""))
			var title := acts.text("who", who) if talk or (not who.is_empty() and String(names[i]).is_empty()) else String(names[i])
			if step["type"] == "search" and names.count(names[0]) != names.size():
				title = ""  # los tres se llaman igual
			_label(use, out, step["id"], item["look"], who, title, 0.05 if talk else 0.8)
	for step: Dictionary in list:
		if step["type"] != "choice":
			continue
		var who := String(step.get("who", "captain"))
		var at: Variant = step.get("at")
		var look := String(step.get("look", "captain" if who == "captain" else "npc"))
		var use := _add_object(_step_kind("choice", look), grid, {"at": at if at != null else _boss_home(list)}, out, "choice:%s" % step["id"])
		_label(use, out, step["id"], "" if classic else look, who, acts.text("who", who), 0.3)
		use["fallen"] = at == null
	for spec: Dictionary in _assembled.get("extras", []):
		var use := _add_object("clue", grid, spec, out, "extra:%s" % spec["id"])
		_label(use, out, "", String(spec.get("look", "")), "", String(acts.entry("clues", String(spec.get("clue", ""))).get("name", "")), 0.8)
		use["extra"] = spec["id"]


func _label(object: Dictionary, out: FloorLayout, step: String, look: String, who: String, title: String, channel: float) -> void:
	if not step.is_empty():
		object["step"] = step
	object["look"] = look
	object["who"] = who
	object["name"] = title
	out.interactables[object["slot"]]["label"] = title
	out.interactables[object["slot"]]["channel"] = channel


static func _step_kind(type: String, look: String) -> String:
	if look == "npc":
		return "npc"
	if look.begins_with("captain"):
		return "captain"
	return "choice" if type == "choice" else "clue"


## Dónde está el grupo del jefe (para las preguntas sin sitio propio).
func _boss_home(list: Array) -> Array:
	var id := "capitan"
	for step: Dictionary in list:
		if step["type"] == "boss":
			id = step["group"]
	for group: Dictionary in _groups:
		if group["id"] == id:
			return group["at"]
	return [0, 0]


static func _cell(grid: TileGrid, at: Array) -> Vector2:
	return grid.cell_center(int(at[0]), int(at[1]))


## Con `out`, además se puede usar: "slot" es su puesto entre los interactuables del mundo.
func _add_object(kind: String, grid: TileGrid, spec: Dictionary, out: FloorLayout = null, key := "") -> Dictionary:
	var object := {"id": _objects.size(), "key": key, "kind": kind, "pos": _cell(grid, spec["at"]), "name": String(spec.get("name", spec.get("title", ""))), "use": null, "spec": spec}
	if key.is_empty():
		object["key"] = "%s:%d,%d" % [kind, int(spec["at"][0]), int(spec["at"][1])]
	if out != null:
		object["slot"] = out.interactables.size()
		if not kind in ["bonfire", "chest", "note"]:  # esos los apunta quien los crea
			out.interactables.append({"kind": "note", "position": object["pos"], "channel": 0.3, "label": object["name"]})
	_objects.append(object)
	return object


func _link_objects() -> void:
	for object: Dictionary in _objects:
		if object.has("slot"):
			var node: bool = object["kind"] in ["ore", "herb", "wood"]
			object["use"] = world.resource_nodes[object["slot"]] if node else world.interactables[object["slot"]]
		if object["kind"] == "bonfire" and bool(object["spec"].get("lit", false)) and object["use"] != null:
			object["use"].done = true


## ¿Se puede usar ya? Lo que pertenece a un paso, solo mientras ese paso está en curso.
func _on(object: Dictionary) -> bool:
	return not object.has("step") or acts.is_active(object["step"])


func _step(id: String) -> Dictionary:
	return steps.step_of(id)


func _say(key: String) -> void:
	var lines := acts.dialog(key, world.player.class_id)
	if not lines.is_empty():
		_events.append({"t": "dialog", "lines": lines})


func _is_done(object: Dictionary) -> bool:
	var use: Object = object["use"]
	if use is Interactable:
		return use.done
	return use is ResourceNode and use.depleted


## Dónde se aparece junto a una hoguera.
func _fire_spot(index: int) -> Vector2:
	var fires := _objects.filter(func(o: Dictionary) -> bool: return o["kind"] == "bonfire")
	if index <= 0 or index >= fires.size():
		return layout.player_spawn
	return world.resolve_position(fires[index]["pos"] + Vector2(-20, 28), PlayerSim.RADIUS)


## Todo lo que el cliente necesita para construir el escenario, una sola vez.
func floor_view() -> Dictionary:
	var grid := layout.grid
	var cells := PackedByteArray()
	cells.resize(grid.cols * grid.rows)
	for r in grid.rows:
		for c in grid.cols:
			cells[r * grid.cols + c] = grid.get_cell(c, r)
	var bridges: Array = []
	for bridge: Dictionary in data.get("bridges", []):
		var rect: Array = bridge["rect"]
		for r in range(rect[1], rect[1] + rect[3]):
			for c in range(rect[0], rect[0] + rect[2]):
				cells[r * grid.cols + c] = TileGrid.WATER
		bridges.append({"rect": rect, "broken": bool(bridge.get("broken", false)) and layout.grid.get_cell(rect[0] + 1, rect[1] + 1) != TileGrid.FLOOR})
	var to_array := func(p: Vector2) -> Array: return [p.x, p.y]
	var camps: Array = []
	for camp: Dictionary in data.get("camps", []):
		camps.append({"fire": to_array.call(_cell(grid, camp["fire"])), "banner": to_array.call(_cell(grid, camp["banner"])),
			"tents": (camp["tents"] as Array).map(func(at: Array) -> Array: return to_array.call(_cell(grid, at))),
			"crates": (camp["crates"] as Array).map(func(at: Array) -> Array: return to_array.call(_cell(grid, at))),
			"sick": to_array.call(_cell(grid, camp["sick"])) if camp.has("sick") else []})
	var exit := AuthoredFloor.build(floor_number).exit_position()
	return {"cols": grid.cols, "rows": grid.rows, "cells": cells, "spawn": to_array.call(layout.player_spawn),
		"exit": to_array.call(exit), "camps": camps, "bridges": bridges, "waterfalls": data.get("waterfalls", []), "theme": data.get("theme", {}),
		"objects": _objects.filter(_visible).map(_object_view),
		"enemies": world.enemies.map(func(e: EnemySim) -> String: return String(e.def_id))}


func _object_view(o: Dictionary) -> Dictionary:
	return {"id": o["id"], "kind": o["kind"], "look": o.get("look", ""), "who": o.get("who", ""), "pos": [o["pos"].x, o["pos"].y]}


## Lo que el cliente puede saber que existe: lo que está en juego y lo que ha quedado a la vista.
func _visible(object: Dictionary) -> bool:
	if object.has("secret_chest"):
		return acts.closed_sides.has("secret")
	if object.has("extra"):  # suelen estar junto a los sitios de una búsqueda: solo se saben al acercarse
		return _sent.has(object["id"]) or world.player.position.distance_to(object["pos"]) <= VIEW_RANGE
	if not object.has("step"):
		return true
	var id: String = object["step"]
	if acts.is_active(id):
		return true
	if not acts.done.has(id) or acts.skipped.has(id) or object["kind"] in ["captain", "choice"]:
		return false
	if object["kind"] != "npc":
		return _is_done(object)
	# La gente se queda donde estaba, salvo que ahora esté en otra parte.
	return not steps.is_follower(object["who"]) and not _objects.any(func(o: Dictionary) -> bool:
		return o != object and o.has("step") and acts.is_active(o["step"]) and (o.get("who", "") == object["who"] or o["pos"] == object["pos"]))


## Cuenta al cliente lo que aparece y lo que deja de estar.
func _show_objects() -> void:
	var add: Array = []
	var gone: Array = []
	for object: Dictionary in _objects:
		var id: int = object["id"]
		if _visible(object) == _sent.has(id):
			continue
		if _sent.erase(id):
			gone.append(id)
		else:
			_sent[id] = true
			add.append(_object_view(object))
	if not add.is_empty() or not gone.is_empty():
		_events.append({"t": "objects", "add": add, "gone": gone})


# ── Simulación ───────────────────────────────────────────────────────────

func tick(input: Dictionary, delta := 1.0 / 60.0) -> Dictionary:
	if _run_log != null:
		_run_log.record(world.tick, input.duplicate(true))
	var message := _message(input)
	var interact := bool(message.actions.get("interact", false))
	message.actions.erase("pickup")
	steps.sync()
	_focus = _nearest_object()
	world.pending_input = message
	_set_kit(0, message.kit)
	_use(interact)
	var chosen: Variant = message.actions.get("choose")
	if choosing and (chosen is int or chosen is float):
		steps.decide(int(chosen))
	var health := world.player.health
	world.step(delta * world.pace)
	if _drank:
		_drank = false
		_events.append({"t": "drank", "healed": maxf(0.0, world.player.health - health)})
	time += delta
	_watch_enemies(_known)
	steps.run(delta)
	_touch_fires()
	steps.reach()
	_pick_up()
	_respawn(delta)
	steps.sync()
	_show_objects()
	var state := snapshot()
	_events = []
	# Los talentos solo se eligen junto a una hoguera.
	var order: Variant = message.actions.get("inventory")
	var allowed: bool = at_fire() and order is Dictionary and order.get("op") == "talent"
	if inventory.serve(order if allowed else null, state):
		save_progress()
	return state


## Los bandidos no reaparecen solos, y su caída se cuenta al cliente.
func _watch_enemies(from: int) -> void:
	for i in range(from, world.enemies.size()):
		var enemy: EnemySim = world.enemies[i]
		enemy.respawns = false
		enemy.died.connect(_on_enemy_died.bind(i))
	_known = world.enemies.size()


func _nearest_object() -> Dictionary:
	var best := {}
	var best_distance := USE_RANGE * 2.0
	for object: Dictionary in _objects:
		# Quien ya dijo lo suyo puede repetirlo ("again"), pero lo pendiente va antes.
		var again: bool = not classic and object["kind"] == "npc" and object.has("step") and acts.done.has(object["step"]) \
				and _step(object["step"]).has("again")
		var pending: bool = (not _is_done(object) or object["kind"] == "note") and _on(object)
		if not (pending or again) or not _visible(object):
			continue
		var distance := world.player.position.distance_to(object["pos"])
		if distance > USE_RANGE:
			continue
		distance += USE_RANGE if again else 0.0
		if distance <= best_distance:
			best_distance = distance
			best = object
	return best


## Lo que hay en las teclas rápidas: {health|resource|food: {count, wait, total}}. La vida suma el frasco.
func _quick_view() -> Dictionary:
	var player := world.player
	var out := {}
	for quick: String in ["health", "resource", "food"]:
		var count := 0
		for id: String in ConsumableCatalog.quick_ids(quick, player.class_id):
			count += player.consumable_count(id)
		var group := quick
		if quick == "health" and player.flask_charges > 0:
			count += player.flask_charges
			group = "flask"
		out[quick] = {"count": count, "wait": float(player.potion_cooldowns.get(group, 0.0)), "total": maxf(ConsumableCatalog.cooldown(group), 0.01)}
	return out


func _on_quick_failed(reason: String) -> void:
	var why: String = {"full": "No te hace falta ahora", "cooldown": "Aún no: espera un momento", "none": "No llevas nada de eso"}.get(reason.get_slice(":", 1), "")
	if not why.is_empty():
		_events.append({"t": "notice", "text": why})


## F se mantiene: empieza a usar lo que hay delante y soltar lo corta.
func _use(interact: bool) -> void:
	if not interact:
		world.gather_node = null
	elif not _focus.is_empty():
		if _focus["kind"] == "entrance":
			if not _interact_prev:
				save_progress()
				_events.append({"t": "goto", "scene": "res://client/city.tscn"})
		elif _focus.has("step") and steps.guarded(_step(_focus["step"])):
			if not _interact_prev:
				_events.append({"t": "notice", "text": "Antes hay que acabar con quien lo vigila"})
		elif world.gather_node == null and (not _is_done(_focus) or _focus["kind"] == "note") and world.player.alive:
			if _focus["use"] is Interactable:  # si hay dos en el mismo sitio, el que está a la vista
				world.interactables.erase(_focus["use"])
				world.interactables.push_front(_focus["use"])
			world.try_click(_focus["pos"])
	_interact_prev = interact


func _on_used(used: Interactable) -> void:
	for object: Dictionary in _objects:
		if object["use"] != used:
			continue
		var at: Array = [used.position.x, used.position.y]
		match String(object["kind"]):
			"bonfire":
				var fires := _objects.filter(func(o: Dictionary) -> bool: return o["kind"] == "bonfire")
				checkpoint = fires.find(object)
				since_fire.clear()
				world.player.rest(1.0)
				world.player.refill_flask()
				save_progress()
				_events.append({"t": "bonfire", "name": object["name"], "pos": at})
			"chest":
				_open_chest(object, at)
			"note":
				used.done = false  # una nota se puede releer
				var tower := TowerState.new() if save_path.is_empty() else ProgressStore.load_tower(save_path)
				var note := FloorStory.note(String(object["spec"]["note"]), tower.flags, floor_number)
				_events.append({"t": "note", "title": note.get("title", ""), "text": note.get("text", "")})
				var flag := String(object["spec"].get("flag", ""))
				if not flag.is_empty() and not save_path.is_empty():
					tower.set_flag(flag)
					ProgressStore.save_tower(tower, save_path)
			_:
				if object.has("step") or object.has("extra"):
					steps.use(object, used)


func _open_chest(object: Dictionary, at: Array) -> void:
	var spec: Dictionary = object["spec"]
	var materials: Dictionary = spec.get("materials", {})
	for id: String in materials:
		world.player.add_material(id, int(materials[id]))
	if spec.has("gear") and world.player.bag_has_room():
		var rng := RandomNumberGenerator.new()
		rng.seed = int(object["id"]) * 977 + 13
		var item := ItemGen.roll_item(rng, 1, String(spec["gear"]), "", world.player.class_id)
		world.player.add_item(item)
		_events.append({"t": "item", "name": String(ItemCatalog.item(String(item["id"])).get("name", "Equipo")), "rarity": item["rarity"]})
	if spec.get("secret", false):
		_events.append({"t": "notice", "text": acts.text("notices", "secret_found")})
	_events.append({"t": "chest", "pos": at})
	save_progress()


func _on_material(id: String, amount: int) -> void:
	since_fire[id] = int(since_fire.get(id, 0)) + amount
	_events.append({"t": "material", "name": MaterialCatalog.display_name(id), "amount": amount})


func _on_enemy_died(uid: int) -> void:
	var enemy: EnemySim = world.enemies[uid]
	_events.append({"t": "enemy_died", "uid": uid, "from": [world.player.position.x, world.player.position.y],
		"pos": [enemy.position.x, enemy.position.y]})


## El equipo que cae se recoge al pasar por encima.
func _pick_up() -> void:
	var player := world.player
	for drop: LootDrop in world.loot_drops.duplicate():
		if player.alive and drop.can_pick_up() and player.bag_has_room() and player.position.distance_to(drop.position) <= PICKUP_RANGE:
			player.add_item(drop.item)
			world.loot_drops.erase(drop)
			_events.append({"t": "item", "name": String(drop.item.get("name", "Objeto")), "rarity": String(drop.item.get("rarity", "common"))})


## Muerte: a la última hoguera, sin una parte de los materiales recogidos desde ella. Equipo, mochila y nivel no se tocan.
func _respawn(delta: float) -> void:
	var player := world.player
	if player.alive:
		return
	_dead_for += delta
	if _dead_for < RESPAWN_DELAY:
		return
	_dead_for = 0.0
	var lost := lose_materials()
	choosing = false
	if steps.dueling:
		captain_defeats += 1
		steps.ease()
	steps.on_death()  # las oleadas del puente y las emboscadas empiezan de nuevo
	world.gather_node = null
	world.zones.clear()
	world.projectiles.clear()
	player.reset(_fire_spot(checkpoint))
	for enemy: EnemySim in world.enemies:
		if enemy.summoned:  # el jefe volverá a llamarlos
			enemy.alive = false
			enemy.state = EnemySim.State.DEAD
		elif enemy.alive:
			enemy.revive()  # vuelven a su sitio, enteros; los caídos se quedan caídos
	steps.after_respawn()
	save_progress()
	_events.append({"t": "respawn", "lost": lost})


func lose_materials() -> int:
	var fraction := float((data.get("death", {}) as Dictionary).get("material_loss", 0.5))
	var total := 0
	for id: String in since_fire:
		var amount := mini(roundi(float(since_fire[id]) * fraction), world.player.material_count(id))
		world.player.materials[id] = world.player.material_count(id) - amount
		total += amount
	since_fire.clear()
	return total


func snapshot() -> Dictionary:
	var player := world.player
	var foes: Array = []
	for i in world.enemies.size():
		var enemy: EnemySim = world.enemies[i]
		if enemy.position.distance_to(player.position) > VIEW_RANGE:
			continue
		var foe := _foe_view(enemy)
		foe["uid"] = i
		foe["calm"] = enemy.calm
		foe["watch"] = not enemy.watch.is_empty()
		foes.append(foe)
	var objects := _objects.filter(_visible).map(func(o: Dictionary) -> Dictionary: return {"id": o["id"], "done": _is_done(o), "on": _on(o), "pos": [o["pos"].x, o["pos"].y]})
	var drops := world.loot_drops.map(func(d: LootDrop) -> Dictionary:
		return {"position": [d.position.x, d.position.y], "rarity": String(d.item.get("rarity", "common"))})
	var focus := {}
	if not _focus.is_empty() and not _is_done(_focus) or _focus.get("kind", "") == "note":
		var use: Object = _focus["use"]
		var progress := 0.0
		if use != null and world.gather_node == use:
			progress = clampf(1.0 - world.gather_left / maxf(use.gather_seconds(), 0.01), 0.0, 1.0)
		focus = {"kind": _focus["kind"], "name": _focus["name"], "pos": [_focus["pos"].x, _focus["pos"].y], "progress": progress}
	var materials := {}
	for id: String in player.materials:
		if int(player.materials[id]) > 0:
			materials[MaterialCatalog.display_name(id)] = int(player.materials[id])
	var left := 0
	for enemy: EnemySim in world.enemies:
		left += int(enemy.alive)
	return {"tick": world.tick, "player": _view(player), "enemies": foes, "projectiles": _projectile_views(), "zones": _zone_views(),
		"objects": objects, "drops": drops, "focus": focus, "materials": materials, "bandits": left, "time": time,
		"objective": _objective(), "inventory": inventory.snapshot(), "at_fire": at_fire(), "quick": _quick_view(),
		"followers": steps.follower_views(), "events": _events.duplicate()}


## Lo que hay que hacer ahora: acto y texto (con la cuenta). El sitio no viaja (se lee y se mira), salvo con brújula.
func _objective() -> Dictionary:
	var active := acts.active()
	if active.is_empty():
		return {"act": "Piso completado", "text": "Recoge materiales; por la entrada se vuelve a Albor", "at": []}
	var act: Dictionary = acts.acts[acts.index]
	var needed := active.filter(func(s: Dictionary) -> bool: return not s.get("optional", false))
	var step: Dictionary = active[0] if needed.is_empty() else needed[0]
	var key := String(act.get("objective", "")) if needed.size() > 1 else String(step.get("objective", ""))
	var items := steps.items_of(step["id"])
	var count := items.filter(_is_done).size()
	var total := items.size()
	if step["type"] == "defend":
		count = steps.wave + 1
		total = (step["waves"] as Array).size()
	elif step["type"] == "sequence":
		total = steps.order_of(step).size()
	var text := "" if key.is_empty() else acts.text("objectives", key).replace("{n}", str(count)).replace("{total}", str(total))
	var at := steps.compass() if acts.flags.has("has_compass") else Vector2.INF
	return {"act": acts.act_title(), "text": text, "at": [] if at == Vector2.INF else [at.x, at.y]}


## El punto al que hay que ir ahora ([x, y] en px, o []). Solo para los bots: nunca sale hacia el cliente.
func objective_target() -> Array:
	var at := steps.target()
	return [] if at == Vector2.INF else [at.x, at.y]


func at_fire() -> bool:
	return _objects.any(func(o: Dictionary) -> bool: return o["kind"] == "bonfire" and o["pos"].distance_to(world.player.position) < 96.0)


func _mend() -> void:
	for bridge: Dictionary in data.get("bridges", []):
		var rect: Array = bridge["rect"]
		for r in range(rect[1], rect[1] + rect[3]):
			for c in range(rect[0], rect[0] + rect[2]):
				layout.grid.set_cell(c, r, TileGrid.FLOOR)


func _boss_object() -> Dictionary:
	for object: Dictionary in _objects:
		if object["kind"] == "captain":
			return object
	return {}


func _move_object(object: Dictionary, to: Vector2) -> void:
	object["pos"] = to
	if object["use"] != null:
		object["use"].position = to


## Piso completado: la marca en la torre, la primera pieza y la partida, en una sola escritura.
func _complete_floor() -> void:
	var first := true
	if not save_path.is_empty():
		first = not ProgressStore.load_tower(save_path).has_flag("artisans_rescued")
		var number := floor_number
		_pending.append(func(tower: TowerState) -> void:
			tower.complete(number)
			tower.set_flag("artisans_rescued"))
	if first:
		_give_first_piece()
	save_progress()
	_events.append({"t": "completed"})


## La primera vez, material para una pieza del oficio de tu clase: se vuelve a Albor pudiendo fabricar algo.
func _give_first_piece() -> void:
	var recipe := CraftApi.starter_recipe(world.player.class_id)
	if recipe.is_empty():
		return
	var cost := RecipeCatalog.cost_at(recipe, 1)
	var parts: Array = []
	for material: String in cost:
		world.player.add_material(material, int(cost[material]))
		parts.append("%d de %s" % [int(cost[material]), MaterialCatalog.display_name(material).to_lower()])
	_events.append({"t": "notice", "text": "Recibes material para una pieza de tu oficio: %s" % ", ".join(parts)})


## Pasar junto a una hoguera basta para volver a ella al caer (F además descansa y rellena el frasco).
func _touch_fires() -> void:
	if not world.player.alive:
		return
	var fires := _objects.filter(func(o: Dictionary) -> bool: return o["kind"] == "bonfire")
	for i in fires.size():
		if i != checkpoint and fires[i]["pos"].distance_to(world.player.position) < 96.0:
			checkpoint = i
			since_fire.clear()
			save_progress()
			_events.append({"t": "notice", "text": "%s: si caes, volverás aquí" % fires[i]["name"]})
