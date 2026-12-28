extends SceneTree
## godot --headless --path . -s res://tests/test_town.gd

const CityServer := preload("res://net/city_server.gd")
const Sim := preload("res://tools/sim_town.gd")
const MAIN := ["blacksmith", "alchemist", "tailor", "carpenter", "tavern", "child", "gate_guard_a", "ilaria"]
var failures := 0


func check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		failures += 1


## Juega diez pisos con un estilo, hablando con todos; devuelve la torre y todo lo que se ha oído.
func play(style: String, floors := 10) -> Array:
	var tower := TowerState.new()
	var town := tower.town
	town.hero_class = Sim.CLASSES[style]
	var heard: Array = []
	var repeats: Array = []
	var last := {}
	for n: int in range(1, floors + 1):
		for deed: String in Sim.DEEDS[style][n - 1]:
			tower.memory.record(deed, n, TownMind.data()["deeds"][deed]["tags"])
		tower.complete(n)
		town.sync(tower)
		for round_number in 3:
			for id: String in TownMind.people():
				if town.is_absent(id, tower):
					continue
				var said := town.talk(id, tower, {"gear": "bare", "night": round_number == 2})
				heard.append(said["line"])
				if last.get(id, "") == said["line"]:
					repeats.append([id, said["line"]])
				last[id] = said["line"]
				var prompt: String = said["prompt"]
				if prompt.is_empty():
					continue
				heard.append_array(said["options"])
				var key := "gift_back" if prompt.ends_with("_gift_back") else ("gift" if prompt.ends_with("_gift") else prompt)
				heard.append(town.choose(id, prompt, Sim.ANSWERS[style][key], tower))
	return [tower, heard, repeats]


func _initialize() -> void:
	GameClock.test_unix = 3600.0
	var errors := TownMind.validate()
	check(errors.is_empty(), "data/npc_minds.json es coherente: %s" % [errors])
	_test_texts()
	_test_flags()
	_test_runs()
	_test_rumors()
	_test_memory()
	_test_workshops()
	_test_opinions()
	_test_days()
	_test_city()
	_test_panel.call_deferred()


## Las respuestas se eligen con las teclas 1-3 y con el ratón, y solo una vez.
func _test_panel() -> void:
	var panel: PanelContainer = load("res://client/dialog_panel.gd").new()
	root.add_child(panel)
	var picked: Array = []
	panel.chosen.connect(func(index: int) -> void: picked.append(index))
	await process_frame
	panel.show_talk("Brann", "¿Sí o no?", ["Sí", "No"])
	for i in 2:
		var key := InputEventKey.new()
		key.physical_keycode = KEY_2
		key.pressed = true
		root.push_input(key)
	check(picked == [1], "la tecla 2 elige la segunda respuesta, una sola vez: %s" % [picked])
	panel.show_talk("Brann", "¿Otra?", ["Sí", "No"])
	await process_frame
	await process_frame
	var button: Button = panel.find_children("*", "Button", true, false)[0]
	var at := button.get_global_rect().get_center()
	for pressed: bool in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		click.position = at
		root.push_input(click, true)
	check(picked == [1, 0], "y con un clic: %s" % [picked])
	panel.free()
	# Dentro de la ciudad de verdad, el cuadro tiene que caber en la pantalla.
	var city: Node = (load("res://client/city.tscn") as PackedScene).instantiate()
	city.scripted_input = func() -> Dictionary: return {}
	root.add_child(city)
	await process_frame
	city._dialog.show_talk("Brann", "Una pregunta larga, de las que ocupan lo suyo en el cuadro.", ["Uno", "Dos", "Tres"])
	await process_frame
	await process_frame
	var area: Rect2 = city._dialog.get_global_rect()
	var screen: Rect2 = city.get_viewport().get_visible_rect()
	check(screen.encloses(area) and area.position.y > screen.size.y * 0.4, "el diálogo sale abajo y entero: %s en %s" % [area, screen.size])
	quit(1 if failures else 0)


