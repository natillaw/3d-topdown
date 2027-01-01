extends SceneTree
## godot --headless --path . -s res://tests/test_floor_steps.gd
## El motor de pasos del piso (net/floor_steps.gd): cada tipo de paso y cada campo con una misión de prueba, guardar y
## volver a mitad, que el cliente no reciba nada que destripe, repetir rinde menos, la vista de quien vigila y las
## 30 variantes de las cinco misiones de verdad, recorridas de un tirón y saliendo a cada rato. Los pasos se juegan
## teletransportando al héroe y quitando de en medio a quien haga falta.

const FloorServer := preload("res://net/floor_server.gd")
const ArcherKit := preload("res://game/sim/kits/archer_kit.gd")
var PATH := "user://test_floor_steps_%d.json" % OS.get_process_id()  # otro puede estar pasando la suite a la vez

var fails := 0


func check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
		printerr("FAIL ", what)


func _initialize() -> void:
	if not OS.get_cmdline_user_args().is_empty():
		_test_missions()
		_done()
		return
	_test_steps()
	_test_found()
	_test_blink()
	_test_quiet()
	_test_escort()
	_test_saving()
	_test_vision()
	_test_repeat()
	_test_classic()
	_test_missions()
	_done()


func _done() -> void:
	DirAccess.remove_absolute(PATH)
	print("test_floor_steps: ", fails, " fallos")
	quit(1 if fails else 0)


# ── Misión de prueba ─────────────────────────────────────────────────────

func _mission(acts: Array, extra := {}) -> Dictionary:
	var out := {"id": "prueba", "acts": acts, "groups": [], "sides": [], "secret": {}, "extras": [], "story": {
		"who": {"guide": "Nuno", "captain": "Ivo", "lena": "Lena", "brann": "Brann", "dealer": "El del trato"},
		"acts": {"a1": "Uno", "a2": "Dos", "a3": "Tres"},
		"objectives": {"o": "Paso {n}/{total}", "p": "Acto"},
		"dialogs": {"hi": [["guide", "hola"]], "more": [["guide", "otra vez"]], "end": [["guide", "hecho"]], "w1": [["guide", "mal 1"]],
			"w2": [["guide", "mal 2"]], "hint": [["guide", "está allí"]], "go": [["guide", "empieza"]], "alarm": [["guide", "¡alarma!"]], "bad": [["guide", "no"]]},
		"clues": {"c": {"name": "Un bulto", "text": "Nada aquí."}, "n": {"name": "Mojón", "text": ""}},
		"choices": {"q": {"prompt": "¿Qué?", "a": {"label": "A", "reply": "ra"}, "b": {"label": "B", "reply": "rb"}, "c": {"label": "C", "reply": "rc"}}},
		"notices": {"act_done": "Acto hecho", "secret_found": "Secreto", "ambush": "¡Emboscada!", "wave": "Otra"}}}
	out.merge(extra, true)
	return out


## Servidor con una misión de prueba; con `path`, guardando.
func _server(mission: Dictionary, path := "", more := {}) -> FloorServer:
	var options := {"assembled": mission}
	if not path.is_empty():
		options["save_path"] = path
	options.merge(more, true)
	var server := FloorServer.new(1, options)
	server.tick(_input())
	return server


func _input(actions := {}) -> Dictionary:
	var message := InputMessage.new()
	message.actions = actions
	return message.to_dict()


func _ticks(server: FloorServer, n := 1, actions := {}) -> Array:
	var events: Array = []
	for i in n:
		server.world.player.health = server.world.player.max_health
		events.append_array(server.tick(_input(actions))["events"])
	return events


func _cell(server: FloorServer, at: Array) -> Vector2:
	return server.layout.grid.cell_center(int(at[0]), int(at[1]))


func _go(server: FloorServer, to: Vector2) -> void:
	server.world.player.position = server.world.resolve_position(to, PlayerSim.RADIUS)


## Quita de en medio a los enemigos (menos a los jefes, salvo que se pida).
func _clear(server: FloorServer, bosses := false) -> void:
	for enemy: EnemySim in server.world.enemies:
		if bosses or enemy.def_id != &"crow_captain":
			enemy.alive = false
			enemy.state = EnemySim.State.DEAD


func _objects(server: FloorServer, step: String) -> Array:
	return server._objects.filter(func(o: Dictionary) -> bool: return o.get("step", "") == step)


func _object(server: FloorServer, step: String, id: String) -> Dictionary:
	return _objects(server, step).filter(func(o: Dictionary) -> bool: return String(o["spec"].get("id", "")) == id)[0]


## Junto al objeto, mantiene F lo que dura usarlo.
func _use(server: FloorServer, object: Dictionary) -> Array:
	_go(server, object["pos"] + Vector2(0, 20))
	var events := _ticks(server, 1)
	server.world.player.position = object["pos"] + Vector2(0, 14)
	var seen := 0
	for i in 150:
		var got := _ticks(server, 1, {"interact": true})
		events.append_array(got)
		seen += got.filter(func(e: Dictionary) -> bool: return e["t"] in ["dialog", "note", "choice", "objects"]).size()
		if server._is_done(object) or seen > 0 or server.choosing:
			break
	events.append_array(_ticks(server, 2))
	return events


func _said(events: Array, line: String) -> bool:
	return events.any(func(e: Dictionary) -> bool: return e["t"] == "dialog" and (e["lines"] as Array).any(func(l: Array) -> bool: return l[1] == line))


func _has(events: Array, type: String) -> bool:
	return events.any(func(e: Dictionary) -> bool: return e["t"] == type)


func _alive(server: FloorServer, group: String) -> Array:
	return server.world.enemies.filter(func(e: EnemySim) -> bool: return e.alive and e.group == group)


# ── Tipos de paso y campos comunes ───────────────────────────────────────

