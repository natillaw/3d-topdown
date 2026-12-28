extends LocalServer
## Servidor de un piso de la torre hecho a mano (data/floors/floor_NN.txt + .json). El cliente solo manda entradas
## (Dictionary) y recibe estado (Dictionary); para dibujar el mapa pide una vez `floor_view()`.
## El jugador, el kit, los eventos y los proyectiles son los de LocalServer.

## Los enemigos más lejos que esto (px) no viajan al cliente: no caben en pantalla.
const VIEW_RANGE := 800.0
const RESPAWN_DELAY := 2.6
const Acts := preload("res://net/floor_acts.gd")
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
var _said := {}
var inventory: InventoryApi
## Materiales ganados desde la última hoguera: la muerte se lleva una parte.
var since_fire: Dictionary = {}

var _objects: Array = []  # {id, kind, pos, name, use: Interactable|ResourceNode|null, spec, done}
var _focus: Dictionary = {}
var _known := 0  # bandidos ya vigilados
var _placed := 0  # bandidos del mapa; los que llegan después los ha llamado un jefe
var _interact_prev := false
var _drank := false  # en este tick se ha bebido o comido algo
var save_path := ""
var deed := ""          # lo que se decidió sobre el capitán en esta sesión
var choosing := false   # la pregunta sobre el capitán está en pantalla
var captain_defeats := 0 # veces que Ivo ha vencido: cada una le quita vida para el siguiente intento
var _captain_health := 0.0
var _dueling := false  # se estaba peleando con él (mientras el héroe vivía)
var _wave := -1         # oleada del puente en curso (-1: sin empezar)
var _wave_foes: Array = []


## `options`: "save_path" = la partida (se lee al entrar y se escribe al salir y en las hogueras). Sin partida (pruebas y
## capturas) el héroe es de la clase "class", al nivel del piso. "kit" = habilidades elegidas en esta sesión.
func _init(seed_value := 1, options := {}) -> void:
	super(seed_value, false, false)
	data = AuthoredFloor.meta(floor_number)
	acts = Acts.new(floor_number, data)
	layout = _build_layout()
	world.load_layout(layout)
	_link_objects()
	var player := world.player
	player.safe_zone = true
	save_path = String(options.get("save_path", ""))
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
	for enemy: EnemySim in world.enemies:
		if enemy.def_id == &"crow_captain":
			_captain_health = enemy.max_health
	_watch_enemies(0)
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


## Guarda el personaje (si hay dónde).
func save_progress() -> void:
	if not save_path.is_empty():
		ProgressStore.save_from(world.player, save_path)
		ProgressStore.save_floor(floor_number, advance(), save_path)


## El avance del piso, para volver a él: hogueras encendidas, enemigos caídos y cosas ya usadas.
func advance() -> Dictionary:
	var dead: Array = []
	for i in _placed:
		if not world.enemies[i].alive:
			dead.append(i)
	var used: Array = []
	for object: Dictionary in _objects:
		if _is_done(object):
			used.append(object["id"])
	var out := {"floor": floor_number, "captain_defeats": captain_defeats, "checkpoint": checkpoint, "dead": dead, "used": used, "time": time}
	out.merge(acts.to_dict())
	var boss := _boss_object()
	if not boss.is_empty():
		out["captain_at"] = [boss["pos"].x, boss["pos"].y]
	return out


## El piso ya se completó: se puede volver a por materiales.
func finished() -> bool:
	return acts.index >= acts.acts.size()