func _test_texts() -> void:
	var short_of: Array = []
	var chains: Array = []
	for id: String in TownMind.people():
		var person := TownMind.who(id)
		var lines: int = (person["lines"] as Array).size()
		if lines < (25 if id in MAIN else 6) or lines > (40 if id in MAIN else 10):
			short_of.append([id, lines])
		var steps: int = (person.get("desire", {}).get("steps", []) as Array).size() + (person.get("pupil", {}).get("steps", []) as Array).size()
		if id in MAIN and steps < 3:
			chains.append(id)
	check(short_of.is_empty(), "25-40 frases los ocho y 6-10 el resto: %s" % [short_of])
	check(chains.is_empty(), "los ocho tienen una cadena de tres pasos: %s" % [chains])
	var masters := {}
	for id: String in TownMind.people():
		var cls := String(TownMind.who(id).get("teaches_class", ""))
		if not cls.is_empty():
			masters[cls] = [id, (TownMind.who(id)["pupil"]["prompts"] as Array).size(), (TownMind.who(id)["pupil"]["steps"] as Array).size()]
	check(masters.size() == 4 and masters.values().all(func(m: Array) -> bool: return m[1] == 2 and m[2] == 3),
		"cuatro maestros de clase con el mismo peso: %s" % [masters])


## Toda marca que se pregunta la pone alguien (una errata dejaría una frase muerta).
func _test_flags() -> void:
	var data := TownMind.data()
	# Las que ponen los pisos y la historia.
	var made := {"artisans_rescued": true, "hero_kaito_found": true, "hero_lysa_found": true, "hero_tob_found": true,
		"hero_sunna_found": true, "hero_grix_found": true, "hero_nadir_found": true, "hero_veyd_found": true}
	var asked: Array = []
	var read := func(when: Dictionary) -> void:
		if when.has("flag"):
			asked.append(when["flag"])
		asked.append_array(when.get("flags", []))
		asked.append_array(when.get("not", []))
	for deed: Dictionary in data["deeds"].values():
		made[deed.get("sets", "")] = true
	for person: Dictionary in data["npcs"].values():
		for line: Array in person["lines"]:
			read.call(line[0])
			for flag: String in (line[2] if line.size() > 2 else []):
				made[flag] = true
		var pupil: Dictionary = person.get("pupil", {})
		var effects: Array = []
		for prompt: Dictionary in person.get("prompts", []) + pupil.get("prompts", []):
			read.call(prompt.get("when", {}))
			effects.append_array(prompt["options"])
		for outcomes: Array in person.get("desire", {}).get("steps", []) + pupil.get("steps", []):
			effects.append_array(outcomes)
		for effect: Dictionary in effects:
			read.call(effect.get("when", {}))
			for flag: String in effect.get("flags", []):
				made[flag] = true
	var lost := asked.filter(func(f: String) -> bool: return not made.has(f))
	check(lost.is_empty(), "ninguna condición pregunta por una marca que nadie pone: %s" % [lost])


func _test_runs() -> void:
	var holes: Array = []
	var repeats: Array = []
	var stories := {}
	for style: String in Sim.DEEDS:
		var run := play(style)
		var tower: TowerState = run[0]
		for line: String in run[1]:
			if line.strip_edges().is_empty() or line.contains("{") or line.contains("}"):
				holes.append([style, line])
		repeats.append_array(run[2])
		stories[style] = tower.town.chronicle.map(func(e: Dictionary) -> String: return e["text"])
		check(JSON.stringify(tower.to_dict()) == JSON.stringify((play(style)[0] as TowerState).to_dict()), "%s: determinista" % style)
		var saved: Variant = JSON.parse_string(JSON.stringify(tower.to_dict()))
		var back := TowerState.from_dict(saved)
		check(JSON.stringify(back.to_dict()) == JSON.stringify(tower.to_dict()), "%s: guarda y carga sin perder nada" % style)
	check(holes.is_empty(), "no hay textos vacíos ni huecos sin rellenar: %s" % [holes.slice(0, 5)])
	check(repeats.is_empty(), "nunca el mismo saludo dos visitas seguidas: %s" % [repeats.slice(0, 5)])
	check(stories["bondadoso"] != stories["cruel"] and stories["cruel"] != stories["indiferente"], "tres estilos, tres crónicas")
	var broken := TownMind.from_dict({"minds": {"tailor": {"opinion": "x", "memories": [3, {"deed": "nada"}]}, "nadie": {}},
		"step": "a", "pending": [7], "chronicle": "no"})
	check(broken.step == 0 and broken.mind("tailor").memories.is_empty() and TownMind.from_dict(null).done == 0, "un guardado roto no rompe nada")