func _test_steps() -> void:
	DirAccess.remove_absolute(PATH)
	var mission := _mission([
		{"id": "a1", "steps": [
			{"id": "talk", "type": "talk", "objective": "o", "who": "guide", "at": [20, 103], "dialog": "hi", "again": "more", "dialog_start": "go",
				"flag": "met", "xp": 0.05, "reward": {"materials": {"ore_t1": 2}, "gold": 7}, "deeds": [{"deed": "met_nuno", "tags": ["mercy"]}],
				"spawns": [{"at": [22, 102], "kinds": ["bandit_thug"]}]},
			{"id": "never", "type": "reach", "objective": "o", "at": [20, 100], "only": {"not_flag": "met"}, "deeds": [{"deed": "never"}]},
			{"id": "find", "type": "search", "objective": "o", "dialog": "end", "dialog_wrong": {"1": "w1", "2": "w2"}, "dialog_hint": "hint",
				"wrong_spawns": ["bandit_thug", "bandit_archer"], "items": [
				{"at": [47, 72], "good": true, "look": "stash", "clue": "c"}, {"at": [22, 75], "look": "stash", "clue": "c"}, {"at": [33, 96], "look": "stash", "clue": "c"}]}]},
		{"id": "a2", "steps": [
			{"id": "extra_bit", "type": "collect", "objective": "o", "optional": true, "items": [{"at": [36, 90], "look": "herbs"}]},
			{"id": "order", "type": "sequence", "order": ["y", "x"], "objective": "o", "dialog": "end", "dialog_wrong": "bad", "items": [
				{"id": "x", "at": [49, 73], "look": "marker", "clue": "n"}, {"id": "y", "at": [47, 73], "look": "marker", "clue": "n"}]}]},
		{"id": "a3", "steps": [
			{"id": "fight", "type": "boss", "objective": "o", "group": "boss", "dialog": "end", "mends": true},
			{"id": "pick", "type": "choice", "objective": "o", "choice": "q", "who": "captain", "dialog_start": "go", "outcomes": {
				"a": {"deeds": [{"deed": "spared_captain", "tags": ["mercy"]}], "flag": "chose_a"},
				"b": {"deeds": {"deed": "delivered_captain", "tags": ["justice"]}},
				"c": {"deeds": []}}},
			{"id": "after", "type": "reach", "objective": "o", "at": [118, 40], "radius": 3, "only": {"flag": "chose_a"}, "dialog": "end"},
			{"id": "leave", "type": "reach", "objective": "o", "at": [151, 11], "radius": 3, "dialog": "end", "complete": true}]}],
		{"groups": [{"id": "boss", "at": [120, 36], "kinds": ["crow_captain", "bandit_thug"], "spawn_on": "fight"}],
		"sides": [{"id": "side", "from_act": 0, "deed": "found_thing", "tags": ["kind"], "steps": [
			{"id": "side_get", "type": "collect", "items": [{"at": [30, 96], "look": "pouch"}], "reward": {"materials": {"hide_t1": 2}}}]}],
		"secret": {"from_act": 1, "deed": "sang", "tags": [], "chest": [152, 102], "order": ["q", "r"], "steps": [
			{"id": "stones", "type": "sequence", "order": "1", "items": [{"id": "r", "at": [64, 70], "look": "marker"}, {"id": "q", "at": [62, 70], "look": "marker"}]}]},
		"extras": [{"id": "compass", "at": [24, 100], "look": "compass", "flag": "has_compass"},
			{"id": "bundle", "at": [24, 103], "look": "pouch", "clue": "c", "reward": {"gold": 3}}]})
	var server := FloorServer.new(1, {"assembled": mission, "save_path": PATH, "run_log": Log.new()})
	var log_book: Log = server._run_log
	var view: Dictionary = server.floor_view()
	_spoilers(view, "floor_view")
	check((view["objects"] as Array).all(func(o: Dictionary) -> bool: return o.has("who") and o.has("look")), "floor_view manda who y look")
	var visible_ids: Array = (view["objects"] as Array).map(func(o: Dictionary) -> int: return o["id"])
	check(_objects(server, "find").all(func(o: Dictionary) -> bool: return not o["id"] in visible_ids), "lo que aún no toca no viaja")
	var far := _server(_mission([{"id": "a1", "steps": [{"id": "r", "type": "reach", "objective": "o", "at": [151, 11]}]}],
			{"extras": [{"id": "far", "at": [120, 36], "look": "pouch"}]}))
	var bundle: Dictionary = far._objects.filter(func(o: Dictionary) -> bool: return o.get("extra", "") == "far")[0]
	check(not far.floor_view()["objects"].any(func(o: Dictionary) -> bool: return o["id"] == bundle["id"]), "un extra lejano no se sabe")
	_go(far, bundle["pos"] + Vector2(0, 100))
	check(_ticks(far).any(func(e: Dictionary) -> bool: return e["t"] == "objects"), "al acercarse, aparece")
	var first: Dictionary = server.tick(_input())
	check(log_book.count == 1, "run_log apunta cada tick")
	check(_said(first["events"], "empieza"), "dialog_start al activarse el paso")
	check(_alive(server, "s:talk:0").size() == 1 and _alive(server, "s:talk:0")[0].state != EnemySim.State.IDLE, "spawns: entran atacando")
	_clear(server)
	var xp := Progression.total_xp_for_level(server.world.player.level) + server.world.player.xp
	var gold: int = server.world.player.gold
	var ore: int = server.world.player.material_count("ore_t1")
	var events := _use(server, _objects(server, "talk")[0])
	var me: PlayerSim = server.world.player
	check(_said(events, "hola") and server.acts.done.has("talk") and server.acts.flags.has("met"), "talk: diálogo y flag")
	check(me.gold == gold + 7 and me.material_count("ore_t1") == ore + 2, "reward de un paso")
	check(Progression.total_xp_for_level(me.level) + me.xp > xp, "xp de un paso")
	check(ProgressStore.load_tower(PATH).memory.count("met_nuno") == 1, "deeds en la memoria")
	check(ProgressStore.load_tower(PATH).missions["1"]["flags"].has("met"), "las marcas se guardan con la misión")
	check(server.acts.skipped.has("never") and ProgressStore.load_tower(PATH).memory.count("never") == 0, "only: el paso que no toca se salta")
	check(_said(_use(server, _objects(server, "talk")[0]), "otra vez"), "again al volver a hablar")

	# La búsqueda: dos fallos y el bueno.
	var items := _objects(server, "find")
	var wrong := items.filter(func(o: Dictionary) -> bool: return not o["spec"].get("good", false))
	var good: Dictionary = items.filter(func(o: Dictionary) -> bool: return o["spec"].get("good", false))[0]
	check(items[0]["pos"].y <= items[1]["pos"].y and items[1]["pos"].y <= items[2]["pos"].y, "los sitios van por posición, no por el orden de los datos")
	check(items.all(func(o: Dictionary) -> bool: return o["name"] == items[0]["name"] and o["look"] == "stash"), "los tres se ven igual")
	_clear(server)
	events = _use(server, wrong[0])
	check(_said(events, "mal 1") and not _said(events, "está allí") and _has(events, "note"), "primer fallo")
	var bad := _alive(server, "mal_sitio")
	check(bad.size() == 2 and bad.all(func(e: EnemySim) -> bool:
		return e.state != EnemySim.State.IDLE and e.position.distance_to(wrong[0]["pos"]) > 60.0 and e.position.distance_to(wrong[0]["pos"]) < 220.0), "wrong_spawns: atacan alrededor")
	check(not (server.advance()["dead"] as Array).any(func(k: String) -> bool: return k.begins_with("mal_sitio")), "y no se guardan")
	_clear(server)
	events = _use(server, wrong[1])
	check(_said(events, "mal 2") and _said(events, "está allí"), "segundo fallo y pista dicha")
	_clear(server)
	events = _use(server, good)
	check(_said(events, "hecho") and server.acts.index == 1, "search acaba con el bueno")

	# Secuencia, paso opcional y secundaria.
	var optional_id: int = _objects(server, "extra_bit")[0]["id"]
	check(server.acts.is_active("extra_bit") and server.acts.is_active("order") and server.tick(_input())["objective"]["text"] == "Paso 0/2", "optional no detiene")
	events = _use(server, _object(server, "order", "x"))
	check(_said(events, "no") and not server._is_done(_object(server, "order", "x")), "sequence: mal, otra vez")
	_use(server, _object(server, "order", "y"))
	check(server._is_done(_object(server, "order", "y")) and server.tick(_input())["objective"]["text"] == "Paso 1/2", "sequence: cuenta")
	events = _use(server, _object(server, "order", "x"))
	check(server.acts.index == 2 and not server.acts.done.has("extra_bit"), "sequence acaba; el opcional no se esperaba")
	check(events.any(func(e: Dictionary) -> bool: return e["t"] == "objects" and optional_id in e["gone"]), "y desaparece (evento objects)")
	_clear(server)
	_use(server, _objects(server, "side_get")[0])
	check(ProgressStore.load_tower(PATH).memory.count("found_thing") == 1 and server.world.player.material_count("hide_t1") >= 2, "secundaria: acto y premio")

	# Secreta: el cofre no existe hasta acabarla.
	var chest: Dictionary = server._objects.filter(func(o: Dictionary) -> bool: return o.has("secret_chest"))[0]
	check(not server._visible(chest), "el cofre secreto no se ve")
	_use(server, _object(server, "stones", "q"))
	events = _use(server, _object(server, "stones", "r"))
	check(server._visible(chest) and events.any(func(e: Dictionary) -> bool:
		return e["t"] == "objects" and (e["add"] as Array).any(func(o: Dictionary) -> bool: return o["id"] == chest["id"])), "secreta: aparece el cofre")
	check(ProgressStore.load_tower(PATH).memory.count("sang") == 1, "secreta: acto")

	# Extras y brújula.
	var state: Dictionary = server.tick(_input())
	check((state["objective"]["at"] as Array).is_empty(), "sin brújula no viaja el punto")
	check(not server.objective_target().is_empty(), "los bots sí lo tienen")
	_use(server, server._objects.filter(func(o: Dictionary) -> bool: return o.get("extra", "") == "bundle")[0])
	_use(server, server._objects.filter(func(o: Dictionary) -> bool: return o.get("extra", "") == "compass")[0])
	check(server.acts.flags.has("has_compass"), "extra con flag")

	# Jefe y decisión de tres respuestas.
	check(server.world.enemies.filter(func(e: EnemySim) -> bool: return e.group == "boss").size() == 2, "spawn_on: el grupo entra con su paso")
	var captain: EnemySim = _alive(server, "boss").filter(func(e: EnemySim) -> bool: return e.def_id == &"crow_captain")[0]
	var at := captain.position
	captain.alive = false
	captain.state = EnemySim.State.DEAD
	events = _ticks(server, 2)
	check(server.acts.done.has("fight") and _alive(server, "boss").is_empty() and _said(events, "hecho"), "boss: cae él y los suyos")
	check(_has(events, "bridge") and server.floor_view()["bridges"][0]["broken"] == false, "mends abre el puente")
	var choice: Dictionary = _objects(server, "pick")[0]
	check(choice["pos"].distance_to(at) < 40.0, "la pregunta va donde cayó")
	events = _use(server, choice)
	var asked: Array = events.filter(func(e: Dictionary) -> bool: return e["t"] == "choice")
	check(asked.size() >= 1 and asked[0]["options"] == ["A", "B", "C"], "choice de tres")
	_ticks(server, 2, {"choose": 7})
	check(server.acts.is_active("pick"), "una respuesta que no existe no hace nada")
	events = _ticks(server, 2, {"choose": 0})
	check(_said(events, "ra") and server.deed == "spared_captain" and ProgressStore.load_tower(PATH).memory.count("spared_captain") == 1, "decisión apuntada")
	check(server.acts.is_active("after"), "only con la marca de la decisión")
	_go(server, _cell(server, [118, 40]))
	_ticks(server, 2)
	# Con brújula, ya en el último paso no hay objeto que señalar.
	check((server.tick(_input())["objective"]["at"] as Array).is_empty(), "brújula sin objeto: nada")
	_go(server, _cell(server, [151, 11]))
	events = _ticks(server, 3)
	check(_has(events, "completed") and ProgressStore.load_tower(PATH).is_completed(1) and server.finished(), "piso completado")
	check(server.world.yield_mult == 1.0 and not server.repeat, "en la sesión en que se completa, todo")

	# La brújula señala el objeto más cercano, nunca en una búsqueda ni lo que la confunde.
	server = _server(_mission([{"id": "a1", "steps": [{"id": "find", "type": "search", "objective": "o", "items": [
			{"at": [20, 103], "good": true, "look": "stash"}, {"at": [22, 103], "look": "stash"}, {"at": [24, 103], "look": "stash"}]}]},
		{"id": "a2", "steps": [{"id": "get", "type": "collect", "objective": "o", "items": [
			{"at": [19, 103], "look": "herbs", "compass_skip": true}, {"at": [30, 100], "look": "herbs"}]}]}]))
	server.acts.flags["has_compass"] = true
	check((server.tick(_input())["objective"]["at"] as Array).is_empty(), "la brújula no señala en una búsqueda")
	server.acts.done["find"] = true
	_ticks(server, 2)
	var points: Array = server.tick(_input())["objective"]["at"]
	check(points.size() == 2 and Vector2(points[0], points[1]) == _cell(server, [30, 100]), "la brújula salta lo que lleva compass_skip")