func restore(saved: Dictionary) -> void:
	if int(saved.get("floor", 0)) != floor_number:
		return
	acts.restore(saved)
	if acts.done.has("defend"):
		_mend()
	var boss := _boss_object()
	if not boss.is_empty() and saved.has("captain_at"):
		_move_object(boss, Vector2(saved["captain_at"][0], saved["captain_at"][1]))
	# Completado: bandidos y vetas vuelven; los cofres y lo del relato se quedan como están.
	var again := finished()
	for i: Variant in [] if again else saved.get("dead", []):
		if int(i) >= world.enemies.size():
			continue
		var enemy: EnemySim = world.enemies[int(i)]
		enemy.alive = false
		enemy.health = 0.0
		enemy.state = EnemySim.State.DEAD
		enemy.state_time = 100.0
	for id: Variant in saved.get("used", []):
		var use: Object = _objects[int(id)]["use"] if int(id) < _objects.size() else null
		if use is Interactable:
			use.done = true
		elif use is ResourceNode and not again:
			use.depleted = true
	captain_defeats = 0 if again else int(saved.get("captain_defeats", 0))
	_ease_captain()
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
	for group: Dictionary in data.get("groups", []):
		var center := _cell(grid, group["at"])
		var kinds: Array = (group["kinds"] as Array).filter(func(k: String) -> bool: return EnemyCatalog.has_enemy(StringName(k)))
		for i in kinds.size():
			var offset := Vector2.from_angle(TAU * i / kinds.size() + 0.7) * (34.0 if kinds.size() > 1 else 0.0)
			var at := center + offset if grid.is_walkable_point(center + offset) else center
			out.enemies.append({"id": StringName(kinds[i]), "position": at, "group": String(group["id"]), "boost": [health, damage]})
	for spec: Dictionary in data.get("bonfires", []):
		var use := _add_object("bonfire", grid, spec)
		out.interactables.append({"kind": "bonfire", "position": use["pos"], "channel": 1.2, "label": spec["name"]})
		out.obstacles.append(FloorLayout.campfire_obstacle(use["pos"]))
	for spec: Dictionary in data.get("chests", []):
		var use := _add_object("chest", grid, spec)
		out.interactables.append({"kind": "chest", "position": use["pos"], "channel": 0.8, "label": "Cofre"})
	for spec: Dictionary in data.get("notes", []):
		var use := _add_object("note", grid, spec)
		use["name"] = String(acts.entry("notes", String(spec["note"])).get("title", "Nota"))
		out.interactables.append({"kind": "note", "position": use["pos"], "channel": 0.3, "label": use["name"]})
	for spec: Dictionary in data.get("nodes", []):
		var node := ResourceNode.new(String(spec["kind"]), out.tier, _cell(grid, spec["at"]))
		var use := _add_object(node.look(), grid, spec)
		use["name"] = node.display_name()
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
	for act: Dictionary in data.get("acts", []):
		for step: Dictionary in act["steps"]:
			var items: Array = step.get("items", [])
			if step["type"] == "talk":
				items = [{"at": step["at"], "look": "npc"}]
			for item: Dictionary in items:
				var use := _add_object("npc" if step["type"] == "talk" else "clue", grid, item)
				use["step"] = step["id"]
				use["look"] = item["look"]
				use["name"] = acts.text("who", String(step["who"])) if step["type"] == "talk" else String(acts.entry("clues", String(item.get("clue", ""))).get("name", ""))
				out.interactables.append({"kind": "note", "position": use["pos"], "channel": 0.05 if step["type"] == "talk" else 0.8, "label": use["name"]})
	for act: Dictionary in data.get("acts", []):
		for step: Dictionary in act["steps"]:
			if step["type"] != "choice":
				continue
			var boss: Array = data.get("groups", []).filter(func(g: Dictionary) -> bool: return g["id"] == "capitan")
			var use := _add_object("captain", grid, {"at": boss[0]["at"]})
			use["step"] = step["id"]
			use["name"] = acts.text("who", "captain")
			out.interactables.append({"kind": "note", "position": use["pos"], "channel": 0.3, "label": use["name"]})
	_objects.append({"id": _objects.size(), "kind": "entrance", "pos": out.player_spawn + Vector2(-56, 16), "name": "Volver a la ciudad", "use": null, "spec": {}})
	return out


static func _cell(grid: TileGrid, at: Array) -> Vector2:
	return grid.cell_center(int(at[0]), int(at[1]))


## Los objetos del mundo se buscan luego por su sitio: CombatWorld crea los suyos al cargar.
func _add_object(kind: String, grid: TileGrid, spec: Dictionary) -> Dictionary:
	var out := {"id": _objects.size(), "kind": kind, "pos": _cell(grid, spec["at"]), "name": String(spec.get("name", spec.get("title", ""))), "use": null, "spec": spec}
	_objects.append(out)
	return out


func _link_objects() -> void:
	for object: Dictionary in _objects:
		for thing: Object in world.interactables + world.resource_nodes:
			if thing.position == object["pos"]:
				object["use"] = thing
		if object["kind"] == "bonfire" and bool(object["spec"].get("lit", false)) and object["use"] != null:
			object["use"].done = true