func _test_rumors() -> void:
	var tower := TowerState.new()
	var town := tower.town
	tower.set_flag("artisans_rescued")
	town.sync(tower)
	town.witness(tower, "sold_relic", 1)  # Ilaria lo ve; Orla y Perrin, un piso después
	check(town.mind("merchant").remembers("sold_relic").is_empty(), "quien no lo vio no lo sabe")
	town.advance(tower)
	check(not town.mind("merchant").remembers("sold_relic").is_empty(), "un testigo lejano se entera un paso después")
	town.witness(tower, "opened_bridge", 2)
	town.mind("carpenter").feel([8, 0, 0])
	town.advance(tower)
	check(town.mind("blacksmith").remembers("opened_bridge").is_empty(), "el rumor va con un paso de retraso")
	town.advance(tower)
	var rumor := town.mind("blacksmith").remembers("opened_bridge")
	check(not rumor.is_empty() and rumor["from"] == "carpenter" and int(rumor["slant"]) == TownMind.SOFT,
		"después lo cuenta quien lo vio, suavizado si te quiere: %s" % [rumor])
	check(int(town.mind("gate_guard_a").remembers("opened_bridge")["imp"]) == 3 and int(rumor["imp"]) == 2, "de oídas pesa menos")

	var cruel := TowerState.new()
	cruel.town.witness(cruel, "burned_hives", 2)
	var head := cruel.town.mind("alchemist")
	check(head.opinion[0] < 0 and head.opinion[1] > 0 and head.opinion[2] > 0,
		"cariño, respeto y miedo van por separado: %s" % [head.opinion])


func _test_memory() -> void:
	var tower := TowerState.new()
	var town := tower.town
	town.witness(tower, "prayed", 1)  # pequeño
	town.witness(tower, "burned_hives", 1)  # importante
	town.witness(tower, "ignored_scout", 1)
	for i in 6:
		town.advance(tower)
	check(town.mind("seer").remembers("prayed").is_empty(), "lo pequeño se olvida")
	check(not town.mind("alchemist").remembers("burned_hives").is_empty(), "lo importante, no")
	check(town.mind("lookout").remembers("ignored_scout").is_empty(), "lo mediano acaba olvidándose")
	town.witness(tower, "robbed_merchant", 3)
	town.advance(tower)
	check(town.price("merchant", tower) > 1.0, "robar encarece a quien se entera (x%.2f)" % town.price("merchant", tower))


func _test_workshops() -> void:
	var tower := TowerState.new()
	tower.town.sync(tower)
	var shops := ["blacksmith", "tailor", "carpenter", "alchemist"]
	check(shops.all(func(s: String) -> bool: return tower.town.is_closed(s, tower) and tower.town.is_absent(s, tower)),
		"antes del piso 1 faltan los cuatro maestros y sus talleres están cerrados")
	tower.set_flag("artisans_rescued")
	tower.town.sync(tower)
	check(shops.all(func(s: String) -> bool: return not tower.town.is_closed(s, tower) and not tower.town.is_absent(s, tower)),
		"con artisans_rescued vuelven y abren")
	check(tower.town.is_closed("merchant", tower) and tower.town.is_absent("ilaria", tower), "Orla sin género e Ilaria sin llegar")
	var other := TowerState.new()
	other.complete(1)
	other.town.sync(other)
	check(other.has_flag("artisans_rescued"), "completar el piso 1 basta para rescatarlos")


## Caer bien a todos es difícil: jugando con bondad, dos o tres de los ocho quedan tibios o en contra.
func _test_opinions() -> void:
	var tower: TowerState = play("bondadoso")[0]
	var cold := MAIN.filter(func(id: String) -> bool: return int(tower.town.mind(id).opinion[0]) <= 2)
	check(cold.size() >= 2 and cold.size() <= 3, "jugando con bondad quedan tibios o en contra: %s" % [cold])
	var best := TowerState.new()
	best.town.mind("tavern").feel([20, 0, 0])
	check(is_equal_approx(best.town.price("tavern", best), 0.85), "el descuento no pasa del 15 %")
	var frames := {}
	for id: String in TownMind.people():
		for deed: String in ["opened_bridge", "returned_relic"]:
			var line := TownMind.rumor_line(id, {"deed": deed, "floor": 2, "from": "tavern", "slant": 0})
			if line.is_empty() or line.contains("{") or line.contains("Me dice"):
				check(false, "%s cuenta un rumor a su manera: %s" % [id, line])
			frames[line] = true
	check(frames.size() >= 24, "los rumores suenan distintos según quién los cuente (%d formas)" % frames.size())