class Log:
	var count := 0

	func record(_tick: int, _entry: Dictionary) -> void:
		count += 1


## Nada de lo que viaja dice cuál es el sitio bueno, las marcas, la misión ni adónde ir.
func _spoilers(data: Variant, where: String, mission := "prueba") -> void:
	if data is Dictionary:
		for key: Variant in data:
			check(not str(key) in ["good", "flags", "mission", "answer", "picks", "spec", "step", "compass_skip"], "%s: lleva «%s»" % [where, key])
			if str(key) == "objective":
				check((data[key]["at"] as Array).is_empty(), "%s: objective.at" % where)
			_spoilers(data[key], where, mission)
	elif data is Array:
		for item: Variant in data:
			_spoilers(item, where, mission)
	elif data is String or data is StringName:
		check(String(data) != mission, "%s: lleva el id de la misión" % where)


## A quien ya se encontró no se le vuelve a señalar: los bots van a por lo que falta.
func _test_found() -> void:
	var server := _server(_mission([{"id": "a1", "steps": [{"id": "who", "type": "search", "objective": "o", "items": [
		{"at": [20, 103], "good": true, "who": "lena", "look": "npc"}, {"at": [30, 100], "look": "npc", "who": "brann"}]}]}]))
	var wrong: Dictionary = _objects(server, "who").filter(func(o: Dictionary) -> bool: return not o["spec"].get("good", false))[0]
	_use(server, wrong)
	_clear(server)
	var to: Array = server.objective_target()
	check(server._is_done(wrong) and to.size() == 2 and Vector2(to[0], to[1]) != wrong["pos"], "objective_target no vuelve a quien ya se encontró")