## ¿Se puede usar ya? Lo que pertenece a un paso, solo mientras ese paso está en curso.
func _on(object: Dictionary) -> bool:
	return not object.has("step") or acts.is_active(object["step"])


func _guarded(step: Dictionary) -> bool:
	var groups: Array = step.get("guard", [])
	return world.enemies.any(func(e: EnemySim) -> bool: return e.alive and e.group in groups)


func _step(id: String) -> Dictionary:
	for act: Dictionary in acts.acts:
		for step: Dictionary in act["steps"]:
			if step["id"] == id:
				return step
	return {}


## El capitán habla al empezar la pelea y a media vida (una vez cada cosa).
func _captain_talks() -> void:
	if finished():
		return
	if world.player.alive:
		_dueling = world.enemies.any(func(e: EnemySim) -> bool: return e.def_id == &"crow_captain" and e.alive and e.state != EnemySim.State.IDLE)
	for enemy: EnemySim in world.enemies:
		if enemy.def_id != &"crow_captain" or not enemy.alive:
			continue
		if enemy.state != EnemySim.State.IDLE and not _said.has("captain_intro"):
			_said["captain_intro"] = true
			_say("captain_intro")
		elif enemy.health < enemy.max_health * 0.5 and not _said.has("captain_half"):
			_said["captain_half"] = true
			_say("captain_half")


func _say(key: String) -> void:
	var lines := acts.dialog(key, world.player.class_id)
	if not lines.is_empty():
		_events.append({"t": "dialog", "lines": lines})


func _finish(step: Dictionary) -> void:
	if acts.complete(step["id"]):
		world.player.grant_floor_xp(floor_number, 1.0 / acts.acts.size())
		_events.append({"t": "notice", "text": acts.text("notices", "act_done")})
	save_progress()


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
		bridges.append({"rect": rect, "broken": bool(bridge.get("broken", false)) and not acts.done.has("defend")})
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
		"objects": _objects.map(func(o: Dictionary) -> Dictionary: return {"id": o["id"], "kind": o["kind"], "look": o.get("look", ""), "pos": to_array.call(o["pos"])}),
		"enemies": world.enemies.map(func(e: EnemySim) -> String: return String(e.def_id))}


# ── Simulación ───────────────────────────────────────────────────────────

func tick(input: Dictionary, delta := 1.0 / 60.0) -> Dictionary:
	var message := _message(input)
	var interact := bool(message.actions.get("interact", false))
	message.actions.erase("pickup")
	_focus = _nearest_object()
	world.pending_input = message
	_set_kit(0, message.kit)
	_use(interact)
	var chosen: Variant = message.actions.get("choose")
	if choosing and (chosen is int or chosen is float) and int(chosen) in [0, 1]:
		_decide(int(chosen))
	var health := world.player.health
	world.step(delta * world.pace)
	if _drank:
		_drank = false
		_events.append({"t": "drank", "healed": maxf(0.0, world.player.health - health)})
	time += delta
	_watch_enemies(_known)
	_captain_talks()
	_run_step()
	_touch_fires()
	for step: Dictionary in acts.active():
		if step["type"] == "reach" and world.player.alive and world.player.position.distance_to(_cell(layout.grid, step["at"])) <= float(step.get("radius", 4)) * 32.0:
			if step.get("complete", false):
				_complete_floor()
			_say(String(step.get("dialog", "")))
			_finish(step)
	_pick_up()
	_respawn(delta)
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
	var best_distance := USE_RANGE
	for object: Dictionary in _objects:
		if (_is_done(object) and object["kind"] != "note") or not _on(object):
			continue
		var distance := world.player.position.distance_to(object["pos"])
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
		elif _focus.has("step") and _guarded(_step(_focus["step"])):
			if not _interact_prev:
				_events.append({"t": "notice", "text": "Antes hay que acabar con quien lo vigila"})
		elif world.gather_node == null and (not _is_done(_focus) or _focus["kind"] == "note") and world.player.alive:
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
			"captain":
				used.done = false
				choosing = true
				var choice := acts.entry("choices", "captain")
				_events.append({"t": "choice", "prompt": String(choice.get("prompt", "")),
					"options": [String(choice["spare"]["label"]), String(choice["deliver"]["label"])]})
			"npc":
				used.done = false
				var step := _step(object["step"])
				_say(String(step["dialog"]))
				_finish(step)
			"clue":
				var step := _step(object["step"])
				var clue := acts.entry("clues", String(object["spec"].get("clue", "")))
				if not clue.is_empty():
					_events.append({"t": "note", "title": clue.get("name", ""), "text": clue.get("text", "")})
				if _objects.all(func(o: Dictionary) -> bool: return o.get("step", "") != step["id"] or _is_done(o)):
					if step.has("alerted") and acts.done.has(String(step["alerted"]["after"])):
						_say(String(step["alerted"]["dialog"]))  # el otro campamento cayó antes: aquí ya esperaban
					_say(String(step.get("dialog", "")))
					_finish(step)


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
	if _dueling:
		captain_defeats += 1
		_ease_captain()
	_wave = -1  # las oleadas del puente empiezan de nuevo
	for enemy: EnemySim in _wave_foes:
		enemy.alive = false
		enemy.state = EnemySim.State.DEAD
	_wave_foes = []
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
		foes.append(foe)
	var objects := _objects.map(func(o: Dictionary) -> Dictionary: return {"id": o["id"], "done": _is_done(o), "on": _on(o), "pos": [o["pos"].x, o["pos"].y]})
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
		"events": _events.duplicate()}