## El pueblo se mueve un poco cada día del juego, sin castigar a quien no vuelve en una semana.
func _test_days() -> void:
	var tower := TowerState.new()
	var town := tower.town
	tower.set_flag("artisans_rescued")
	town.sync(tower)
	town.pass_day(tower, 100)
	town.witness(tower, "ignored_scout", 1)
	town.witness(tower, "opened_bridge", 1)
	var feelings := func() -> Array: return town.minds.keys().map(func(id: String) -> int: return int(town.mind(id).opinion[0]))
	var chronicle := town.chronicle.size()
	town.pass_day(tower, 100)
	check(town.chronicle.size() == chronicle, "el mismo día no pasa nada")
	for today: int in range(101, 111):
		town.pass_day(tower, today)
	check(not town.mind("blacksmith").remembers("opened_bridge").is_empty(), "con los días, los rumores llegan")
	check(town.chronicle.size() > chronicle, "y queda alguna estampa del pueblo")
	town.advance(tower)
	check(not town.mind("lookout").remembers("ignored_scout").is_empty(), "descansar no hace que olviden antes")
	var before: Array = feelings.call()
	town.pass_day(tower, 500)
	check(feelings.call().size() >= before.size() and town.day == 500 and town.done == 0, "faltar mucho vale como un día")
	var back := TownMind.from_dict(JSON.parse_string(JSON.stringify(town.to_dict())))
	check(back.day == 500 and back.rested == town.rested, "los días se guardan")


func _test_city() -> void:
	var server := CityServer.new()
	check(server.tower.town.day == CityServer.today(), "la ciudad le dice al pueblo qué día es")
	var use := func(portal_id: String) -> Array:
		for portal: Dictionary in server.layout.portals:
			if portal["id"] == portal_id:
				server.world.player.position = (portal["position"] as Vector2) + Vector2(0, 20)
		server.tick({})
		var message := InputMessage.new()
		message.actions = {"interact": true}
		var events: Array = server.tick(message.to_dict())["events"]
		server.tick({})
		return events
	var events: Array = use.call("door_blacksmith")
	check(events.size() == 1 and String(events[0]["line"]).contains("Brann"), "puerta de la herrería cerrada: %s" % [events])
	var tower := TowerState.new()
	tower.set_flag("artisans_rescued")
	server.set_tower(tower)
	check(server.snapshot()["town"]["closed"] == ["merchant"], "al volver del piso 1 solo falta el género de Orla")
	var path := "user://test_town_progress.json"
	DirAccess.remove_absolute(path)
	server.save_path = path
	events = use.call("door_blacksmith")
	check((events[0]["options"] as Array).size() == 3, "tu maestro te ofrece el arma con tres respuestas: %s" % [events])
	var message := InputMessage.new()
	message.actions = {"choose": 0}
	events = server.tick(message.to_dict())["events"]
	check(events.size() == 1 and tower.has_flag("gift_kept"), "la respuesta deja huella")
	var reopened := CityServer.new()
	reopened.open_save(path)
	check(reopened.tower.has_flag("gift_kept") and reopened.tower.town.mind("blacksmith").opinion[0] > 0,
		"y al volver a abrir la partida el pueblo lo recuerda")
	DirAccess.remove_absolute(path)
	check(server.tick(message.to_dict())["events"].is_empty(), "no se responde dos veces")
	events = use.call("door_blacksmith")
	server.world.player.position += Vector2(200, 0)
	server.tick({})
	check(server.tick(message.to_dict())["events"].is_empty(), "lejos ya no se puede responder")
	check(bytes_to_var(var_to_bytes(server.tick({}))) is Dictionary, "el estado se puede enviar por red")