## El destello (y el gancho del arquero) no llevan a donde no se puede ir andando.
func _test_blink() -> void:
	var server := FloorServer.new(1, {"mission": "clasico"})
	var world := server.world
	for enemy: EnemySim in world.enemies:
		enemy.alive = false
	var grid := server.layout.grid
	var tried := 0
	var crossed := 0
	var over_water: Array = []  # [origen, dirección] donde antes se pasaba de orilla
	for r in grid.rows:
		for c in grid.cols:
			var from := grid.cell_center(c, r)
			if grid.push_out(from, PlayerSim.RADIUS) != from:
				continue
			for dir: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.DOWN, Vector2.UP]:
				var far := from + dir * 200.0
				if grid.zone_at(far) == 0 or grid.zone_at(far) == grid.zone_at(from):
					continue
				tried += 1
				var to := world.blink_destination(from, dir, 200.0, PlayerSim.RADIUS)
				crossed += int(grid.zone_at(to) != grid.zone_at(from))
				over_water.append([from, dir])
	check(tried > 0 and crossed == 0, "destello: %d de %d cruzan de zona" % [crossed, tried])

	# El puente: roto separa las orillas; arreglado, se cruza.
	var west := grid.cell_center(82, 56)
	var east := grid.cell_center(96, 56)
	check(grid.zone_at(west) != grid.zone_at(east), "puente roto: dos zonas")
	server._mend()
	check(grid.zone_at(west) == grid.zone_at(east), "arreglado: las zonas se recalculan")
	var over := world.blink_destination(grid.cell_center(83, 56), Vector2.RIGHT, 200.0, PlayerSim.RADIUS)
	check(over.x > grid.cell_center(88, 56).x, "y el destello pasa por él")

	# El gancho clavado en un muro del otro lado.
	var archer := FloorServer.new(1, {"mission": "clasico", "class": "archer"})
	for enemy: EnemySim in archer.world.enemies:
		enemy.alive = false
	var me := archer.world.player
	check(me.class_id == "archer", "arquero")
	var hooks := 0
	for i in range(0, over_water.size(), maxi(over_water.size() / 60, 1)):
		var from: Vector2 = over_water[i][0]
		var dir: Vector2 = over_water[i][1]
		for surface: String in ["wall", "ground"]:
			me.position = from
			var arrow := ArcherKit.Arrow.new(me, {"projectile": {"speed": 900, "radius": 4, "range": 600, "pierce": 0, "visual": "arrow"}}, dir, from + dir * 200.0, 1.0, 1.0, {})
			arrow.surface = surface
			me.class_kit._anchor(arrow)
			for tick in 120:
				me.class_kit.move(1.0 / 60.0)
			hooks += int(archer.layout.grid.zone_at(me.position) != archer.layout.grid.zone_at(from))
	check(hooks == 0, "gancho: %d cruzan de zona" % hooks)