## Lo que hay que hacer ahora: acto, texto (con la cuenta) y hacia dónde (px), si hay un sitio.
func _objective() -> Dictionary:
	var steps := acts.active()
	if steps.is_empty():
		return {"act": "Piso completado", "text": "Recoge materiales; por la entrada se vuelve a Albor", "at": []}
	var act: Dictionary = acts.acts[acts.index]
	var step: Dictionary = steps[0]
	var key := String(act.get("objective", "")) if steps.size() > 1 else String(step["objective"])
	var items := _objects.filter(func(o: Dictionary) -> bool: return o.get("step", "") == step["id"])
	var left := items.filter(func(o: Dictionary) -> bool: return not _is_done(o))
	var count := items.size() - left.size()
	var total := items.size()
	if step["type"] == "defend":
		count = _wave + 1
		total = (step["waves"] as Array).size()
	var text := acts.text("objectives", key).replace("{n}", str(count)).replace("{total}", str(total))
	var at: Variant = null
	var from := world.player.position
	for other: Dictionary in steps:
		var points: Array = _objects.filter(func(o: Dictionary) -> bool: return o.get("step", "") == other["id"] and (o["kind"] == "npc" or not _is_done(o))) \
				.map(func(o: Dictionary) -> Vector2: return o["pos"])
		if other.has("at"):
			points = [_cell(layout.grid, other["at"])]
		for point: Vector2 in points:
			if at == null or point.distance_squared_to(from) < (at as Vector2).distance_squared_to(from):
				at = point
	# Si hay alguien a quien vencer antes, la flecha va a por él.
	var blockers: Array = []
	for other: Dictionary in steps:
		match String(other["type"]):
			"collect":
				blockers = blockers + world.enemies.filter(func(e: EnemySim) -> bool: return e.alive and e.group in other.get("guard", []))
			"defend":
				blockers = _wave_foes.filter(func(e: EnemySim) -> bool: return e.alive)
			"boss":
				blockers = world.enemies.filter(func(e: EnemySim) -> bool: return e.alive and e.def_id == &"crow_captain")
	if not blockers.is_empty() and (steps.size() == 1 or at == null or (at as Vector2).distance_to(from) < 400.0):
		at = null
		for enemy: EnemySim in blockers:
			if at == null or enemy.position.distance_squared_to(from) < (at as Vector2).distance_squared_to(from):
				at = enemy.position
	return {"act": acts.act_title(), "text": text, "at": [] if at == null else [at.x, at.y]}


func at_fire() -> bool:
	return _objects.any(func(o: Dictionary) -> bool: return o["kind"] == "bonfire" and o["pos"].distance_to(world.player.position) < 96.0)


## Lo que un paso hace en el mundo: las oleadas del puente y la caída del capitán.
func _run_step() -> void:
	for step: Dictionary in acts.active():
		match String(step["type"]):
			"defend":
				_defend(step)
			"boss":
				_boss(step)