# ── Sigilo, alarma y guard ───────────────────────────────────────────────

func _quiet_mission(needs: String) -> Dictionary:
	return _mission([{"id": "a1", "steps": [
			{"id": "get", "type": "collect", "objective": "o", "quiet": {"groups": ["watchers"], "needs": needs, "dialog_alarm": "alarm",
				"spawns": [{"at": [63, 30], "kinds": ["bandit_thug"]}]},
				"items": [{"at": [20, 103], "look": "cage"}, {"at": [22, 103], "look": "cage"}]},
			{"id": "long", "type": "reach", "objective": "o", "at": [25, 100], "only": {"flag": "alarm"}, "optional": false}]}],
		{"groups": [{"id": "watchers", "at": [55, 22], "kinds": ["bandit_thug"]}]})


func _test_quiet() -> void:
	var server := _server(_quiet_mission(""))
	_use(server, _objects(server, "get")[0])
	check(server._is_done(_objects(server, "get")[0]) and server.steps.alarmed.is_empty(), "sin alertar, se coge sin vencerlos")
	_use(server, _objects(server, "get")[1])
	check(server.acts.done.has("get") and server.acts.skipped.has("long") and server.finished(), "y el rodeo no existe")

	DirAccess.remove_absolute(PATH)
	server = _server(_quiet_mission("whistle"), PATH)
	var events := _use(server, _objects(server, "get")[0])
	check(_said(events, "¡alarma!") and server.acts.flags.has("alarm") and _alive(server, "q:get:0").size() == 1, "sin la marca, salta la alarma")
	check(server.steps.guarded(server._step("get")), "y desde ahí hay que vencerlos")
	server.save_progress()
	server = _server(_quiet_mission("whistle"), PATH)
	check(server.steps.alarmed.has("get") and _alive(server, "q:get:0").size() == 1 and server._is_done(_objects(server, "get")[0]),
			"la alarma se recuerda al volver, con sus refuerzos")
	check(server.steps.guarded(server._step("get")), "sigue guardado")
	_clear(server)
	_use(server, _objects(server, "get")[1])
	check(server.acts.is_active("long"), "only con la marca alarm")

	server = _server(_quiet_mission(""))
	var watcher: EnemySim = _alive(server, "watchers")[0]
	_go(server, watcher.position + Vector2(100, 0))
	watcher._aggro(false)
	events = _ticks(server, 2)
	check(_said(events, "¡alarma!") and server.steps.guarded(server._step("get")), "si te ven, alarma")


# ── Escoltas ─────────────────────────────────────────────────────────────

func _escort_mission() -> Dictionary:
	return _mission([{"id": "a1", "steps": [
			{"id": "esc", "type": "escort", "objective": "o", "who": ["lena", "brann"], "from": [20, 103], "to": [30, 100], "radius": 3,
				"dialog": "end", "ambushes": [{"at": [25, 101], "radius": 2, "kinds": ["bandit_thug"]}]},
			{"id": "esc2", "type": "escort", "objective": "o", "who": ["brann", "lena"], "from": [50, 50], "to": [36, 95], "radius": 3},
			{"id": "end", "type": "reach", "objective": "o", "at": [20, 103], "radius": 2}]}])


func _walk(server: FloorServer, to: Vector2, n := 600) -> void:
	for i in n:
		server.world.player.position = server.world.player.position.move_toward(to, 3.0)
		server.world.player.health = server.world.player.max_health
		server.tick(_input())
		if server.world.player.position.distance_to(to) < 2.0:
			break


func _test_escort() -> void:
	DirAccess.remove_absolute(PATH)
	var server := _server(_escort_mission(), PATH)
	_clear(server)
	var state: Dictionary = server.tick(_input())
	check((state["followers"] as Array).size() == 2 and not server.steps.joined.has("esc"), "esperan donde están")
	_spoilers(state, "snapshot con escolta")
	_go(server, _cell(server, [20, 103]))
	_ticks(server, 2)
	check(server.steps.joined.has("esc"), "se unen al acercarte")
	_walk(server, _cell(server, [25, 101]))
	check(_alive(server, "a:esc:0").size() == 1, "emboscada")
	_ticks(server, 2)
	check((server.tick(_input())["followers"] as Array).any(func(f: Dictionary) -> bool: return f["crouch"]), "se agachan si hay pelea")
	_clear(server)
	_walk(server, _cell(server, [27, 101]))
	_ticks(server, 90)
	var me: Vector2 = server.world.player.position
	check(server.steps.followers.all(func(f: Dictionary) -> bool: return (f["at"] as Vector2).distance_to(me) < 160.0), "siguen tu rastro")
	# Si se quedan muy atrás, se ponen junto a ti.
	_go(server, _cell(server, [55, 56]))
	_ticks(server, 1)
	me = server.world.player.position
	check(server.steps.followers.all(func(f: Dictionary) -> bool: return (f["at"] as Vector2).distance_to(me) < 80.0), "atascados: junto a ti")
	# Salir a medias: vuelven a reunirse contigo en la hoguera.
	server.save_progress()
	server = _server(_escort_mission(), PATH)
	me = server.world.player.position
	check(server.steps.joined.has("esc") and server.steps.followers.size() == 2 and server.steps.followers.all(
			func(f: Dictionary) -> bool: return (f["at"] as Vector2).distance_to(me) < 80.0), "a medias: reunidos en la hoguera")
	# Morir: las emboscadas vuelven y ellos se reúnen.
	_clear(server)
	server.world.player.take_damage(100000.0, server.world.player.position, false)
	_ticks_dead(server)
	check(server.world.player.alive and server.acts.is_active("esc"), "tras morir sigue la escolta")
	_clear(server)
	_walk(server, _cell(server, [30, 100]))
	_clear(server)
	_ticks(server, 300)
	check(server.acts.done.has("esc"), "escolta acabada al llegar todos")
	check(server.acts.is_active("esc2") and server.steps.followers.size() == 2 and server.steps.followers.all(
			func(f: Dictionary) -> bool: return f["step"] == "esc2" and (f["at"] as Vector2).distance_to(_cell(server, [30, 100])) < 120.0),
			"encadenada con los mismos: siguen sin saltos")
	_walk(server, _cell(server, [36, 95]))
	_clear(server)
	_ticks(server, 300)
	check(server.acts.done.has("esc2") and server.steps.followers.is_empty(), "al acabar desaparecen")


func _ticks_dead(server: FloorServer) -> void:
	for i in 240:
		server.tick(_input())


# ── Guardar ──────────────────────────────────────────────────────────────

func _test_saving() -> void:
	DirAccess.remove_absolute(PATH)
	var mission := _mission([
		{"id": "a1", "steps": [{"id": "def", "type": "defend", "objective": "o", "at": [83, 56], "waves": [["bandit_thug"], ["bandit_thug"]],
			"spawn": [[73, 55]], "spawns": [{"at": [30, 96], "kinds": ["bandit_thug", "bandit_archer"]}]}]},
		{"id": "a2", "steps": [{"id": "fight", "type": "boss", "objective": "o", "group": "boss"},
			{"id": "pick", "type": "choice", "objective": "o", "choice": "q", "outcomes": {
				"a": {"deeds": [{"deed": "spared_captain", "tags": []}]}, "b": {"deeds": []}}},
			{"id": "leave", "type": "reach", "objective": "o", "at": [151, 11], "radius": 3, "complete": true}]}],
		{"groups": [{"id": "boss", "at": [60, 40], "kinds": ["crow_captain"]}]})
	var server := _server(mission, PATH)
	# Uno de los que entran con el paso cae; al volver, ese sigue caído y el otro vuelve a salir.
	var one: EnemySim = _alive(server, "s:def:0")[0]
	one.alive = false
	_go(server, _cell(server, [83, 56]))
	_ticks(server, 2)
	check(server.steps.wave == 0, "defend: primera oleada")
	server.save_progress()
	server = _server(mission, PATH)
	check(server.steps.wave == -1 and _alive(server, "s:def:0").size() == 1, "a medias: oleadas de nuevo y los refuerzos que quedaban")
	check(server.floor_view()["bridges"][0]["broken"] == true, "el puente sigue roto")
	_go(server, _cell(server, [83, 56]))
	for i in 5:
		_ticks(server, 2)
		_clear(server)
	check(server.acts.done.has("def") and server.floor_view()["bridges"][0]["broken"] == false, "defend lo arregla (mends por defecto)")
	var xp: int = server.world.player.xp
	var level: int = server.world.player.level
	server.save_progress()
	server = _server(mission, PATH)
	check(server.world.player.xp == xp and server.world.player.level == level and server.acts.index == 1, "el acto no se cobra dos veces")
	check(server.floor_view()["bridges"][0]["broken"] == false, "y el puente sigue arreglado")
	# El jefe vencido y la decisión pendiente.
	_clear(server, true)
	_ticks(server, 2)
	var at: Vector2 = _objects(server, "pick")[0]["pos"]
	server.save_progress()
	server = _server(mission, PATH)
	check(server.acts.is_active("pick") and _alive(server, "boss").is_empty() and _objects(server, "pick")[0]["pos"] == at, "jefe vencido, decisión pendiente")
	_use(server, _objects(server, "pick")[0])
	_ticks(server, 2, {"choose": 0})
	# Una sola escritura: lo que hay en disco al decidir ya tiene decisión y avance.
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	check(raw["floor_1"]["done"].has("pick") and (raw["tower"]["memory"]["deeds"] as Array).size() == 1 and raw["floor_1"]["v"] == 2.0, "decisión y avance juntos")
	server = _server(mission, PATH)
	check(server.acts.is_active("leave") and ProgressStore.load_tower(PATH).memory.count("spared_captain") == 1, "y no se repite")


# ── Vista ────────────────────────────────────────────────────────────────