## Versión sencilla: al llegar al puente entran las oleadas de una en una; vencida la última, está arreglado.
func _defend(step: Dictionary) -> void:
	if not world.player.alive:
		return
	if _wave < 0 and world.player.position.distance_to(_cell(layout.grid, step["at"])) > 6.0 * 32.0:
		return
	var left := _wave_foes.filter(func(e: EnemySim) -> bool: return e.alive)
	for enemy: EnemySim in left:
		if enemy.state == EnemySim.State.IDLE:
			enemy._aggro(false)  # el asalto no se vuelve a casa: si alguno pierde de vista, regresa a por ti
	if not left.is_empty():
		return
	var waves: Array = step["waves"]
	if _wave + 1 >= waves.size():
		_wave_foes = []
		_mend()
		_events.append({"t": "bridge"})
		_say(String(step.get("dialog", "")))
		_finish(step)
		return
	_wave += 1
	_wave_foes = []
	var spots: Array = step["spawn"]
	var kinds: Array = waves[_wave]
	for i in kinds.size():
		var enemy := world.add_enemy(StringName(kinds[i]), world.resolve_position(_cell(layout.grid, spots[i % spots.size()]), 16.0))
		enemy.group = "oleada"
		enemy._aggro(false)
		_wave_foes.append(enemy)
	_events.append({"t": "notice", "text": acts.text("notices", "ambush" if _wave == 0 else "wave")})


func _mend() -> void:
	for bridge: Dictionary in data.get("bridges", []):
		var rect: Array = bridge["rect"]
		for r in range(rect[1], rect[1] + rect[3]):
			for c in range(rect[0], rect[0] + rect[2]):
				layout.grid.set_cell(c, r, TileGrid.FLOOR)


func _boss(step: Dictionary) -> void:
	var captains := world.enemies.filter(func(e: EnemySim) -> bool: return e.def_id == &"crow_captain")
	if captains.is_empty() or captains.any(func(e: EnemySim) -> bool: return e.alive):
		return
	for enemy: EnemySim in world.enemies:  # caído el capitán, los suyos no siguen
		if enemy.alive and (enemy.summoned or enemy.group == String(step["group"])):
			enemy.alive = false
			enemy.state = EnemySim.State.DEAD
			enemy.died.emit()
	world.projectiles.clear()
	world.zones.clear()
	_move_object(_boss_object(), world.resolve_position(captains[0].position, 16.0))
	_finish(step)
	for other: Dictionary in acts.active():
		_say(String(other.get("dialog", "")))


## Red de seguridad: tras cada derrota, el capitán vuelve con menos vida (hasta la mitad como mucho).
func _ease_captain() -> void:
	var spec: Dictionary = data.get("captain_mercy", {})
	var share := maxf(float(spec.get("min", 1.0)), 1.0 - float(spec.get("per_defeat", 0.0)) * captain_defeats)
	for enemy: EnemySim in world.enemies:
		if enemy.def_id == &"crow_captain" and enemy.alive:
			enemy.max_health = _captain_health * share
			enemy.health = enemy.max_health


func _boss_object() -> Dictionary:
	for object: Dictionary in _objects:
		if object["kind"] == "captain":
			return object
	return {}


func _move_object(object: Dictionary, to: Vector2) -> void:
	object["pos"] = to
	if object["use"] != null:
		object["use"].position = to


func _decide(option: int) -> void:
	choosing = false
	for step: Dictionary in acts.active():
		if step["type"] != "choice":
			continue
		var key: String = ["spare", "deliver"][option]
		var outcome: Dictionary = step["outcomes"][key]
		deed = String(outcome["deed"])
		if not save_path.is_empty():
			var tower := ProgressStore.load_tower(save_path)
			tower.memory.record(deed, floor_number, outcome["tags"])
			ProgressStore.save_tower(tower, save_path)
		var reply := String((acts.entry("choices", String(step["choice"])).get(key, {}) as Dictionary).get("reply", ""))
		_events.append({"t": "dialog", "lines": [[acts.text("who", "captain"), reply]]})
		_finish(step)


func _complete_floor() -> void:
	var first := true
	if not save_path.is_empty():
		var tower := ProgressStore.load_tower(save_path)
		first = not tower.has_flag("artisans_rescued")
		tower.complete(floor_number)
		tower.set_flag("artisans_rescued")
		ProgressStore.save_tower(tower, save_path)
	if first:
		_give_first_piece()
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
	save_progress()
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