func _test_vision() -> void:
	var server := _server(_mission([{"id": "a1", "steps": [{"id": "r", "type": "reach", "objective": "o", "at": [151, 11]}]}], {"groups": [
		{"id": "guard", "at": [68, 98], "kinds": ["bandit_thug"], "watch": {"notice": 0.55, "to": [68, 88]}},
		{"id": "calm", "at": [55, 56], "kinds": ["bandit_thug", "bandit_thug"], "calm": true},
		{"id": "truce", "at": [57, 20], "kinds": ["bandit_thug"], "calm": {"flag": "truce"}}]}))
	var foe: EnemySim = _alive(server, "guard")[0]
	var reach := float(foe.data["ai"]["aggro_range"])
	server.world.obstacles.clear()
	check(foe.facing.y < -0.9, "mira hacia donde dice")
	var views: Array = server.snapshot()["enemies"]
	server.world.player.position = foe.position + Vector2(0, reach * 0.4)  # detrás
	_ticks(server, 30)
	check(foe.state == EnemySim.State.IDLE, "por detrás no te ve")
	views = server.snapshot()["enemies"]
	check(views.any(func(e: Dictionary) -> bool: return e["watch"] and not e["calm"]) and views.all(func(e: Dictionary) -> bool: return e.has("calm")), "watch y calm viajan")
	server.world.player.position = foe.position + Vector2(0, -reach * 0.8)  # delante, más lejos de lo que alcanza a ver
	_ticks(server, 30)
	check(foe.state == EnemySim.State.IDLE, "delante y lejos, tampoco")
	server.world.player.position = foe.position + Vector2(0, -reach * 0.4)
	_ticks(server, 2)
	check(foe.state != EnemySim.State.IDLE, "de frente sí")
	foe.revive()
	server.world.player.position = foe.position + Vector2(0, 40)  # pegado, por detrás
	_ticks(server, 2)
	check(foe.state != EnemySim.State.IDLE, "pegado a él te nota")

	var quiet: EnemySim = _alive(server, "calm")[0]
	server.world.player.position = quiet.position + Vector2(60, 0)
	_ticks(server, 30)
	check(quiet.state == EnemySim.State.IDLE, "calmado no ataca")
	quiet.take_damage(1.0)
	_ticks(server, 2)
	check(_alive(server, "calm").all(func(e: EnemySim) -> bool: return e.state != EnemySim.State.IDLE), "hasta que le pegas, y avisa al suyo")

	var truce: EnemySim = _alive(server, "truce")[0]
	server.acts.flags["truce"] = true
	_ticks(server, 2)
	server.world.player.position = truce.position + Vector2(60, 0)
	_ticks(server, 20)
	check(truce.state == EnemySim.State.IDLE and truce.calm, "tregua mientras dure la marca")
	server.acts.flags.erase("truce")
	_ticks(server, 3)
	check(truce.state != EnemySim.State.IDLE, "sin la marca, atacan")


# ── Repetir ──────────────────────────────────────────────────────────────

func _test_repeat() -> void:
	DirAccess.remove_absolute(PATH)
	var first := FloorServer.new(1, {"save_path": PATH, "mission": "clasico"})
	first.acts.index = first.acts.acts.size()
	first.save_progress()
	var again := FloorServer.new(1, {"save_path": PATH})
	check(again.repeat and is_equal_approx(again.world.yield_mult, 0.4), "al volver a un piso completado, 40 %")
	check(again._objects.filter(func(o: Dictionary) -> bool: return o["kind"] == "chest").all(again._is_done), "sin cofres")
	var full := FloorServer.new(1)
	var enemy: EnemySim = full.world.enemies[0]
	var same: EnemySim = again.world.enemies[0]
	again.world.player.set_level(full.world.player.level)
	check(absi(same.xp_reward() - roundi(enemy.xp_reward() * 0.4)) <= 1 and same.xp_reward() > 0, "experiencia x0,4 (%d de %d)" % [same.xp_reward(), enemy.xp_reward()])
	var totals: Array = []
	for server: FloorServer in [full, again]:
		var me: PlayerSim = server.world.player
		me.materials.clear()
		me.gold = 0
		var least := 99
		for node: ResourceNode in server.world.resource_nodes:
			var before := _count(me)
			server.world.gather_node = node
			server.world._gather_from = me.position
			server.world._gather_health = me.health
			server.world.gather_left = 0.0
			server.world._step_gather(0.016)
			least = mini(least, _count(me) - before)
		check(least >= 1, "cada veta da al menos 1")
		var veins := _count(me)
		me.materials.clear()
		var drops := 0
		for i in 1500:
			server.world._on_enemy_died(server.world.enemies[i % 10])
			drops += server.world.loot_drops.size()
			server.world.loot_drops.clear()
			me.bag.clear()
		totals.append([veins, _count(me), me.gold, drops])
	for i in 4:
		var ratio := float(totals[1][i]) / maxf(float(totals[0][i]), 1.0)
		var top := 0.6 if i == 0 else 0.5  # las vetas nunca bajan de 1
		check(ratio > 0.25 and ratio < top, "repetir rinde menos (%s: %d de %d)" % [["vetas", "materiales", "oro", "equipo"][i], totals[1][i], totals[0][i]])


func _count(player: PlayerSim) -> int:
	var total := 0
	for id: String in player.materials:
		total += int(player.materials[id])
	return total


# ── Clasico ──────────────────────────────────────────────────────────────

func _test_classic() -> void:
	DirAccess.remove_absolute(PATH)
	check(FloorServer.new(1).classic, "sin partida ni misión, la de siempre")
	var server := FloorServer.new(1, {"save_path": PATH, "mission": "clasico"})
	server.world.enemies[3].alive = false
	server.save_progress()
	var saved: Dictionary = ProgressStore.load_floor(1, PATH)
	check(saved["dead"] == [3.0] and not saved.has("v") and saved["used"].all(func(id: Variant) -> bool: return id is float), "guarda por números, como antes")
	var again := FloorServer.new(1, {"save_path": PATH})
	check(again.classic and not again.world.enemies[3].alive, "una partida empezada sigue en clasico")


# ── Las cinco misiones de verdad ─────────────────────────────────────────

func _variants() -> Array:
	var table: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/floors/floor_01_missions.json"))
	var out: Array = []
	var sides: Array = (table["sides"] as Dictionary).keys()
	var n := 0
	for id: String in table["pool"]:
		var def: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/floors/floor_01/%s.json" % id))["mission"]
		for twist: String in def["twists"]:
			for answer: String in def["places"]:
				out.append({"id": id, "version": 1, "flags": {}, "picks": {"twist": twist, "answer": answer,
						"wrong": (def["places"] as Array).filter(func(p: String) -> bool: return p != answer),
						"sides": [sides[n % sides.size()], sides[(n + 1) % sides.size()]], "order": n % 3}})
				n += 1
	return out


## Sin argumentos juega una de cada tres variantes (no cabe todo en una tanda de 4 minutos);
## `-- desde hasta` juega ese tramo entero (las 30: 0 10, 10 20, 20 30).
func _test_missions() -> void:
	var variants := _variants()
	check(variants.size() == 30, "30 variantes (%d)" % variants.size())
	var covered := {}
	var args := OS.get_cmdline_user_args()
	var some := range(0, 30, 3) if args.size() < 2 else range(int(args[0]), int(args[1]))
	for i: int in some:
		var mission: Dictionary = variants[i]
		var name := "%s/%s/%s" % [mission["id"], mission["picks"]["twist"], mission["picks"]["answer"]]
		var answer := i % 2  # la respuesta a las preguntas
		var straight := _play(mission.duplicate(true), answer, false, false, name, covered)
		if i % 6 == 0 or args.size() >= 2:  # saliendo tras cada acción (y, en las pares, muriendo una vez por paso)
			var broken := _play(mission.duplicate(true), answer, true, i % 2 == 0, name + " saliendo", covered)
			check(broken == straight, "%s: salir a cada rato no cambia el final (%s / %s)" % [name, broken, straight])
		print(i, " ", name, " (", Time.get_ticks_msec() / 1000, " s)")
	print("pasos jugados en las misiones: ", covered.keys())


## Juega una variante entera. `reload` = sale y vuelve a entrar después de cada acción; `die` = muere una vez por paso.
func _play(mission: Dictionary, answer: int, reload: bool, die: bool, name: String, covered: Dictionary) -> Dictionary:
	DirAccess.remove_absolute(PATH)
	ProgressStore.choose_class("warrior", PATH)
	var tower := ProgressStore.load_tower(PATH)
	tower.missions["1"] = mission
	ProgressStore.save_tower(tower, PATH)
	var server := FloorServer.new(1, {"save_path": PATH})
	check(not server.classic, name + ": se monta")
	if server.classic:
		return {}
	_spoilers(server.floor_view(), name + " floor_view", mission["id"])
	_ticks(server)
	var died := {}
	var missed := {}
	var actions := 0
	while not server.finished() and actions < 120:
		actions += 1
		_clear(server)
		var steps: Array = server.acts.active()
		if steps.is_empty():
			break
		var step: Dictionary = steps[0]
		covered[step["type"]] = true
		if die and not died.has(step["id"]):
			died[step["id"]] = true
			server.world.player.take_damage(100000.0, server.world.player.position, false)
			_ticks_dead(server)
			_clear(server)
		_act(server, step, answer, missed)
		_spoilers(server.snapshot(), name + " snapshot", mission["id"])
		if reload and not server.finished():
			server.save_progress()
			server = FloorServer.new(1, {"save_path": PATH})
			_ticks(server)
	check(server.finished(), "%s: se completa (parado en %s)" % [name, server.acts.active().map(func(s: Dictionary) -> String: return s["id"])])
	tower = ProgressStore.load_tower(PATH)
	var ivo := tower.memory.count("spared_captain") + tower.memory.count("delivered_captain")
	check(ivo == 1 and tower.is_completed(1) and tower.has_flag("artisans_rescued"), "%s: un solo acto sobre Ivo (%d)" % [name, ivo])
	check(server.floor_view()["bridges"][0]["broken"] == false, name + ": puente abierto")
	server.save_progress()
	var me: PlayerSim = server.world.player
	var out := {"deeds": tower.memory.deeds.map(func(d: Dictionary) -> String: return d["id"]), "xp": Progression.total_xp_for_level(me.level) + me.xp}
	var back := FloorServer.new(1, {"save_path": PATH})
	check(back.repeat and back.finished() and back.mission["id"] == mission["id"], name + ": se vuelve a la misma, ya completada")
	_ticks(back, 3)
	return out


func _act(server: FloorServer, step: Dictionary, answer: int, missed: Dictionary) -> void:
	var items := _objects(server, step["id"])
	match String(step["type"]):
		"talk":
			_use(server, items[0])
		"collect":
			_use(server, items.filter(func(o: Dictionary) -> bool: return not server._is_done(o))[0])
		"search":
			# Un fallo y luego el bueno.
			var wrong := items.filter(func(o: Dictionary) -> bool: return not o["spec"].get("good", false) and not server._is_done(o))
			if not missed.has(step["id"]):
				missed[step["id"]] = true
				_use(server, wrong[0])
			else:
				_use(server, items.filter(func(o: Dictionary) -> bool: return o["spec"].get("good", false))[0])
		"sequence":
			var order: Array = server.steps.order_of(step)
			var pressed := items.filter(func(o: Dictionary) -> bool: return server._is_done(o)).size()
			_use(server, _object(server, step["id"], order[pressed]))
		"choice":
			_use(server, items[0])
			_ticks(server, 2, {"choose": answer})
		"reach":
			_go(server, _cell(server, step["at"]))
			_ticks(server, 3)
		"defend":
			_go(server, _cell(server, step["at"]))
			for i in 8:
				_ticks(server, 2)
				_clear(server)
		"boss":
			_clear(server, true)
			_ticks(server, 2)
		"escort":
			if not server.steps.joined.has(step["id"]):
				var near: Array = server.steps.followers.filter(func(f: Dictionary) -> bool: return f["step"] == step["id"])
				_go(server, near[0]["at"])
				_ticks(server, 2)
			_go(server, _cell(server, step["to"]))
			for i in 60:
				_ticks(server, 10)
				_clear(server)
				if server.acts.done.has(step["id"]):
					break
